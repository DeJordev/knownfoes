-- Test support: the widgets of the simulated client. A widget keeps what the
-- addon sets on it (visibility, text, scripts, events, anchors and size) so a
-- scenario can look at it. Only the methods the addon calls exist: calling any
-- other fails, and is the cue to add it here. One table stands for every kind
-- of widget. Layout is not computed beyond anchors between centres, scripts of
-- children do not run when a parent is shown or hidden, and lists create a row
-- for every element instead of recycling visible ones.

---@class SimulatedWidget
---@field kind string Frame type, `"Texture"`, `"FontString"` or an animation type.
---@field parent SimulatedWidget?
---@field shown boolean
---@field enabled boolean
---@field text string
---@field checked boolean?
---@field width number
---@field height number
---@field points any[][] The arguments of each `SetPoint` call.
---@field scripts table<string, function>
---@field events table<string, true>
---@field mouseEnabled boolean Mouse scripts, `OnEnter` among them, run only while
---it holds. Buttons start with it on, other frames off.
---@field children SimulatedWidget[]
---@field [string] any

local widgets = {}

local Widget = {}
Widget.__index = Widget

-- Setters whose effect no scenario observes.
for _, name in ipairs({
  "ClearFocus",
  "RegisterForClicks",
  "RegisterForDrag",
  "SetAlpha",
  "SetAtlas",
  "SetAutoFocus",
  "SetBorderColor",
  "SetCenterColor",
  "SetClampedToScreen",
  "SetColorTexture",
  "SetFontObject",
  "SetFrameLevel",
  "SetFrameStrata",
  "SetHighlightTexture",
  "SetHitRectInsets",
  "SetJustifyH",
  "SetMovable",
  "SetTextInsets",
  "SetTexCoord",
  "SetTexture",
  "SetToplevel",
  "SetVertexColor",
  "SetWordWrap",
  -- A drag is simulated by whoever moves the widget's `center`.
  "StartMoving",
  "StopMovingOrSizing",
  -- Animation settings no spec reads.
  "SetFromAlpha",
  "SetToAlpha",
}) do
  Widget[name] = function() end
end

