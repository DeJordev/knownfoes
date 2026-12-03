-- Controls shared by the views, built from the client's templates, and text
-- shared by several of them. Views use these and create no textures of their
-- own. Non-secure frames only.

local _, ns = ...

local Ago = ns.Domain.Recognition.Ago
local AddText, SafeSetAtlas = ns.UI.AddText, ns.UI.SafeSetAtlas

---@type table<KnownFoesAgoUnit, string>
local AGO_KEYS = { now = "AGO_NOW", minutes = "AGO_MINUTES", hours = "AGO_HOURS", days = "AGO_DAYS" }

local BUTTON_HEIGHT = 22
-- The addon's icon, shown as the history window's portrait.
local ICON = "Interface\\Icons\\INV_Misc_Spyglass_03"
-- The faint fill of every other list row.
local ZEBRA_ALPHA = 0.03
-- Label colour of a button that destroys data.
local DANGER = { 1, 0.35, 0.3 }
-- Gold, for a sort arrow drawn without its atlas.
local GOLD = { 1, 0.82, 0 }

---The localised time elapsed, in its largest whole unit, such as `"5 min ago"`.
---@param seconds number
---@return string
function ns.UI.AgoText(seconds)
  local unit, amount = Ago(seconds)
  return ns.L[AGO_KEYS[unit]]:format(amount)
end

---A `ButtonFrameTemplate` frame with its fields.
---@class KnownFoesWindow: Frame
---@field Inset Frame The sunken panel that holds the window's list.
---@field SetTitle fun(self: KnownFoesWindow, title: string)
---@field SetPortraitToAsset fun(self: KnownFoesWindow, asset: string)

---A client window with a title, a close button, an inset and a footer. It is
---named so that Escape closes it.
---@param name string Its global name, unique to the addon.
---@param title string
---@param portrait boolean Shows the addon's icon in the corner.
---@return KnownFoesWindow
function ns.UI.AddWindow(name, title, portrait)
  local frame = CreateFrame("Frame", name, UIParent, "ButtonFrameTemplate") --[[@as KnownFoesWindow]]
  frame:SetPoint("CENTER")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(true)
  frame:SetTitle(title)
  if portrait then
    frame:SetPortraitToAsset(ICON)
  else
    ButtonFrameTemplate_HidePortrait(frame)
  end
  local listed = false
  for _, special in ipairs(UISpecialFrames) do
    listed = listed or special == name
  end
  if not listed then
    table.insert(UISpecialFrames, name)
  end
  return frame
end

---A sunken panel, for a list outside a window. The caller places it.
---@param parent Frame
---@return Frame
function ns.UI.AddInset(parent)
  return CreateFrame("Frame", nil, parent, "InsetFrameTemplate") --[[@as Frame]]
end

---A page heading: a large title, a dim note under it and a divider. The caller
---places the title; the rest follows it.
---@param parent Frame
---@param title string
---@param note string
---@return FontString title
---@return Texture divider Its bottom is the heading's.
function ns.UI.AddSectionHeader(parent, title, note)
  local heading = AddText(parent, "huge")
  heading:SetText(title)
  local noteText = AddText(parent, "dim")
  noteText:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -6)
  noteText:SetPoint("RIGHT", parent, "RIGHT", -16, 0)
  noteText:SetWordWrap(true)
  noteText:SetText(note)
  local divider = parent:CreateTexture(nil, "ARTWORK")
  divider:SetHeight(1)
  divider:SetPoint("TOPLEFT", noteText, "BOTTOMLEFT", 0, -10)
  divider:SetPoint("RIGHT", parent, "RIGHT", -16, 0)
  SafeSetAtlas(divider, "Options_HorizontalDivider")
  return heading, divider
end

---A client button, 22 units high.
---@param parent Frame
---@param text string
---@param width number
---@param onClick fun()?
---@param kind "danger"? `"danger"` labels a destructive action in red.
---@return Button
function ns.UI.AddButton(parent, text, width, onClick, kind)
  local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate") --[[@as Button]]
  button:SetSize(width, BUTTON_HEIGHT)
  button:SetText(text)
  button:SetScript("OnClick", onClick)
  if kind == "danger" then
    button:GetFontString():SetTextColor(unpack(DANGER))
  end
  return button
end

---A column header that sorts a list. The active one is disabled and shows an
---arrow, or a gold underline if the client lacks the arrow.
---@param parent Frame
---@param text string
---@param width number
---@param justify "LEFT"|"RIGHT"
---@param onClick fun()
---@return Button
function ns.UI.AddSortButton(parent, text, width, justify, onClick)
  local button = CreateFrame("Button", nil, parent) --[[@as Button]]
  button:SetSize(width, BUTTON_HEIGHT)
  local label = AddText(button, "head", justify)
  label:SetAllPoints()
  button:SetFontString(label)
  button:SetText(text)
  local arrow = button:CreateTexture(nil, "ARTWORK")
  arrow:SetSize(10, 8)
  local gap = label:GetStringWidth() + 4
  if justify == "RIGHT" then
    arrow:SetPoint("RIGHT", -gap, 0)
  else
    arrow:SetPoint("LEFT", gap, 0)
  end
  SafeSetAtlas(arrow, "auctionhouse-ui-sortarrow", function(texture)
    texture:ClearAllPoints()
    texture:SetPoint("BOTTOMLEFT")
    texture:SetPoint("BOTTOMRIGHT")
    texture:SetHeight(2)
    texture:SetColorTexture(unpack(GOLD))
  end)
  arrow:Hide()
  button:SetScript("OnEnable", function()
    arrow:Hide()
  end)
  button:SetScript("OnDisable", function()
    arrow:Show()
  end)
  button:SetScript("OnClick", onClick)
  return button
