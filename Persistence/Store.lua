-- Account-wide history in the `KnownFoesDB` SavedVariable. Pure Lua: the caller
-- passes the saved table in and assigns the result back.

local _, ns = ...

local Secret = ns.Domain.Secret
local IsSameEncounter = ns.Domain.Encounter.IsSameEncounter
local Schema = ns.Persistence.Schema

---The most Encounters kept. The oldest go
---first.
local CAP = 2000

-- The Enemy Player facts a later sighting may fill. Not the level: an
-- Encounter keeps the level at the time it happened.
local FILLABLE = { "class", "race" }

---The longest personal note, in characters.
local NOTE_MAX = 120

---The account-wide SavedVariable, schema v3.
---@class KnownFoesDB
---@field schema 3
---@field encounters KnownFoesEncounter[] Oldest first, at most 2,000.
---@field muted table<string, true>? Muted Known Enemies by identifier. Absent until
---the first mute. Holds only identifiers that have Encounters.
---@field notes table<string, string>? The user's personal note per Known Enemy by identifier,
---at most 120 characters of one line. Absent until the first note. Holds only
---identifiers that have Encounters.

ns.Persistence.Store = {}

---The longest personal note, in characters.
ns.Persistence.Store.NOTE_MAX = NOTE_MAX

-- Counts changes to the stored Encounters in this session, so readers that
-- index them know when to rebuild. In memory only.
local revision = 0

---@param encounters KnownFoesEncounter[]
---@param id string
---@return boolean
local function hasEncounter(encounters, id)
  for _, encounter in ipairs(encounters) do
    if encounter.enemy.id == id then
      return true
    end
  end
  return false
end

---Cleans a personal note: line breaks become spaces, `|` goes (the client reads
---it as the start of a colour or link escape code), surrounding spaces go and
---at most `NOTE_MAX` characters stay, never half of a multibyte one.
---@param text string
---@return string? note Nil when nothing is left.
local function cleanNote(text)
  text = text:gsub("[\r\n]+", " "):gsub("|", ""):match("^%s*(.-)%s*$")
  local characters = 0
  for i = 1, #text do
    local byte = text:byte(i)
    -- A byte of 10xxxxxx continues the character before it.
    if byte < 0x80 or byte >= 0xC0 then
      characters = characters + 1
      if characters > NOTE_MAX then
        text = text:sub(1, i - 1):match("^(.-)%s*$")
        break
      end
    end
  end
  return text ~= "" and text or nil
end

