-- Access from the minimap: the entry in the client's addon compartment,
-- declared in the TOC, and the addon's own minimap button. In both, a left
-- click opens or closes the history window, a right click opens the Settings
-- category, and hovering shows a tooltip. The history is read only on hover or
-- click: no events and no OnUpdate.

local addonName, ns = ...

local KnownEnemies = ns.Domain.KnownEnemies
local Ring = ns.Domain.Ring

-- The same icon as the TOC's `IconTexture`.
local ICON = "Interface\\Icons\\INV_Misc_Spyglass_03"
local BORDER = "Interface\\Minimap\\MiniMap-TrackingBorder"
local HIGHLIGHT = "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight"
-- Where the button sits until the user drags it: bottom left.
local DEFAULT_ANGLE = 225
-- How far outside the minimap's half width the button's centre sits.
local EDGE = 5

---The account-wide history, or nil when the saved data is not understood.
---@type KnownFoesDB?
local db

---The Character's preferences, set by `Setup`.
---@type KnownFoesCharDB
local prefs

---@type Button?
local button

---@param mouseButton string `"RightButton"` opens the settings; any other, the history.
local function click(mouseButton)
  if not db then
    print(ns.L.DATA_UNREADABLE)
  elseif mouseButton ~= "RightButton" then
    ns.History.Toggle(db)
  elseif ns.Platform.InCombat() then
    print(ns.L.SETTINGS_IN_COMBAT)
  else
    ns.Settings.Open()
  end
end

---@param owner Frame The tooltip is shown next to it.
local function showTooltip(owner)
  local L = ns.L
  GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
  GameTooltip:SetText(L.SETTINGS_TITLE)
  if not db then
    GameTooltip:AddLine(L.DATA_UNREADABLE, 1, 1, 1, true)
  else
    local activity = KnownEnemies.Activity(db.encounters, ns.Platform.TodayStart())
    GameTooltip:AddLine(L.TOOLTIP_KNOWN_ENEMIES:format(activity.knownEnemies), 1, 1, 1)
    local last = activity.last
    if last then
      local ago = ns.UI.AgoText(ns.Platform.Now() - last.time)
      GameTooltip:AddLine(L.TOOLTIP_LAST_DEATH:format(KnownEnemies.FullName(last.enemy), ago), 1, 1, 1)
    else
      GameTooltip:AddLine(L.TOOLTIP_NO_DEATHS, 1, 1, 1)
    end
    GameTooltip:AddLine(L.TOOLTIP_DEATHS_TODAY:format(activity.today), 1, 1, 1)
    GameTooltip:AddLine(L.TOOLTIP_LEFT_CLICK)
    GameTooltip:AddLine(L.TOOLTIP_RIGHT_CLICK)
  end
  GameTooltip:Show()
end

local function hideTooltip()
  GameTooltip:Hide()
end

---Puts the button on the minimap's edge at the saved angle.
---@param frame Button
local function place(frame)
  local x, y = Ring.Offset(prefs.minimapAngle or DEFAULT_ANGLE, Minimap:GetWidth() / 2 + EDGE)
  frame:ClearAllPoints()
  frame:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

---Saves the direction the button was dropped in and snaps it back to the edge.
---@param frame Button
local function onDragStop(frame)
  frame:StopMovingOrSizing()
  local x, y = frame:GetCenter()
  local centerX, centerY = Minimap:GetCenter()
  if x and centerX then
    prefs.minimapAngle = Ring.Angle(x - centerX, y - centerY)
  end
  place(frame)
end

---Named (`KnownFoesMinimapButton`) so minimap button collectors that gather the
---minimap's named children, such as EllesmereUI's, can take it. The name
---must not end in a digit: EllesmereUI skips those.
---@return Button
local function create()
  local frame = CreateFrame("Button", addonName .. "MinimapButton", Minimap) --[[@as Button]]
  frame:SetSize(31, 31)
  frame:SetFrameStrata("MEDIUM")
  frame:SetFrameLevel(Minimap:GetFrameLevel() + 8)

  local icon = frame:CreateTexture(nil, "BACKGROUND")
  icon:SetTexture(ICON)
  icon:SetSize(20, 20)
  icon:SetPoint("TOPLEFT", 6, -5)
  local border = frame:CreateTexture(nil, "OVERLAY")
  border:SetTexture(BORDER)
  border:SetSize(53, 53)
  border:SetPoint("TOPLEFT")
  frame:SetHighlightTexture(HIGHLIGHT)

  frame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  frame:SetScript("OnClick", function(_, mouseButton)
    click(mouseButton)
  end)
  frame:SetScript("OnEnter", showTooltip)
  frame:SetScript("OnLeave", hideTooltip)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function(self)
    hideTooltip()
    self:StartMoving()
  end)
  frame:SetScript("OnDragStop", onDragStop)
  place(frame)
  return frame
end

ns.MinimapAccess = {}

---Shows or hides the minimap button and saves the choice for the Character.
---The button is created the first time it is shown. The compartment
---entry is not affected.
---@param shown boolean
function ns.MinimapAccess.SetButtonShown(shown)
  prefs.minimapButton = shown
  if shown then
    button = button or create()
    button:Show()
  elseif button then
    button:Hide()
  end
end

---Gives both entry points the saved data and shows the button if the Character
---wants it. Call once, at login, after `Settings.Register` when `history` is
---given.
---@param history KnownFoesDB? Nil when the saved data is not understood; clicks and
---the tooltip then say so.
---@param charPrefs KnownFoesCharDB Changed in place by dragging and `SetButtonShown`.
function ns.MinimapAccess.Setup(history, charPrefs)
  db, prefs = history, charPrefs
  ns.MinimapAccess.SetButtonShown(prefs.minimapButton)
end

-- The three globals the client calls for the addon compartment entry, named in
-- the TOC (`AddonCompartmentFunc`, `...OnEnter`, `...OnLeave`).

---@param _ string Addon name.
---@param mouseButton string
function KnownFoes_OnAddonCompartmentClick(_, mouseButton)
  click(mouseButton)
end

---@param _ string Addon name.
---@param menuButton Frame The compartment menu's entry.
function KnownFoes_OnAddonCompartmentEnter(_, menuButton)
  showTooltip(menuButton)
end

function KnownFoes_OnAddonCompartmentLeave()
  hideTooltip()
end
