-- The Recognition Alert toast. Created on the first alert, or when
-- it is unlocked. While locked (the default) it takes no mouse input, so it
-- cannot be clicked and never acts on a unit. Unlocked, it shows a preview
-- and can only be dragged; its place is saved per Character. It plays a sound
-- only when the Character's preferences say so, and can flash the client's
-- taskbar icon the same way. It appears and fades out with
-- an animation group, not an OnUpdate handler. It is drawn as a dark
-- client tooltip.

local _, ns = ...

---Set at creation: `Core.lua` resolves the strings after this file loads.
---@type KnownFoesStrings
local L

---The Character's preferences, set by `Setup` before any other call.
---@type KnownFoesCharDB
local prefs

local WIDTH, HEIGHT = 340, 62
local ICON_SIZE = 32
-- Seconds appearing and the units risen meanwhile, then seconds fully shown,
-- then seconds fading out.
local APPEAR, RISE, SHOWN, FADE = 0.2, 8, 8, 1.5
---The sound the Character chose; the default one when the client lacks it.
---@return integer
local function chosenSound()
  return SOUNDKIT[prefs.soundChoice] or SOUNDKIT[ns.Persistence.Preferences.SOUNDS[1]]
end

-- The invented Known Enemy of the sample alert.
local SAMPLE_CLASS, SAMPLE_DEATHS, SAMPLE_SINCE = "MAGE", 3, 120

-- The tooltip layouts it is drawn with, preferred first.
local LAYOUTS = { "TooltipDefaultDarkLayout", "TooltipDefaultLayout" }

---@class KnownFoesToast: Frame
---@field Icon Texture
---@field Title FontString
---@field Name FontString
---@field Details FontString
---@field Motion AnimationGroup The entrance, the time shown and the fade out.
---@field Fade Alpha The fade-out animation whose start delay is the alert duration.
---@field LockButton Button Shown below the preview while unlocked so the user can lock it in place.
---@field SetCenterColor fun(self: KnownFoesToast, r: number, g: number, b: number) From `NineSlicePanelTemplate`.

---@type KnownFoesToast?
local toast

---@type (fun(locked: boolean))?
local onLockChanged