---Returns a new list with the valid Encounters of a saved list, in index order
---and at most the newest `CAP`. Gaps in the list do not hide later entries.
---Only the keys present are visited, so a hand-edited huge index costs nothing.
---@param list any
---@return KnownFoesEncounter[]
local function validEncounters(list)
  if type(list) ~= "table" then
    return {}
  end
  local indexes = {}
  for key in pairs(list) do
    if type(key) == "number" and key >= 1 and key % 1 == 0 then
      indexes[#indexes + 1] = key
    end
  end
  table.sort(indexes)
  local valid = {}
  for _, index in ipairs(indexes) do
    if Schema.IsEncounter(list[index]) then
      valid[#valid + 1] = list[index]
    end
  end
  if #valid <= CAP then
    return valid
  end
  local newest = {}
  for i = #valid - CAP + 1, #valid do
    newest[#newest + 1] = valid[i]
  end
  return newest
end

---Returns the saved mutes that are `true` and belong to an identifier with an
---Encounter, so nothing is kept about other players.
---@param muted any
---@param encounters KnownFoesEncounter[]
---@return table<string, true>?
local function validMutes(muted, encounters)
  if type(muted) ~= "table" then
    return nil
  end
  local ids = {}
  for _, encounter in ipairs(encounters) do
    ids[encounter.enemy.id] = true
  end
  local valid = {}
  for id, flag in pairs(muted) do
    if flag == true and ids[id] then
      valid[id] = true
    end
  end
  return valid
end

---Returns the saved notes that are text and belong to an identifier with an
---Encounter, cleaned as a written note is, so nothing is kept about other
---players and nothing in them can break the display.
---@param notes any
---@param encounters KnownFoesEncounter[]
---@return table<string, string>?
local function validNotes(notes, encounters)
  if type(notes) ~= "table" then
    return nil
  end
  local ids = {}
  for _, encounter in ipairs(encounters) do
    ids[encounter.enemy.id] = true
  end
  local valid = {}
  for id, note in pairs(notes) do
    note = type(note) == "string" and cleanNote(note)
    if note and ids[id] then
      valid[id] = note
    end
  end
  return next(valid) and valid or nil
end

---Returns the history to use: a new one when nothing is saved, or the saved
---one migrated to the current schema with malformed Encounters and mutes
---dropped one by one and the cap applied. Repairs the saved table
---in place. Data that is not a table, has no schema, or has a schema this
---version cannot migrate (such as a newer one) is refused and left untouched.
---@param saved any The SavedVariable's value at `ADDON_LOADED`.
---@return KnownFoesDB? db
---@return "unknown-data"? reason When the saved data is refused.
function ns.Persistence.Store.Open(saved)
  if saved == nil then
    return { schema = Schema.VERSION, encounters = {} }
  end
  local db = type(saved) == "table" and Schema.Migrate(saved, Schema.MIGRATIONS, Schema.VERSION)
  if not db then
    return nil, "unknown-data"
  end
  db.encounters = validEncounters(db.encounters)
  db.muted = validMutes(db.muted, db.encounters)
  db.notes = validNotes(db.notes, db.encounters)
  return db
end

---Appends an Encounter unless it holds a secret value or records a death or
---kill already stored (`Encounter.IsSameEncounter`). Beyond the cap the oldest
---Encounter is dropped, with its Known Enemy's mute and note when no Encounter
---of theirs is left.
---@param db KnownFoesDB
---@param encounter KnownFoesEncounter
---@param isSecret KnownFoesIsSecret
---@return boolean added
---@return "secret"|"duplicate"? reason When nothing was added.
function ns.Persistence.Store.Add(db, encounter, isSecret)
  if Secret.Contains(encounter, isSecret) then
    return false, "secret"
  end
  local encounters = db.encounters
  for i = #encounters, 1, -1 do
    if IsSameEncounter(encounters[i], encounter) then
      return false, "duplicate"
    end
  end
  encounters[#encounters + 1] = encounter
  while #encounters > CAP do
    local id = table.remove(encounters, 1).enemy.id
    if not hasEncounter(encounters, id) then
      if db.muted then
        db.muted[id] = nil
      end
      if db.notes then
        db.notes[id] = nil
      end
    end
  end
  revision = revision + 1
  return true
end

---Fills the class and race missing from any Encounter of an Enemy Player
---seen again, marked observed. Known facts and levels are never changed, and a
---sighting holding a secret value fills nothing.
---@param db KnownFoesDB
---@param seen KnownFoesSeenEnemy
---@param isSecret KnownFoesIsSecret
---@return boolean filled
function ns.Persistence.Store.FillEnemyFacts(db, seen, isSecret)
  if Secret.Contains(seen, isSecret) then
    return false
  end
  local filled = false
  for _, encounter in ipairs(db.encounters) do
    local enemy = encounter.enemy
    if enemy.id == seen.id then
      for _, fact in ipairs(FILLABLE) do
        if not enemy[fact] and seen[fact] then
          enemy[fact] = seen[fact]
          encounter.provenance["enemy." .. fact] = "observed"
          filled = true
        end
      end
    end
  end
  if filled then
    revision = revision + 1
  end
  return filled
end

---Tells whether the Known Enemy with this identifier is Muted.
---@param db KnownFoesDB
---@param id string
---@return boolean
function ns.Persistence.Store.IsMuted(db, id)
  return db.muted ~= nil and db.muted[id] == true
end

---Mutes or unmutes a Known Enemy. Only identifiers with at least one Encounter
---can be muted, so nothing is stored about other players.
---@param db KnownFoesDB
---@param id string
---@param muted boolean
---@return boolean changed False when `id` has no Encounter.
function ns.Persistence.Store.SetMuted(db, id, muted)
  if not hasEncounter(db.encounters, id) then
    return false
  end
  db.muted = db.muted or {}
  db.muted[id] = muted or nil
  return true
end

---Returns the user's note about a Known Enemy.
---@param db KnownFoesDB
---@param id string
---@return string? note Absent when there is none.
function ns.Persistence.Store.GetNote(db, id)
  return db.notes and db.notes[id]
end

---Writes the note about a Known Enemy, cleaned and cut to 120 characters;
---an empty one removes it. Only identifiers with at least one Encounter can have
---one, so nothing is stored about other players.
---@param db KnownFoesDB
---@param id string
---@param text string
---@return boolean changed False when `id` has no Encounter.
function ns.Persistence.Store.SetNote(db, id, text)
  if not hasEncounter(db.encounters, id) then
    return false
  end
  local note = cleanNote(text)
  if note then
    db.notes = db.notes or {}
    db.notes[id] = note
  elseif db.notes then
    db.notes[id] = nil
    db.notes = next(db.notes) and db.notes or nil
  end
  return true
end

---Deletes a Known Enemy: every Encounter with this identifier, its mute and its
---note.
---Irreversible; the caller confirms with the user first.
---@param db KnownFoesDB
---@param id string
---@return integer removed Number of Encounters removed.
function ns.Persistence.Store.Delete(db, id)
  local kept, removed = {}, 0
  for _, encounter in ipairs(db.encounters) do
    if encounter.enemy.id == id then
      removed = removed + 1
    else
      kept[#kept + 1] = encounter
    end
  end
  if db.muted then
    db.muted[id] = nil
  end
  if db.notes then
    db.notes[id] = nil
  end
  if removed > 0 then
    db.encounters = kept
    revision = revision + 1
  end
  return removed
end

---Deletes every Encounter, mute and note on the account. Irreversible;
---the caller confirms with the user first.
---@param db KnownFoesDB
---@return integer removed Number of Encounters removed.
function ns.Persistence.Store.Reset(db)
  local removed = #db.encounters
  db.encounters = {}
  db.muted = nil
  db.notes = nil
  if removed > 0 then
    revision = revision + 1
  end
  return removed
end

---Returns a number that changes whenever `Add`, `FillEnemyFacts`, `Delete` or
---`Reset` changes the stored Encounters in this session.
---@return integer
function ns.Persistence.Store.Revision()
  return revision
end
