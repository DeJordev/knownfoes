-- The addon's category in the Blizzard Settings panel: alerts on/off,
-- alert sound on/off and which sound, flashing the taskbar icon, the alert
-- lock, a sample alert, the minimap button, the muted list, and reset all data
-- with a confirmation. It is a canvas category, a plain frame the panel shows,
-- with no background of its own: client check boxes and buttons, and the muted
-- list in an inset. Its contents are built the first time it is
-- shown and refreshed from the saved data each time. It registers no events.

local _, ns = ...

local KnownEnemies = ns.Domain.KnownEnemies
local Store = ns.Persistence.Store
local Toast = ns.Recognition.Toast
local AddButton, AddList, AddText = ns.UI.AddButton, ns.UI.AddList, ns.UI.AddText
local FullName = KnownEnemies.FullName

---@class KnownFoesMutedRow: Frame
---@field Icon Texture
---@field Name FontString
---@field Unmute Button
---@field knownEnemy KnownFoesKnownEnemy

---@param panel Frame
---@param db KnownFoesDB
---@param prefs KnownFoesCharDB
local function build(panel, db, prefs)
  local L = ns.L

  local title = ns.UI.AddSectionHeader(panel, L.SETTINGS_TITLE, L.SETTINGS_PER_CHARACTER)
  title:SetPoint("TOPLEFT", 16, -16)

  local AddCheckbox = ns.UI.AddCheckbox
  -- `UICheckButtonTemplate` is 32 units tall, so step by 34 to keep a small gap.
  ---@param index integer
  ---@return number y The check box's offset from the panel's top.
  local function checkboxY(index)
    return -84 - (index - 1) * 34
  end
  local showAlerts = AddCheckbox(panel, checkboxY(1), L.SETTINGS_ALERTS, function(checked)
    prefs.alerts = checked
  end)
  local showSound = AddCheckbox(panel, checkboxY(2), L.SETTINGS_SOUND, function(checked)
    prefs.sound = checked
  end)
  local showFlash = AddCheckbox(panel, checkboxY(3), L.SETTINGS_FLASH, function(checked)
    prefs.flash = checked
  end)
  local showTooltip = AddCheckbox(panel, checkboxY(4), L.SETTINGS_TOOLTIP, function(checked)
    prefs.tooltip = checked
  end)
  local showMinimap = AddCheckbox(panel, checkboxY(5), L.SETTINGS_MINIMAP, function(checked)
    ns.MinimapAccess.SetButtonShown(checked)
  end)

  -- Cycle buttons for sound, cooldown and duration, then alert position and sample.
  local Preferences = ns.Persistence.Preferences
  local choice
  ---@param key string
  local function labelChoice(key)
    choice:SetText(L.SETTINGS_SOUND_CHOICE:format(L["SOUND_" .. key]))
  end
  choice = AddButton(panel, "", 220, function()
    prefs.soundChoice = Preferences.NextSound(prefs.soundChoice)
    labelChoice(prefs.soundChoice)
    Toast.PlayChosenSound()
  end)
  choice:SetPoint("TOPLEFT", 16, checkboxY(6))

  local cooldownButton
  ---@param seconds integer
  local function labelCooldown(seconds)
    cooldownButton:SetText(L.SETTINGS_COOLDOWN:format(math.floor(seconds / 60)))
  end
  cooldownButton = AddButton(panel, "", 200, function()
    prefs.alertCooldown = Preferences.NextCooldown(prefs.alertCooldown)
    labelCooldown(prefs.alertCooldown)
  end)
  cooldownButton:SetPoint("LEFT", choice, "RIGHT", 8, 0)

  local durationButton
  ---@param seconds integer
  local function labelDuration(seconds)
    durationButton:SetText(L.SETTINGS_DURATION:format(seconds))
  end
  durationButton = AddButton(panel, "", 170, function()
    prefs.alertDuration = Preferences.NextDuration(prefs.alertDuration)
    labelDuration(prefs.alertDuration)
  end)
  durationButton:SetPoint("LEFT", cooldownButton, "RIGHT", 8, 0)

  local moveButton
  ---@param locked boolean
  local function labelMove(locked)
    moveButton:SetText(locked and L.SETTINGS_MOVE_ALERT or L.SETTINGS_LOCK_ALERT)
  end
  moveButton = AddButton(panel, "", 200, function()
    Toast.SetLocked(not prefs.locked)
  end)
  moveButton:SetPoint("TOPLEFT", 16, checkboxY(6) - 30)
  Toast.OnLockChanged(labelMove)

  local sample = AddButton(panel, L.SETTINGS_SAMPLE, 200, Toast.ShowSample)
  sample:SetPoint("LEFT", moveButton, "RIGHT", 8, 0)

  local mutedTitle = AddText(panel, "section")
  mutedTitle:SetPoint("TOPLEFT", 16, checkboxY(6) - 64)
  mutedTitle:SetText(L.SETTINGS_MUTED)
  local inset = ns.UI.AddInset(panel)
  inset:SetPoint("TOPLEFT", 12, checkboxY(6) - 84)
  inset:SetPoint("BOTTOMRIGHT", -16, 84)

  ---@type fun()
  local refresh

  local mutedList = AddList(panel, function(frame, knownEnemy)
    local row = frame --[[@as KnownFoesMutedRow]]
    if not row.Name then
      row.Icon = row:CreateTexture(nil, "ARTWORK")
      row.Icon:SetSize(16, 16)
      row.Icon:SetPoint("LEFT", 8, 0)
      row.Unmute = AddButton(row, L.UNMUTE, 120, function()
        Store.SetMuted(db, row.knownEnemy.id, false)
        ns.History.Close()
        refresh()
      end)
      row.Unmute:SetPoint("RIGHT", -2, 0)
      row.Name = AddText(row, "name")
      row.Name:SetPoint("LEFT", 30, 0)
      row.Name:SetPoint("RIGHT", row.Unmute, "LEFT", -8, 0)
    end
    row.knownEnemy = knownEnemy
    ns.UI.SetClass(row.Icon, knownEnemy.class)
    row.Name:SetText(FullName(knownEnemy))
    row.Name:SetTextColor(ns.UI.ClassColor(knownEnemy.class))
  end, "Frame")
  mutedList:SetPoint("TOPLEFT", inset, "TOPLEFT", 4, -4)
  mutedList:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -22, 4)

  local mutedEmpty = AddText(panel, "dim")
  mutedEmpty:SetPoint("TOPLEFT", mutedList, "TOPLEFT", 8, -8)
  mutedEmpty:SetText(L.SETTINGS_MUTED_EMPTY)

  -- Reset all data, asked for in place: the question says what goes and that
  -- it cannot be undone, and only its own button carries it out.
  local resetButton, confirmButton, cancelButton
  local confirmText = AddText(panel, "data")
  confirmText:SetPoint("BOTTOMLEFT", 16, 48)
  confirmText:SetPoint("RIGHT", -16, 0)
  confirmText:SetWordWrap(true)

  ---@param asking boolean
  local function showConfirm(asking)
    confirmText:SetShown(asking)
    confirmButton:SetShown(asking)
    cancelButton:SetShown(asking)
    resetButton:SetEnabled(not asking and #db.encounters > 0)
  end

  resetButton = AddButton(panel, L.SETTINGS_RESET, 200, function()
    confirmText:SetText(L.SETTINGS_RESET_CONFIRM:format(#db.encounters))
    showConfirm(true)
  end)
  resetButton:SetPoint("BOTTOMLEFT", 16, 16)
  confirmButton = AddButton(panel, L.SETTINGS_RESET_CONFIRM_BUTTON, 120, function()
    Store.Reset(db)
    ns.History.Close()
    refresh()
  end, "danger")
  confirmButton:SetPoint("LEFT", resetButton, "RIGHT", 8, 0)
  cancelButton = AddButton(panel, L.CANCEL, 100, function()
    showConfirm(false)
  end)
  cancelButton:SetPoint("LEFT", confirmButton, "RIGHT", 8, 0)

  refresh = function()
    showAlerts(prefs.alerts)
    showSound(prefs.sound)
    showFlash(prefs.flash)
    showTooltip(prefs.tooltip)
    showMinimap(prefs.minimapButton)
    labelChoice(prefs.soundChoice)
    labelCooldown(prefs.alertCooldown)
    labelDuration(prefs.alertDuration)
    labelMove(prefs.locked)
    local muted = {}
    for _, knownEnemy in ipairs(KnownEnemies.FromEncounters(db.encounters)) do
      if Store.IsMuted(db, knownEnemy.id) then
        muted[#muted + 1] = knownEnemy
      end
    end
    ns.UI.SetItems(mutedList, KnownEnemies.Sort(muted, "name"))
    mutedEmpty:SetShown(#muted == 0)
    showConfirm(false)
  end
  panel:SetScript("OnHide", function()
    ns.UI.SetItems(mutedList, {})
  end)
  return refresh
end

ns.Settings = {}

---The ID of the registered category; nil until `Register`.
---@type integer?
local categoryID

---Adds the addon's category to the Blizzard Settings panel. Call once, after
---the saved data is open. Its contents are built when first shown.
---@param db KnownFoesDB
---@param prefs KnownFoesCharDB Changed in place by the checkboxes.
function ns.Settings.Register(db, prefs)
  local panel = CreateFrame("Frame")
  ---@type fun()?
  local refresh
  panel:SetScript("OnShow", function(self)
    refresh = refresh or build(self, db, prefs)
    refresh()
  end)
  local category = Settings.RegisterCanvasLayoutCategory(panel, ns.L.SETTINGS_TITLE)
  Settings.RegisterAddOnCategory(category)
  categoryID = category:GetID()
end

---Opens the Settings panel on the addon's category. Call after `Register`, and
---only out of combat.
function ns.Settings.Open()
  Settings.OpenToCategory(categoryID)
end