---@param kind string
---@param parent SimulatedWidget?
---@return SimulatedWidget
function widgets.new(kind, parent)
  local widget = setmetatable({
    kind = kind,
    parent = parent,
    shown = true,
    enabled = true,
    mouseEnabled = kind == "Button" or kind == "CheckButton",
    text = "",
    width = 0,
    height = 0,
    points = {},
    scripts = {},
    events = {},
    children = {},
  }, Widget) --[[@as SimulatedWidget]]
  if parent then
    parent.children[#parent.children + 1] = widget
  end
  return widget
end

---Tells whether the widget and all its parents are shown.
---@param widget SimulatedWidget
---@return boolean
function widgets.isVisible(widget)
  local current = widget ---@type SimulatedWidget?
  while current do
    if not current.shown then
      return false
    end
    current = current.parent
  end
  return true
end

---Runs the widget's script, if it has one, with the widget first.
---@param widget SimulatedWidget
---@param name string
function widgets.run(widget, name, ...)
  local script = widget.scripts[name]
  if script then
    script(widget, ...)
  end
end

function Widget:SetScript(name, handler)
  self.scripts[name] = handler
end

---Runs `handler` after the script already set, as the client does.
function Widget:HookScript(name, handler)
  local previous = self.scripts[name]
  self.scripts[name] = function(...)
    if previous then
      previous(...)
    end
    handler(...)
  end
end

function Widget:GetScript(name)
  return self.scripts[name]
end

---The global name given at creation.
function Widget:GetName()
  return self.name
end

---@param enabled boolean
function Widget:EnableMouse(enabled)
  self.mouseEnabled = enabled
end

function Widget:IsMouseEnabled()
  return self.mouseEnabled
end

function Widget:UnregisterAllEvents()
  self.events = {}
end

function Widget:RegisterEvent(event)
  self.events[event] = true
end

function Widget:UnregisterEvent(event)
  self.events[event] = nil
end

function Widget:SetShown(shown)
  shown = not not shown
  if shown ~= self.shown then
    self.shown = shown
    widgets.run(self, shown and "OnShow" or "OnHide")
  end
end

function Widget:Show()
  self:SetShown(true)
end

function Widget:Hide()
  self:SetShown(false)
end

function Widget:IsShown()
  return self.shown
end

function Widget:IsVisible()
  return widgets.isVisible(self)
end

-- What the client would measure. A spec sets `truncated`, `rect` and `scale`.

function Widget:IsTruncated()
  return self.truncated == true
end

function Widget:GetRect()
  if self.rect then
    return unpack(self.rect)
  end
end

function Widget:GetEffectiveScale()
  return self.scale or 1
end

function Widget:GetHeight()
  return self.height
end

function Widget:GetObjectType()
  return self.kind
end

-- Widgets that are not frames: the client lists them as regions.
local REGIONS = { Texture = true, FontString = true }

---@param widget SimulatedWidget
---@param wanted fun(child: SimulatedWidget): boolean
---@return SimulatedWidget ...
local function childrenWhere(widget, wanted)
  local found = {}
  for _, child in ipairs(widget.children) do
    if wanted(child) then
      found[#found + 1] = child
    end
  end
  return unpack(found)
end

function Widget:GetChildren()
  return childrenWhere(self, function(child)
    return not REGIONS[child.kind] and child.kind ~= "AnimationGroup"
  end)
end

function Widget:GetRegions()
  return childrenWhere(self, function(child)
    return REGIONS[child.kind] == true
  end)
end

function Widget:SetEnabled(enabled)
  enabled = not not enabled
  if enabled ~= self.enabled then
    self.enabled = enabled
    widgets.run(self, enabled and "OnEnable" or "OnDisable")
  end
end

---Records the colour, so a spec can read what the client would draw.
function Widget:SetTextColor(r, g, b)
  self.textColor = { r, g, b }
end

---Records the limit, so a spec can read what the client would enforce.
function Widget:SetMaxLetters(count)
  self.maxLetters = count
end

---A button's text goes to its font string; an edit box reports the change.
function Widget:SetText(text)
  self.text = text
  if self.fontString then
    self.fontString.text = text
  end
  if self.kind == "EditBox" then
    widgets.run(self, "OnTextChanged", false)
  end
end

function Widget:GetText()
  return self.text
end

function Widget:SetFontString(fontString)
  self.fontString = fontString
end

function Widget:GetFontString()
  return self.fontString
end

function Widget:GetStringWidth()
  return 7 * #self.text
end

function Widget:SetChecked(checked)
  self.checked = not not checked
end

function Widget:GetChecked()
  return self.checked
end

function Widget:SetCheckedTexture()
  self.checkedTexture = widgets.new("Texture", self)
end

function Widget:GetCheckedTexture()
  return self.checkedTexture
end

function Widget:SetSize(width, height)
  self.width, self.height = width, height
end

function Widget:SetWidth(width)
  self.width = width
end

function Widget:SetHeight(height)
  self.height = height
end

function Widget:GetWidth()
  return self.width
end

function Widget.GetFrameLevel()
  return 1
end

function Widget:SetPoint(...)
  self.points[#self.points + 1] = { ... }
end

---The first anchor, as set: after a drag the client leaves only one.
function Widget:GetPoint()
  return unpack(self.points[1] or {}, 1, 5)
end

function Widget:SetAllPoints()
  self.points = { { "ALL" } }
end

function Widget:ClearAllPoints()
  self.points, self.center = {}, nil
end

---Known only for a widget with a fixed `center`, or one anchored by its centre
---to the centre of such a widget.
---@return number x
---@return number y
function Widget:GetCenter()
  if self.center then
    return self.center[1], self.center[2]
  end
  local anchor = self.points[1] or {}
  local point, relative, relativePoint, x, y = anchor[1], anchor[2], anchor[3], anchor[4], anchor[5]
  assert(point == "CENTER" and relativePoint == "CENTER", "geometry not simulated for these anchors")
  local relativeX, relativeY = Widget.GetCenter(relative)
  return relativeX + x, relativeY + y
end

function Widget:CreateTexture()
  return widgets.new("Texture", self)
end

function Widget:CreateFontString()
  return widgets.new("FontString", self)
end

-- Animations. A group plays on the client's clock: `onPlay`, set by whoever
-- creates the group, schedules its end.

function Widget:CreateAnimationGroup()
  local group = widgets.new("AnimationGroup", self)
  group.onPlay, group.clock = self.onPlay, self.clock
  return group
end

function Widget:CreateAnimation(kind)
  local animation = widgets.new(kind, self)
  animation.order, animation.delay, animation.duration = 1, 0, 0
  return animation
end

function Widget:SetOffset(x, y)
  self.offsetX, self.offsetY = x, y
end

function Widget:GetOffset()
  return self.offsetX, self.offsetY
end

function Widget:GetOrder()
  return self.order
end

function Widget:GetDuration()
  return self.duration
end

function Widget:GetStartDelay()
  return self.delay
end

function Widget:GetAnimationGroups()
  return childrenWhere(self, function(child)
    return child.kind == "AnimationGroup"
  end)
end

function Widget:GetAnimations()
  return unpack(self.children)
end

---A group plays until its end; an animation, during its order's turn.
function Widget:IsPlaying()
  local group = self.kind == "AnimationGroup" and self or self.parent
  if not group.endsAt then
    return false
  end
  if group == self then
    return true
  end
  local elapsed = group.clock() - (group.endsAt - widgets.duration(group))
  local lengths = widgets.orderLengths(group)
  local start = 0
  for order, length in pairs(lengths) do
    if order < self.order then
      start = start + length
    end
  end
  return elapsed >= start and elapsed < start + lengths[self.order]
end

---A click, as code calling the button's own method.
function Widget:Click(button)
  if self.enabled then
    widgets.run(self, "OnClick", button or "LeftButton")
  end
end

function Widget:SetOrder(order)
  self.order = order
end

function Widget:SetDuration(duration)
  self.duration = duration
end

function Widget:SetStartDelay(delay)
  self.delay = delay
end

---@param group SimulatedWidget
---@return table<integer, number> lengths Seconds of each order: its longest animation.
function widgets.orderLengths(group)
  local lengths = {}
  for _, animation in ipairs(group.children) do
    lengths[animation.order] = math.max(lengths[animation.order] or 0, animation.delay + animation.duration)
  end
  return lengths
end

---Seconds an animation group takes: its orders one after another.
---@param group SimulatedWidget
---@return number
function widgets.duration(group)
  local total = 0
  for _, seconds in pairs(widgets.orderLengths(group)) do
    total = total + seconds
  end
  return total
end

function Widget:Play()
  self.onPlay(self)
end

function Widget:Stop()
  self.endsAt = nil
end

-- Scrolling lists.

---@param provider any[]
function Widget:SetDataProvider(provider)
  self.rows = self.rows or {}
  for i = 1, math.max(#provider, #self.rows) do
    local data = provider[i]
    if data ~= nil then
      self.rows[i] = self.rows[i] or widgets.new(self.view.elementType, self)
      self.rows[i]:Show()
      self.view.initializer(self.rows[i], data)
    else
      self.rows[i]:Hide()
    end
  end
end

return widgets
