-- The end-to-end case: a fresh copy of the addon sees an invented enemy player,
-- dies to them, records the Encounter and alerts when it sees them again. It
-- reads only the frames that copy creates.

local _, host = ...

-- Prefix for each copy's addon name, unique per copy so named frames never
-- collide in `_G` across locales or repeated runs.
local ADDON = "KnownFoesSelfTestCopy"
local copies = 0
-- 2027-01-15 08:00 UTC, in the scripted game.
local START = 1800000000
-- Combat log flags of a hostile player.
local HOSTILE_PLAYER = 0x548

---Runs the copy's files into a new namespace, in the given locale.
---@param locale string
---@return table ns
---@return string addon The unique addon name given to this copy.
function host.Instantiate(locale)
  copies = copies + 1
  local addon = ADDON .. copies
  local ns = { Script = { locale = locale, now = START } }
  for _, chunk in ipairs(host.files) do
    chunk(addon, ns)
  end
  return ns, addon
end

---@return table<Frame, true> frames The children of `UIParent`.
function host.ScreenFrames()
  local frames = {}
  for _, frame in ipairs({ UIParent:GetChildren() }) do
    frames[frame] = true
  end
  return frames
end

---@param frame Frame
---@param texts table<string, true> Receives the text of each font string on the frame.
local function collectTexts(frame, texts)
  for _, region in ipairs({ frame:GetRegions() }) do
    if region:GetObjectType() == "FontString" then
      local text = (region --[[@as FontString]]):GetText()
      if text then
        texts[text] = true
      end
    end
  end
end

---Tells whether a visible frame created since `before` shows both texts.
---@param before table<Frame, true>
---@param title string
---@param name string
---@return boolean
local function alertShows(before, title, name)
  for frame in pairs(host.ScreenFrames()) do
    if not before[frame] and frame:IsVisible() then
      local texts = {}
      collectTexts(frame, texts)
      if texts[title] and texts[name] then
        return true
      end
    end
  end
  return false
end

host.LoopName = "sighting, death, Encounter and alert"

---Runs the case in one locale, replacing the copy's saved data. Raises an error
---naming the step that failed. The copy's alert is hidden after a pass.
---@param locale string
function host.Loop(locale)
  local before = host.ScreenFrames()
  KnownFoesDB = nil
  KnownFoesCharDB = { schema = 1, alerts = true, sound = false, locked = true, minimapButton = false }
  local ns, addon = host.Instantiate(locale)
  local script = ns.Script --[[@as SelfTestScript]]
  assert(ns.L.ALERT_TITLE == ns.locales[locale].ALERT_TITLE, "the copy does not use the forced locale")
  script.Fire("ADDON_LOADED", addon)
  script.Fire("PLAYER_LOGIN")
  script.Fire("PLAYER_ENTERING_WORLD")

  local enemy = {
    id = "Player-0-5E1F7E57",
    isPlayer = true,
    isEnemy = true,
    name = "Testfoe",
    surname = "Selftest",
    class = "MAGE",
    race = "Orc",
    level = 20,
  }
  local fullName = ns.Domain.KnownEnemies.FullName(enemy)
  local title = ns.L.ALERT_TITLE
  -- With one Known Enemy, that one is the Nemesis.
  local nemesisTitle = ns.L.ALERT_TITLE_NEMESIS

  script.units.target = enemy
  script.Fire("PLAYER_TARGET_CHANGED")
  assert(not alertShows(before, title, fullName), "sighting: an alert for a player with no Encounter")

  script.death = {
    playerGUID = "Player-0-5E1F0000",
    zone = "Test Zone",
    subzone = "Test Subzone",
    character = { name = "Tester", level = 20 },
    events = {
      {
        sourceGUID = enemy.id,
        sourceName = fullName,
        sourceFlags = HOSTILE_PLAYER,
        destGUID = "Player-0-5E1F0000",
        timestamp = script.now,
      },
    },
  }
  script.Fire("PLAYER_DEAD")
  local encounters = KnownFoesDB.encounters
  assert(#encounters == 1, "death: expected 1 Encounter, found " .. #encounters)
  local recorded = encounters[1].enemy
  assert(
    recorded.id == enemy.id and recorded.class == enemy.class and recorded.level == enemy.level,
    "death: the Encounter does not hold the player seen"
  )

  script.now = script.now + 10
  script.units.nameplate1 = enemy
  script.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
  assert(alertShows(before, nemesisTitle, fullName), "alert: none on screen for the Known Enemy seen again")
  ns.Recognition.Toast.SetLocked(true)
end
