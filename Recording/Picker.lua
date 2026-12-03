-- Manual attribution picker. After a death with no identified killer, a
-- non-modal client window lists the Enemy Players seen in the last 60 s.
-- Clicking one records them as the killer; Dismiss, its close button and
-- Escape record nothing. Either way the window closes and is not offered again
-- for that death. Created on first use, with no events and no OnUpdate. Its
-- rows only report the click to the caller: they never target or act on a unit.

local addonName, ns = ...

---Set at creation: `Core.lua` resolves the strings after this file loads.
---@type KnownFoesStrings
local L

local WIDTH = 380
local ROW_HEIGHT = ns.UI.ROW_HEIGHT
local ICON_SIZE = 16
-- As many rows as the recent sightings hold.
local MAX_ROWS = 10
-- Top of the inset, below the title and a hint of up to three lines; the
-- footer under it; and the height of everything but the rows.
local INSET_TOP, FOOTER, CHROME_HEIGHT = 80, 26, 114

---@class KnownFoesPickerRow: Button
---@field Icon Texture
---@field Label FontString

---@class KnownFoesPicker: KnownFoesWindow
---@field Rows KnownFoesPickerRow[]

---@type KnownFoesPicker?
local picker
-- The list on screen and what to call with the pick. Replaced by each `Show`.
---@type KnownFoesSeenEnemy[]
local shown = {}
---@type fun(enemy: KnownFoesSeenEnemy)?
local onPick

---The row's tooltip: what a click does.
---@param row KnownFoesPickerRow
local function showRowTooltip(row)
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(L.PICKER_ROW_HINT, 1, 1, 1)
  GameTooltip:Show()
end

---@param parent KnownFoesPicker
---@param index integer
---@return KnownFoesPickerRow
local function createRow(parent, index)
  local row = CreateFrame("Button", nil, parent.Inset) --[[@as KnownFoesPickerRow]]
  row:SetHeight(ROW_HEIGHT)
  row:SetPoint("TOPLEFT", 4, -4 - (index - 1) * ROW_HEIGHT)
  row:SetPoint("RIGHT", -4, 0)
  ns.UI.AddRow(row, true)
  ns.UI.SetZebra(row, index)
  row.Icon = row:CreateTexture(nil, "ARTWORK")
  row.Icon:SetSize(ICON_SIZE, ICON_SIZE)
  row.Icon:SetPoint("LEFT", 8, 0)
  row.Label = ns.UI.AddText(row, "data")
  row.Label:SetPoint("LEFT", 30, 0)
  row.Label:SetPoint("RIGHT", -8, 0)
  row:SetScript("OnEnter", showRowTooltip)
  row:SetScript("OnClick", function()
    local enemy, callback = shown[index], onPick
    parent:Hide()
    if enemy and callback then
      callback(enemy)
    end
  end)
  return row
end

---@return KnownFoesPicker
local function create()
  L = ns.L
  -- Its close button and Escape do what Dismiss does: record nothing.
  local frame = ns.UI.AddWindow(addonName .. "Picker", L.PICKER_TITLE, false) --[[@as KnownFoesPicker]]
  frame:SetWidth(WIDTH)
  frame:ClearAllPoints()
  frame:SetPoint("CENTER", 0, -120)
  frame:SetFrameStrata("HIGH")
  frame:Hide()
  frame:SetScript("OnHide", function()
    shown, onPick = {}, nil
  end)

  local hint = ns.UI.AddText(frame, "dim")
  hint:SetPoint("TOPLEFT", 16, -32)
  hint:SetPoint("RIGHT", -16, 0)
  hint:SetWordWrap(true)
  hint:SetText(L.PICKER_HINT)
  frame.Inset:ClearAllPoints()
  frame.Inset:SetPoint("TOPLEFT", 4, -INSET_TOP)
  frame.Inset:SetPoint("BOTTOMRIGHT", -6, FOOTER)

  frame.Rows = {}
  for i = 1, MAX_ROWS do
    frame.Rows[i] = createRow(frame, i)
  end

  local dismiss = ns.UI.AddButton(frame, L.PICKER_DISMISS, 110, function()
    frame:Hide()
  end)
  dismiss:SetPoint("BOTTOMRIGHT", -6, 4)
  return frame
end

---@param row KnownFoesPickerRow
---@param enemy KnownFoesSeenEnemy
local function fill(row, enemy)
  local className = ns.UI.SetClass(row.Icon, enemy.class)
  local level = enemy.level and tostring(enemy.level) or L.UNKNOWN_LEVEL
  row.Label:SetText(L.PICKER_ROW:format(ns.Domain.KnownEnemies.FullName(enemy), className, level))
end

ns.Recording = ns.Recording or {}
ns.Recording.Picker = {}

---Offers `enemies` as the possible killer, replacing any list on screen.
---`pick` runs once, with the enemy clicked; it does not run on Dismiss.
---@param enemies KnownFoesSeenEnemy[] Most recently seen first; at most 10 are shown.
---@param pick fun(enemy: KnownFoesSeenEnemy)
function ns.Recording.Picker.Show(enemies, pick)
  picker = picker or create()
  picker:Hide()
  local count = math.min(#enemies, MAX_ROWS)
  for i, row in ipairs(picker.Rows) do
    if i <= count then
      fill(row, enemies[i])
    end
    row:SetShown(i <= count)
  end
  picker:SetHeight(CHROME_HEIGHT + count * ROW_HEIGHT)
  shown, onPick = enemies, pick
  picker:Show()
end
