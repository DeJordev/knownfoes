-- Every surface of the addon, shown one at a time by a copy that holds invented
-- Encounters. It opens views through the copy's own functions and clicks only
-- the copy's own buttons.

local _, host = ...

-- Combat log flags of a hostile player.
local HOSTILE_PLAYER = 0x548
-- Seconds between two scripted deaths: longer than a sighting or alert lasts.
local APART = 3600
-- Rows of the picker.
local PICKER_ROWS = 10
-- The one of `ENEMIES` with the most deaths: the Nemesis.
local NEMESIS_INDEX = 2

-- Invented players, with names and places about as long as real ones get.
-- `unseen` was never in sight, so their class is unknown. `gap` is the seconds
-- between their deaths, `APART` by default; a short one makes a streak, which
-- the history's detail then shows. `kills` are killing blows the Character
-- lands on them after their deaths. The newest one's detail is the one the
-- self-test opens.
local ENEMIES = {
  { name = "Testfoe", surname = "Selftest", class = "MAGE", race = "Orc", level = 20, deaths = 3 },
  { name = "Grimtusk", surname = "Bloodaxe", class = "WARRIOR", race = "Tauren", level = 60, deaths = 7 },
  {
    name = "Shadowthorn",
    surname = "Nightwhisper",
    class = "DRUID",
    race = "NightElf",
    level = 22,
    deaths = 1,
    kills = 2,
  },
  { name = "Unseen", surname = "Stranger", level = 20, deaths = 3, gap = 120, unseen = true, kills = 1 },
}
-- One of `ENEMIES` with more kills than deaths, never muted: an alert shows them.
local KILLS_INDEX = 3

---The canvas of the settings category registered last: the copy's, once it has
---logged in.
---@type Frame?
local panel
local hooked = false

local function watchSettings()
  if not hooked then
    hooked = true
    hooksecurefunc(Settings, "RegisterCanvasLayoutCategory", function(frame)
      panel = frame
    end)
  end
end

---One state of one view.
---@class SelfTestSurface
---@field name string
---@field expect string Key of a string that is on screen when the surface is.
---@field open fun(copy: SelfTestCopy)
---@field escape boolean? Whether Escape closes it.
---@field tooltip (fun(region: table): boolean)? Finds a row whose tooltip is checked.

---A copy of the addon ready to show its surfaces.
---@class SelfTestCopy
---@field ns table The copy's namespace.
---@field owned table<Frame, true> The screen frames the copy created.
---@field panel Frame? The copy's settings canvas.
---@field settingsOpen boolean?

---Runs `action` and takes as the copy's own the screen frames that appeared
---meanwhile. Only for actions that run the copy's code alone: any other frame,
---the client's or another addon's, must never be checked or hidden.
---@param copy SelfTestCopy
---@param action fun()
local function claim(copy, action)
  local before = host.ScreenFrames()
  local ok, problem = pcall(action)
  for frame in pairs(host.ScreenFrames()) do
    if not before[frame] then
      copy.owned[frame] = true
    end
  end
  if not ok then
    error(problem, 0)
  end
end

