-- Per-Character preferences in the `KnownFoesCharDB` SavedVariable. Pure Lua:
-- the caller passes the saved table in and assigns the result back.

local _, ns = ...

local Schema = ns.Persistence.Schema

---Where the Recognition Alert toast sits: one of its points anchored to a
---point of `UIParent`, offset in UI units. Absent until the user moves it.
---@class KnownFoesAlertPosition
---@field point FramePoint
---@field relativePoint FramePoint
---@field x number
---@field y number

---The per-Character SavedVariable, schema v1.
---@class KnownFoesCharDB
---@field schema 1
---@field alerts boolean Recognition Alerts are shown.
---@field sound boolean Alerts play a sound; off by default.
---@field locked boolean The alert cannot be dragged and takes no mouse input.
---@field position KnownFoesAlertPosition? Absent: the default place.
---@field minimapButton boolean The addon's minimap button is shown.
---@field flash boolean Alerts flash the client's taskbar icon; off by default.
---@field tooltip boolean Known Enemy count is added to unit tooltips.
---@field soundChoice string Key of the alert sound in `Preferences.SOUNDS`; the sound
---plays only while `sound` is on.
---@field alertCooldown integer Minimum seconds between alerts for the same Known Enemy.
---@field alertDuration integer Seconds an alert stays fully visible before fading out.
---@field minimapAngle number? Where the minimap button sits on the minimap's edge, in
---degrees counterclockwise from the right, from 0 up to 360. Absent: the default place.

ns.Persistence.Preferences = {}

---The schema `KnownFoesCharDB` is written in.
local VERSION = 1

-- No migrations yet: v1 is the first schema the addon writes.
local MIGRATIONS = {}

---Every boolean preference with its default.
local DEFAULTS = {
  alerts = true,
  sound = false,
  locked = true,
  minimapButton = true,
  flash = false,
  tooltip = true,
}

---The alert sounds to choose from: `SOUNDKIT` keys, the default first.
---@type string[]
ns.Persistence.Preferences.SOUNDS =
  { "RAID_WARNING", "READY_CHECK", "UI_RAID_BOSS_WHISPER_WARNING", "ALARM_CLOCK_WARNING_3" }
local SOUNDS = ns.Persistence.Preferences.SOUNDS

---Alert cooldown choices in seconds; default is 300 (5 minutes).
---@type integer[]
ns.Persistence.Preferences.COOLDOWNS = { 60, 180, 300, 600, 900, 1800 }
local COOLDOWNS = ns.Persistence.Preferences.COOLDOWNS
local DEFAULT_COOLDOWN = 300

---Alert visibility duration choices in seconds; default is 8.
---@type integer[]
ns.Persistence.Preferences.DURATIONS = { 4, 6, 8, 12, 15 }
local DURATIONS = ns.Persistence.Preferences.DURATIONS
local DEFAULT_DURATION = 8

---@param list any[]
---@param value any
---@return integer? index
local function indexOf(list, value)
  for i, item in ipairs(list) do
    if item == value then
      return i
    end
  end
end

---The sound after `choice` in the list, wrapping around. An unlisted choice
---gives the default.
---@param choice string
---@return string
function ns.Persistence.Preferences.NextSound(choice)
  local index = indexOf(SOUNDS, choice)
  return SOUNDS[index and index % #SOUNDS + 1 or 1]
end

---The cooldown after `choice` in the list, wrapping around. An unlisted choice
---gives the default.
---@param choice integer
---@return integer
function ns.Persistence.Preferences.NextCooldown(choice)
  local index = indexOf(COOLDOWNS, choice)
  return index and COOLDOWNS[index % #COOLDOWNS + 1] or DEFAULT_COOLDOWN
end

---The alert duration after `choice` in the list, wrapping around. An unlisted
---choice gives the default.
---@param choice integer
---@return integer
function ns.Persistence.Preferences.NextDuration(choice)
  local index = indexOf(DURATIONS, choice)
  return index and DURATIONS[index % #DURATIONS + 1] or DEFAULT_DURATION
end

local POINTS = {
  TOPLEFT = true,
  TOP = true,
  TOPRIGHT = true,
  LEFT = true,
  CENTER = true,
  RIGHT = true,
  BOTTOMLEFT = true,
  BOTTOM = true,
  BOTTOMRIGHT = true,
}

---@param position any
---@return boolean
local function isPosition(position)
  return type(position) == "table"
    and POINTS[position.point] == true
    and POINTS[position.relativePoint] == true
    and type(position.x) == "number"
    and type(position.y) == "number"
end

---@param angle any
---@return boolean
local function isAngle(angle)
  -- NaN fails both comparisons.
  return type(angle) == "number" and angle >= 0 and angle < 360
end

---@return KnownFoesCharDB
local function defaults()
  ---@type table<string, any>
  local prefs = {
    schema = VERSION,
    soundChoice = SOUNDS[1],
    alertCooldown = DEFAULT_COOLDOWN,
    alertDuration = DEFAULT_DURATION,
  }
  for key, default in pairs(DEFAULTS) do
    prefs[key] = default
  end
  return prefs --[[@as KnownFoesCharDB]]
end

---Returns the preferences to use: the defaults when nothing is saved, or the
---saved ones migrated to the current schema with each malformed value
---replaced by its default. Repairs the saved table in place. Data that
---is not a table, has no schema, or has a schema this version cannot migrate
---is left untouched and fresh defaults are returned, so the addon keeps
---working; the caller must not assign them back.
---@param saved any The SavedVariable's value at `ADDON_LOADED`.
---@return KnownFoesCharDB prefs
---@return "unknown-data"? reason When the saved data is not understood.
function ns.Persistence.Preferences.Open(saved)
  if saved == nil then
    return defaults()
  end
  local prefs = type(saved) == "table" and Schema.Migrate(saved, MIGRATIONS, VERSION)
  if not prefs then
    return defaults(), "unknown-data"
  end
  for key, default in pairs(DEFAULTS) do
    if type(prefs[key]) ~= "boolean" then
      prefs[key] = default
    end
  end
  if not indexOf(SOUNDS, prefs.soundChoice) then
    prefs.soundChoice = SOUNDS[1]
  end
  if not indexOf(COOLDOWNS, prefs.alertCooldown) then
    prefs.alertCooldown = DEFAULT_COOLDOWN
  end
  if not indexOf(DURATIONS, prefs.alertDuration) then
    prefs.alertDuration = DEFAULT_DURATION
  end
  if not isPosition(prefs.position) then
    prefs.position = nil
  end
  if not isAngle(prefs.minimapAngle) then
    prefs.minimapAngle = nil
  end
  return prefs
end