end

---A static column header, above `list`.
---@param parent Frame
---@param list Frame
---@param x number Left edge, from the list's.
---@param width number
---@param text string
---@param justify "LEFT"|"RIGHT"?
---@return FontString
function ns.UI.AddHeader(parent, list, x, width, text, justify)
  local header = AddText(parent, "head", justify)
  header:SetPoint("BOTTOMLEFT", list, "TOPLEFT", x, 6)
  header:SetWidth(width)
  header:SetText(text)
  return header
end

---A client check box with its label to the right; both can be clicked.
---@param parent Frame
---@param y number Offset of its top edge from the parent's.
---@param text string
---@param onClick fun(checked: boolean)
---@return fun(checked: boolean) setChecked Shows a state without running `onClick`.
function ns.UI.AddCheckbox(parent, y, text, onClick)
  local box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  box = box --[[@as CheckButton|{ Text: FontString? }]]
  box:SetPoint("TOPLEFT", 12, y)
  local label = box.Text
  if not label then
    label = AddText(box, "name")
    label:SetPoint("LEFT", box, "RIGHT", 4, 0)
  end
  label:SetText(text)
  -- The label takes clicks too.
  box:SetHitRectInsets(0, -(4 + label:GetStringWidth()), 0, 0)
  box:SetScript("OnClick", function(self)
    onClick(self:GetChecked())
  end)
  return function(checked)
    box:SetChecked(checked)
  end
end

---A client search field with its placeholder and the button that clears it.
---Escape and Enter give the keyboard back to the game.
---@param parent Frame
---@param width number
---@param onChange fun() Runs after each change of the text.
---@return EditBox
function ns.UI.AddSearchBox(parent, width, onChange)
  local box = CreateFrame("EditBox", nil, parent, "SearchBoxTemplate") --[[@as EditBox|{ Instructions: FontString }]]
  box:SetSize(width, 20)
  box:SetAutoFocus(false)
  box.Instructions:SetText(ns.L.SEARCH)
  box:HookScript("OnTextChanged", function()
    onChange()
  end)
  return box
end

---Hides the client's tooltip. Each row with a tooltip sets this on leave.
local function hideTooltip()
  GameTooltip:Hide()
end

---A row made by `AddRow`.
---@class KnownFoesRow: Frame
---@field Zebra Texture

---Gives a row the list look: the zebra fill and, when it can be clicked, a
---highlight under the mouse. The tooltip, if any, goes when the mouse leaves.
---@param row KnownFoesRow A plain row, given its fields here.
---@param clickable boolean
function ns.UI.AddRow(row, clickable)
  local zebra = row:CreateTexture(nil, "BACKGROUND")
  zebra:SetAllPoints()
  zebra:SetColorTexture(1, 1, 1, ZEBRA_ALPHA)
  row.Zebra = zebra
  if clickable then
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    SafeSetAtlas(highlight, "Options_List_Hover", function(texture)
      SafeSetAtlas(texture, "PetList-ButtonHighlight", function()
        texture:Show()
        texture:SetColorTexture(1, 1, 1, 0.08)
      end)
    end)
  end
  row:SetScript("OnLeave", hideTooltip)
end

---Fills every other row, counting from 1.
---@param row KnownFoesRow
---@param index integer
function ns.UI.SetZebra(row, index)
  row.Zebra:SetShown(index % 2 == 0)
end

---A `WowScrollBoxList` frame. Its mixin method is not in the annotations.
---@class KnownFoesScrollBox: Frame
---@field SetDataProvider fun(self: KnownFoesScrollBox, provider: table)

---A virtualised list of 24 unit rows with a scroll bar on its right, each row
---made by `AddRow` once. The caller anchors the list; the scroll bar follows
---it. Show items with `SetItems`.
---@param parent Frame
---@param initializer fun(row: Frame, item: any) Called for each row shown; rows are reused.
---@param elementType "Frame"|"Button" A Button row lights up under the mouse.
---@return KnownFoesScrollBox list
function ns.UI.AddList(parent, initializer, elementType)
  local list = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
  local scrollBar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
  scrollBar:SetPoint("TOPLEFT", list, "TOPRIGHT", 6, 0)
  scrollBar:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 6, 0)
  local view = CreateScrollBoxListLinearView()
  view:SetElementExtent(ns.UI.ROW_HEIGHT)
  view:SetElementInitializer(elementType, function(row, data)
    if not row.Zebra then
      ns.UI.AddRow(row, elementType == "Button")
    end
    ns.UI.SetZebra(row, data.index)
    initializer(row, data.item)
  end)
  ScrollUtil.InitScrollBoxListWithScrollBar(list, scrollBar, view)
  return list --[[@as KnownFoesScrollBox]]
end

---Shows `items` in a list made by `AddList`, in order.
---@param list KnownFoesScrollBox
---@param items any[]
function ns.UI.SetItems(list, items)
  local data = {}
  for i, item in ipairs(items) do
    data[i] = { index = i, item = item }
  end
  list:SetDataProvider(CreateDataProvider(data))
end
