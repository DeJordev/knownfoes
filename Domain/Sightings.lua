-- Recent sightings of Enemy Players: the choices for manual attribution
-- after a death with no identified killer, and the class, race and level
-- of an identified one. Pure Lua. In memory only: a reload or logout
-- empties it, so nothing is kept about players with no Encounter.

local _, ns = ...

local Secret = ns.Domain.Secret

-- players seen at most this many seconds ago are offered.
local WINDOW = 60
-- the most players held. The one seen longest ago is dropped first.
local CAPACITY = 10

---An Enemy Player seen recently. Absent fields are unknown.
---@class KnownFoesSeenEnemy
---@field id string GUID.
---@field name string
---@field surname string?
---@field class string? Class file token, such as `"MAGE"`.
---@field race string? Race file token, such as `"Orc"`.
---@field level integer?

---Its fields are internal; use the methods.
---@class KnownFoesSightings
---@field isSecret KnownFoesIsSecret
---@field entries { enemy: KnownFoesSeenEnemy, at: number }[] Newest first, at most `CAPACITY`.
local Sightings = {}
Sightings.__index = Sightings

ns.Domain.Sightings = {}

---@param isSecret KnownFoesIsSecret
---@return KnownFoesSightings
function ns.Domain.Sightings.New(isSecret)
  return setmetatable({ isSecret = isSecret, entries = {} }, Sightings)
end

---@param text any
---@return string?
local function nonEmpty(text)
  if type(text) == "string" and text ~= "" then
    return text
  end
  return nil
end

---Remembers a visible unit if it is a hostile player with a name and no
---secret value. Seeing a player again moves them to the front with the
---new facts.
---@param sighting KnownFoesSighting
---@param now number Seconds since the epoch; never less than in the previous call.
---@return KnownFoesSeenEnemy? seen The player as remembered; nil when the unit is ignored.
function Sightings:Add(sighting, now)
  if Secret.Contains(sighting, self.isSecret) then
    return nil
  end
  local id, name = sighting.id, nonEmpty(sighting.name)
  if type(id) ~= "string" or not name or not (sighting.isPlayer and sighting.isEnemy) then
    return nil
  end
  local level = sighting.level
  local entries = self.entries
  for i = #entries, 1, -1 do
    if entries[i].enemy.id == id then
      table.remove(entries, i)
    end
  end
  local seen = {
    id = id,
    name = name,
    surname = nonEmpty(sighting.surname),
    class = nonEmpty(sighting.class),
    race = nonEmpty(sighting.race),
    level = type(level) == "number" and level >= 1 and level or nil,
  }
  table.insert(entries, 1, { enemy = seen, at = now })
  entries[CAPACITY + 1] = nil
  return seen
end

---Returns the Enemy Players seen in the last 60 s, most recently seen first,
---and forgets the others.
---@param now number Seconds since the epoch.
---@return KnownFoesSeenEnemy[]
function Sightings:Recent(now)
  local entries, recent = self.entries, {}
  for i, entry in ipairs(entries) do
    if now - entry.at > WINDOW then
      for j = #entries, i, -1 do
        entries[j] = nil
      end
      break
    end
    recent[i] = entry.enemy
  end
  return recent
end