---@return KnownFoesToast
local function create()
  L = ns.L
  local frame = CreateFrame("Frame", nil, UIParent, "NineSlicePanelTemplate") --[[@as KnownFoesToast]]
  -- The template fills its parent: without this the toast covers the screen.
  frame:ClearAllPoints()
  frame:SetSize(WIDTH, HEIGHT)
  local position = prefs.position
  if position then
    frame:SetPoint(position.point, UIParent, position.relativePoint, position.x, position.y)
  else
    frame:SetPoint("TOP", 0, -140)
  end
  frame:SetFrameStrata("HIGH")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    -- After a drag the frame is anchored to UIParent, so only that is kept.
    local point, _, relativePoint, x, y = self:GetPoint()
    prefs.position = { point = point, relativePoint = relativePoint, x = x, y = y }
  end)
  frame:SetScript("OnMouseUp", function(_, mouseButton)
    if mouseButton == "RightButton" and not prefs.locked then
      ns.Recognition.Toast.SetLocked(true)
    end
  end)
  frame:EnableMouse(false)
  frame:Hide()

  -- The client raises an error for a layout name it does not know. A layout
  -- that fails counts as a missing atlas, so the self-test reports it.
  for _, layout in ipairs(LAYOUTS) do
    if pcall(NineSliceUtil.ApplyLayoutByName, frame, layout) then
      break
    end
    ns.UI.MissingAtlases[layout] = true
  end
  frame:SetCenterColor(TOOLTIP_DEFAULT_BACKGROUND_COLOR:GetRGB())

  frame.Icon = frame:CreateTexture(nil, "ARTWORK")
  frame.Icon:SetSize(ICON_SIZE, ICON_SIZE)
  frame.Icon:SetPoint("LEFT", 14, 0)

  ---@param style KnownFoesTextStyle
  ---@param y number Offset of the line's top edge from the toast's.
  ---@return FontString
  local function addLine(style, y)
    local line = ns.UI.AddText(frame, style)
    line:SetPoint("TOPLEFT", 56, y)
    line:SetPoint("RIGHT", frame, "RIGHT", -12, 0)
    return line
  end

  frame.Title = addLine("head", -9)
  frame.Name = addLine("name", -24)
  frame.Details = addLine("dim", -42)

  frame.LockButton = ns.UI.AddButton(frame, L.ALERT_LOCK, 90, function()
    ns.Recognition.Toast.SetLocked(true)
  end)
  frame.LockButton:SetPoint("TOP", frame, "BOTTOM", 0, -4)
  frame.LockButton:Hide()

  -- One group: appear while rising into place, stay, fade out. A translation
  -- is undone when the group ends, so the first step only moves the start down.
  frame.Motion = frame:CreateAnimationGroup()
  ---@param order integer
  ---@param duration number
  ---@param offset number Units moved up.
  local function addMove(order, duration, offset)
    local move = frame.Motion:CreateAnimation("Translation") --[[@as Translation]]
    move:SetOrder(order)
    move:SetDuration(duration)
    move:SetOffset(0, offset)
  end
  ---@param order integer
  ---@param from number
  ---@param to number
  ---@param duration number
  ---@param delay number
  ---@return Alpha
  local function addAlpha(order, from, to, duration, delay)
    local alpha = frame.Motion:CreateAnimation("Alpha") --[[@as Alpha]]
    alpha:SetOrder(order)
    alpha:SetFromAlpha(from)
    alpha:SetToAlpha(to)
    alpha:SetStartDelay(delay)
    alpha:SetDuration(duration)
    return alpha
  end
  addMove(1, 0, -RISE)
  addMove(2, APPEAR, RISE)
  addAlpha(2, 0, 1, APPEAR, 0)
  frame.Fade = addAlpha(3, 1, 0, FADE, SHOWN)
  return frame
end

---Shows the preview the user drags while the toast is unlocked.
---@param frame KnownFoesToast
local function showPreview(frame)
  frame.Title:SetText(L.ALERT_TITLE)
  frame.Name:SetText(L.ALERT_PREVIEW_NAME)
  frame.Details:SetText(L.ALERT_PREVIEW_DETAILS)
  ns.UI.SetClass(frame.Icon, nil)
  frame.Name:SetTextColor(ns.UI.ClassColor(nil))
  frame.LockButton:Show()
  frame.Motion:Stop()
  frame:Show()
end

---@return KnownFoesToast
local function getToast()
  if not toast then
    local frame = create()
    -- An alert shown while unlocked gives way to the preview again.
    frame.Motion:SetScript("OnFinished", function()
      if prefs.locked then
        frame:Hide()
      else
        showPreview(frame)
      end
    end)
    toast = frame
  end
  return toast
end

ns.Recognition = ns.Recognition or {}
ns.Recognition.Toast = {}

---Notifies `callback` whenever the toast's lock state changes.
---@param callback (fun(locked: boolean))?
function ns.Recognition.Toast.OnLockChanged(callback)
  onLockChanged = callback
end

---Locks or unlocks the toast and saves the choice. Unlocked, it shows a
---preview that can be dragged and locked directly; locked, the preview goes.
---@param locked boolean
function ns.Recognition.Toast.SetLocked(locked)
  prefs.locked = locked
  if not locked then
    local frame = getToast()
    frame:EnableMouse(true)
    showPreview(frame)
  elseif toast then
    toast:EnableMouse(false)
    toast.LockButton:Hide()
    toast.Motion:Stop()
    toast:Hide()
  end
  if onLockChanged then
    onLockChanged(locked)
  end
end

---Gives the toast the Character's preferences. Call once, before any other
---function here; shows the preview at once if the toast was left unlocked.
---@param charPrefs KnownFoesCharDB
function ns.Recognition.Toast.Setup(charPrefs)
  prefs = charPrefs
  if not prefs.locked then
    ns.Recognition.Toast.SetLocked(false)
  end