---@param copy SelfTestCopy
---@return Frame[] roots The copy's frames, shown or not.
local function roots(copy)
  local found = {}
  for frame in pairs(copy.owned) do
    found[#found + 1] = frame
  end
  found[#found + 1] = copy.panel
  return found
end

---@param region table
---@param wanted fun(region: table): boolean
---@return table? found The first visible region that passes, `region` included.
local function find(region, wanted)
  if not region:IsVisible() then
    return nil
  end
  if wanted(region) then
    return region
  end
  if region.GetChildren then
    for _, child in ipairs({ region:GetChildren() }) do
      local found = find(child, wanted)
      if found then
        return found
      end
    end
  end
  return nil
end

---Clicks the first visible button of the copy that passes.
---@param copy SelfTestCopy
---@param what string
---@param wanted fun(button: table): boolean
local function click(copy, what, wanted)
  for _, root in ipairs(roots(copy)) do
    local button = find(root, function(region)
      return region:GetObjectType() == "Button" and wanted(region)
    end)
    if button then
      button:Click()
      return
    end
  end
  error("no button to click: " .. what, 0)
end

---@param copy SelfTestCopy
---@param key string A string ID of the button's label.
local function press(copy, key)
  local label = copy.ns.L[key]
  click(copy, label, function(button)
    for _, found in ipairs(host.Checks.Texts({ button })) do
      if found.text == label then
        return true
      end
    end
    return false
  end)
end

---Types `text` in the copy's visible note box, as the user would.
---@param copy SelfTestCopy
---@param text string
local function writeNote(copy, text)
  for _, root in ipairs(roots(copy)) do
    local box = find(root, function(region)
      return region:GetObjectType() == "EditBox"
    end)
    if box then
      box:SetText(text)
      box:GetScript("OnTextChanged")(box, true)
      return
    end
  end
  error("no note box to type in", 0)
end

---@param enemy table One of `ENEMIES`.
---@return table sighting
local function sighting(index, enemy)
  return {
    id = ("Player-0-5E1F%04X"):format(index),
    isPlayer = true,
    isEnemy = true,
    name = enemy.name,
    surname = enemy.surname,
    class = enemy.class,
    race = enemy.race,
    level = enemy.level,
  }
end

---Puts an invented player in sight, long after anything that happened before.
---@param copy SelfTestCopy
---@param index integer
local function see(copy, index)
  local script = copy.ns.Script
  script.now = script.now + APART
  script.units.nameplate1 = sighting(index, ENEMIES[index])
  script.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
end

---Brings several of the invented players into view at the same moment.
---@param copy SelfTestCopy
---@param indexes integer[] Which of `ENEMIES`.
local function seeTogether(copy, indexes)
  local script = copy.ns.Script
  script.now = script.now + APART
  for position, index in ipairs(indexes) do
    local unit = "nameplate" .. position
    script.units[unit] = sighting(index, ENEMIES[index])
    script.Fire("NAME_PLATE_UNIT_ADDED", unit)
  end
end

---Plays the invented deaths, so the copy records them as it would real ones.
---@param copy SelfTestCopy
local function seed(copy)
  local ns, script = copy.ns, copy.ns.Script
  for index, enemy in ipairs(ENEMIES) do
    for _ = 1, enemy.deaths do
      script.units.nameplate1 = nil
      script.now = script.now + (enemy.gap or APART)
      if not enemy.unseen then
        see(copy, index)
      end
      script.death = {
        playerGUID = "Player-0-5E1F0000",
        zone = "Eastern Plaguelands",
        subzone = "Light's Hope Chapel",
        character = { name = "Tester", surname = "Selftest", level = 20 },
        events = {
          {
            sourceGUID = sighting(index, enemy).id,
            sourceName = ns.Domain.KnownEnemies.FullName(enemy),
            sourceFlags = HOSTILE_PLAYER,
            destGUID = "Player-0-5E1F0000",
            timestamp = script.now,
          },
        },
      }
      script.Fire("PLAYER_DEAD")
    end
    for _ = 1, enemy.kills or 0 do
      script.now = script.now + (enemy.gap or APART)
      script.kill = {
        playerGUID = "Player-0-5E1F0000",
        zone = "Eastern Plaguelands",
        subzone = "Light's Hope Chapel",
        character = { name = "Tester", surname = "Selftest", level = 20 },
      }
      script.Fire("PARTY_KILL", "Player-0-5E1F0000", sighting(index, enemy).id)
    end
  end
  script.units.nameplate1 = nil
end

---Creates a copy in the locale, replacing the copy's saved data with invented
---Encounters. Nothing is shown yet.
---@param locale string
---@return SelfTestCopy
function host.SurfaceCopy(locale)
  watchSettings()
  panel = nil
  KnownFoesDB = nil
  KnownFoesCharDB = { schema = 1, alerts = false, sound = false, locked = true, minimapButton = false }
  local ns, addon = host.Instantiate(locale)
  local script = ns.Script --[[@as SelfTestScript]]
  script.Fire("ADDON_LOADED", addon)
  script.Fire("PLAYER_LOGIN")
  script.Fire("PLAYER_ENTERING_WORLD")
  ---@type SelfTestCopy
  local copy = { ns = ns, owned = {}, panel = panel }
  claim(copy, function()
    seed(copy)
  end)
  return copy
end

---In order: each surface starts from the one before.
---@type SelfTestSurface[]
host.Surfaces = {
  {
    name = "history list",
    expect = "SEARCH",
    escape = true,
    tooltip = function(region)
      return region.knownEnemy ~= nil
    end,
    open = function(copy)
      claim(copy, function()
        copy.ns.History.Toggle(KnownFoesDB --[[@as KnownFoesDB]])
      end)
    end,
  },
  {
    -- The newest Known Enemy has kills, so their rows say so.
    name = "history detail",
    expect = "OUTCOME_KILL",
    open = function(copy)
      click(copy, "a Known Enemy", function(button)
        return button.knownEnemy ~= nil
      end)
    end,
  },
  {
    -- The longest note there is, in the locale's own words, so that the box
    -- and the label next to it are checked at their fullest.
    name = "history detail, note",
    expect = "HISTORY_NOTE",
    open = function(copy)
      writeNote(copy, ("W"):rep(copy.ns.Persistence.Store.NOTE_MAX))
    end,
  },
  {
    name = "history list, note",
    expect = "SEARCH",
    tooltip = function(region)
      return region.knownEnemy ~= nil and region.knownEnemy.note ~= nil
    end,
    open = function(copy)
      press(copy, "BACK")
    end,
  },
  {
    name = "history detail, muted",
    expect = "MUTED",
    open = function(copy)
      click(copy, "a Known Enemy", function(button)
        return button.knownEnemy ~= nil
      end)
      press(copy, "MUTE")
    end,
  },
  {
    name = "history detail, confirming",
    expect = "CANCEL",
    open = function(copy)
      press(copy, "DELETE")
    end,
  },
  {
    name = "settings",
    expect = "SETTINGS_PER_CHARACTER",
    open = function(copy)
      copy.ns.History.Close()
      copy.settingsOpen = true
      copy.ns.Settings.Open()
    end,
  },
  {
    name = "settings, confirming",
    expect = "CANCEL",
    open = function(copy)
      press(copy, "SETTINGS_RESET")
    end,
  },
  {
    name = "alert",
    expect = "ALERT_TITLE",
    open = function(copy)
      host.CloseCopy(copy)
      host.ShowAlert(copy)
    end,
  },
  {
    name = "alert, Nemesis",
    expect = "ALERT_TITLE_NEMESIS",
    open = function(copy)
      host.CloseCopy(copy)
      host.ShowAlert(copy, NEMESIS_INDEX)
    end,
  },
  {
    name = "alert, group",
    expect = "ALERT_TITLE_GROUP",
    open = function(copy)
      host.CloseCopy(copy)
      KnownFoesCharDB.alerts = true
      claim(copy, function()
        seeTogether(copy, { 1, 3, 4 })
      end)
    end,
  },
  {
    -- The longest group text: the Nemesis leads, one is named, two are counted.
    name = "alert, group, Nemesis",
    expect = "ALERT_TITLE_GROUP_NEMESIS",
    open = function(copy)
      host.CloseCopy(copy)
      KnownFoesCharDB.alerts = true
      claim(copy, function()
        seeTogether(copy, { 1, NEMESIS_INDEX, 3, 4 })
      end)
    end,
  },
  {
    -- The longer details line, with deaths and kills.
    name = "alert, kills",
    expect = "ALERT_TITLE",
    open = function(copy)
      host.CloseCopy(copy)
      host.ShowAlert(copy, KILLS_INDEX)
    end,
  },
  {
    -- Clicks the settings' own button, so it also checks that the button is
    -- there and that it shows the alert. The copy's sound is off.
    name = "alert, sample",
    expect = "ALERT_SAMPLE_NAME",
    open = function(copy)
      host.CloseCopy(copy)
      copy.settingsOpen = true
      copy.ns.Settings.Open()
      press(copy, "SETTINGS_SAMPLE")
      copy.settingsOpen = false
      pcall(HideUIPanel, SettingsPanel)
    end,
  },
  {
    name = "alert, unlocked",
    expect = "ALERT_PREVIEW_NAME",
    open = function(copy)
      claim(copy, function()
        copy.ns.Recognition.Toast.SetLocked(false)
      end)
    end,
  },
  {
    name = "picker",
    expect = "PICKER_TITLE",
    escape = true,
    tooltip = function(region)
      return region:GetObjectType() == "Button" and region.Label ~= nil
    end,
    open = function(copy)
      copy.ns.Recognition.Toast.SetLocked(true)
      local seen = {}
      for i = 1, PICKER_ROWS do
        seen[i] = sighting(i, ENEMIES[(i - 1) % #ENEMIES + 1])
      end
      claim(copy, function()
        copy.ns.Recording.Picker.Show(seen, function() end)
      end)
    end,
  },
}

---Shows an alert for a Known Enemy who is not muted, restarting its animation.
---@param copy SelfTestCopy
---@param index integer? Which of `ENEMIES`; by default one who is not the Nemesis.
function host.ShowAlert(copy, index)
  KnownFoesCharDB.alerts = true
  claim(copy, function()
    see(copy, index or 1)
  end)
end

---Tells whether the surface's own text is on screen.
---@param copy SelfTestCopy
---@param surface SelfTestSurface
---@return boolean
---@return Frame[] roots The copy's frames, for the checks.
---@return Frame? holder The one showing that text.
function host.OnScreen(copy, surface)
  local expected = copy.ns.L[surface.expect]
  local all = roots(copy)
  for _, root in ipairs(all) do
    for _, found in ipairs(host.Checks.Texts({ root })) do
      if found.text == expected then
        return true, all, root
      end
    end
  end
  return false, all
end

---Takes everything the copy shows off the screen.
---@param copy SelfTestCopy
function host.CloseCopy(copy)
  -- Each step on its own: one that fails must not leave the others on screen.
  pcall(copy.ns.History.Close)
  pcall(copy.ns.Recognition.Toast.SetLocked, true)
  if copy.settingsOpen then
    copy.settingsOpen = false
    pcall(HideUIPanel, SettingsPanel)
  end
  for _, root in ipairs(roots(copy)) do
    pcall(root.Hide, root)
  end
end
