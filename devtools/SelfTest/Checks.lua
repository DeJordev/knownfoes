-- Objective checks of what the copy shows. Each takes the frames to look at and
-- returns a result and, unless it passed, why. Only visible regions count, and
-- a check that could not look at something is skipped, never passed.

local _, host = ...

---@alias SelfTestResult "pass"|"fail"|"skipped"

-- Regions of one parent that must not share space. Textures and plain frames are
-- left out: backgrounds and containers overlap by design.
local CONTENT = { FontString = true, Button = true, CheckButton = true, EditBox = true }
-- Units two regions may share before they count as overlapping.
local TOLERANCE = 0.5

host.Checks = {}

---The visible children and regions of a frame.
---@param frame table
---@return table[]
local function parts(frame)
  local found = {}
  local lists = { frame.GetRegions and { frame:GetRegions() }, frame.GetChildren and { frame:GetChildren() } }
  for _, list in pairs(lists) do
    for _, part in ipairs(list) do
      if part:IsVisible() then
        found[#found + 1] = part
      end
    end
  end
  return found
end

---Calls `visit` on every visible root and everything visible inside it.
---@param roots table[]
---@param visit fun(region: table)
local function walk(roots, visit)
  local function descend(region)
    visit(region)
    for _, part in ipairs(parts(region)) do
      descend(part)
    end
  end
  for _, root in ipairs(roots) do
    if root:IsVisible() then
      descend(root)
    end
  end
end

---The non-empty texts on screen.
---@param roots table[]
---@return { region: table, text: string }[]
function host.Checks.Texts(roots)
  local texts = {}
  walk(roots, function(region)
    if region:GetObjectType() == "FontString" then
      local text = region:GetText()
      if text and text ~= "" then
        texts[#texts + 1] = { region = region, text = text }
      end
    end
  end)
  return texts
end

---@param problems string[]
---@return SelfTestResult
---@return string? detail
local function verdict(problems)
  if #problems == 0 then
    return "pass"
  end
  return "fail", table.concat(problems, "; ")
end

---No visible text is cut.
---@param roots table[]
---@return SelfTestResult
---@return string? detail
function host.Checks.Truncated(roots)
  local texts = host.Checks.Texts(roots)
  if #texts == 0 then
    return "skipped", "no text on screen"
  end
  local problems = {}
  for _, found in ipairs(texts) do
    if found.region:IsTruncated() then
      problems[#problems + 1] = ('cut: "%s"'):format(found.text)
    end
  end
  return verdict(problems)
end

---@param region table A text or a control.
---@return string name How to find it on screen.
local function describe(region)
  local kind = region:GetObjectType()
  if kind == "FontString" then
    return ('"%s"'):format(region:GetText())
  end
  local labels = {}
  for _, found in ipairs(host.Checks.Texts({ region })) do
    labels[#labels + 1] = found.text
  end
  return ('%s "%s"'):format(kind, table.concat(labels, " "))
end

---No two texts or controls of the same parent share space.
---@param roots table[]
---@return SelfTestResult
---@return string? detail
function host.Checks.Overlaps(roots)
  local problems, unplaced = {}, {}
  walk(roots, function(parent)
    local placed = {}
    for _, part in ipairs(parts(parent)) do
      local kind = part:GetObjectType()
      if CONTENT[kind] and not (kind == "FontString" and (part:GetText() or "") == "") then
        local left, bottom, width, height = part:GetRect()
        if not left then
          unplaced[#unplaced + 1] = describe(part)
        else
          local box = { part = part, left = left, bottom = bottom, right = left + width, top = bottom + height }
          for _, other in ipairs(placed) do
            local across = math.min(box.right, other.right) - math.max(box.left, other.left)
            local up = math.min(box.top, other.top) - math.max(box.bottom, other.bottom)
            if across > TOLERANCE and up > TOLERANCE then
              problems[#problems + 1] = ("%s and %s overlap"):format(describe(other.part), describe(part))
            end
          end
          placed[#placed + 1] = box
        end
      end
    end
  end)
  if #problems == 0 and #unplaced > 0 then
    return "skipped", "no geometry for " .. table.concat(unplaced, ", ")
  end
  return verdict(problems)
end

---A Lua pattern for the texts a locale string can produce.
---@param template string
---@return string
local function pattern(template)
  local body = template:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")
  body = body:gsub("%%d", "%%d+"):gsub("%%s", ".-")
  return body
end

---No text on screen is one of another locale's strings. A string both locales
---share, or one with no word of its own, such as a date format, tells nothing.
---Elapsed times appear inside other strings, so they are matched at the end of
---a text; every other string only as a whole text.
---@param roots table[]
---@param locales table<string, table<string, string>>
---@param locale string The locale the screen should be in.
---@return SelfTestResult
---@return string? detail
function host.Checks.WrongLocale(roots, locales, locale)
  local foreign = {}
  for other, strings in pairs(locales) do
    if other ~= locale then
      for key, template in pairs(strings) do
        if template ~= locales[locale][key] and template:gsub("%%%a", ""):find("%a%a") then
          local start = key:match("^AGO_") and "" or "^"
          foreign[#foreign + 1] = start .. pattern(template) .. "$"
        end
      end
    end
  end
  local texts = host.Checks.Texts(roots)
  if #texts == 0 then
    return "skipped", "no text on screen"
  end
  local problems = {}
  for _, found in ipairs(texts) do
    for _, wrong in ipairs(foreign) do
      if found.text:find(wrong) then
        problems[#problems + 1] = ('not %s: "%s"'):format(locale, found.text)
        break
      end
    end
  end
  return verdict(problems)
end

---Escape closes the window: the client hides the frames named in
---`UISpecialFrames`, and the name must lead to this frame. Escape itself is not
---pressed, so other windows stay open.
---@param frame table The window.
---@return SelfTestResult
---@return string? detail
function host.Checks.Escape(frame)
  local name = frame:GetName()
  if not name then
    return "fail", "the window has no name"
  end
  if _G[name] ~= frame then
    return "fail", name .. " names another frame"
  end
  for _, special in ipairs(UISpecialFrames) do
    if special == name then
      return "pass"
    end
  end
  return "fail", name .. " is not in UISpecialFrames"
end

---The first visible row that passes takes the mouse, shows a tooltip when the
---mouse enters it and hides it when the mouse leaves. The mouse is not moved:
---the row's own scripts run, so the client's mouse handling is checked only by
---`IsMouseEnabled`, without which the client never runs `OnEnter`.
---@param roots table[]
---@param isRow fun(region: table): boolean
---@return SelfTestResult
---@return string? detail
function host.Checks.Tooltip(roots, isRow)
  local row
  walk(roots, function(region)
    row = row or (isRow(region) and region or nil)
  end)
  if not row then
    return "skipped", "no row on screen"
  end
  if not row:IsMouseEnabled() then
    return "fail", "the row does not take the mouse"
  end
  row:GetScript("OnEnter")(row)
  local shown = GameTooltip:IsShown() and GameTooltip:GetOwner() == row
  row:GetScript("OnLeave")(row)
  if not shown then
    return "fail", "no tooltip on the row"
  end
  if GameTooltip:IsShown() then
    return "fail", "the tooltip stays after the mouse leaves"
  end
  return "pass"
end

---No atlas the copy asked for fell back.
---@param missing table<string, true> The copy's `ns.UI.MissingAtlases`.
---@return SelfTestResult
---@return string? detail
function host.Checks.Atlases(missing)
  local names = {}
  for atlas in pairs(missing) do
    names[#names + 1] = atlas
  end
  if #names == 0 then
    return "pass"
  end
  table.sort(names)
  return "fail", "missing: " .. table.concat(names, ", ")
end