end

-- How many Known Enemies a group alert names: the one in the name line and one
-- in the details line. Full names can be 24 characters or more, and the
-- details line holds about 40, so a second name there would be cut.
local GROUP_NAMES = 2

---Shows a group of alerts as one, replacing any alert on screen and restarting
---its motion. A lone alert gives the Known Enemy's name and facts; several give
---the first (the Nemesis, if it is among them) and name one more, then
---count the rest. It plays the alert sound if the Character turned it on
--- and flashes the taskbar icon if they turned that on, but neither
---again when it only adds to a group already on screen.
---@param group KnownFoesAlertGroup
---@param nemesisId string? Identifier of the Nemesis.
function ns.Recognition.Toast.Show(group, nemesisId)
  local frame = getToast()
  local shown, more = ns.Domain.Recognition.Order(group.alerts, nemesisId, GROUP_NAMES)
  local alert = shown[1]
  local knownEnemy, class = alert.knownEnemy, alert.class
  local isNemesis = knownEnemy.id == nemesisId
  local className = ns.UI.SetClass(frame.Icon, class)
  frame.Name:SetText(ns.Domain.KnownEnemies.FullName(knownEnemy))
  frame.Name:SetTextColor(ns.UI.ClassColor(class))
  if #shown == 1 and more == 0 then
    frame.Title:SetText(isNemesis and L.ALERT_TITLE_NEMESIS or L.ALERT_TITLE)
    local ago = ns.UI.AgoText(alert.since)
    if knownEnemy.kills > 0 then
      frame.Details:SetText(L.ALERT_DETAILS_KILLS:format(className, knownEnemy.deaths, knownEnemy.kills, ago))
    else
      frame.Details:SetText(L.ALERT_DETAILS:format(className, knownEnemy.deaths, ago))
    end
  else
    frame.Title:SetText(isNemesis and L.ALERT_TITLE_GROUP_NEMESIS or L.ALERT_TITLE_GROUP)
    local names = {}
    for i = 2, #shown do
      names[#names + 1] = ns.Domain.KnownEnemies.FullName(shown[i].knownEnemy)
    end
    local list = table.concat(names, ", ")
    if more > 0 then
      list = L.ALERT_GROUP_MORE:format(list, more)
    end
    frame.Details:SetText(L.ALERT_GROUP_DETAILS:format(list))
  end
  frame.LockButton:Hide()
  frame.Fade:SetStartDelay(prefs.alertDuration or SHOWN)
  frame.Motion:Stop()
  frame:Show()
  frame.Motion:Play()
  if not group.extended then
    if prefs.sound then
      PlaySound(chosenSound())
    end
    if prefs.flash then
      FlashClientIcon()
    end
  end
end

---Plays the sound the Character chose, whether or not alert sounds are on, so
---the settings can let them hear the choice.
function ns.Recognition.Toast.PlayChosenSound()
  PlaySound(chosenSound())
end

---Plays one alert with invented data, with the motion and, if the Character
---turned it on, the sound, so the user can see and hear it without meeting a
---Known Enemy. Stores nothing and shows nothing in combat. It ignores
---the Character's choice to show alerts: asking for a sample is the opt-in.
function ns.Recognition.Toast.ShowSample()
  if ns.Platform.InCombat() then
    return
  end
  -- Show reads only the name, the deaths and the kills of a Known Enemy.
  ---@type KnownFoesKnownEnemy
  ---@diagnostic disable-next-line: missing-fields
  local knownEnemy = { id = "sample", name = ns.L.ALERT_SAMPLE_NAME, deaths = SAMPLE_DEATHS, kills = 0 }
  local alert = { knownEnemy = knownEnemy, class = SAMPLE_CLASS, since = SAMPLE_SINCE }
  ns.Recognition.Toast.Show({ alerts = { alert }, at = 0, extended = false })
end
