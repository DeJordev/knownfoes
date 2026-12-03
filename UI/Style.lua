-- The addon's look, shared by the history window, the Recognition Alert, the
-- picker and the Settings category: the client's own frame templates, atlases
-- and font objects, so every surface reads as a native window. The addon ships
-- no media, and the only colour fill it paints is the faint zebra on list rows.
-- Frames made here are non-secure and register no events.

local _, ns = ...

ns.UI = ns.UI or {}

---Height of a list row.
ns.UI.ROW_HEIGHT = 24

---The kinds of text, each a client font object that brings its own colour.
---@alias KnownFoesTextStyle "huge"|"large"|"name"|"section"|"head"|"data"|"dim"

---@type table<KnownFoesTextStyle, string>
local FONTS = {
  huge = "GameFontHighlightHuge",
  large = "GameFontHighlightLarge",
  name = "GameFontHighlight",
  section = "GameFontNormal",
  head = "GameFontNormalSmall",
  data = "GameFontHighlightSmall",
  dim = "GameFontDisableSmall",
}

-- Client file ID of the question mark icon, shown for an unknown class, and the
-- part of an icon kept once its border is trimmed.
local UNKNOWN_CLASS_ICON = 134400
local ICON_TRIM = { 0.08, 0.92, 0.08, 0.92 }
-- Grey, for the name of an Enemy Player whose class is unknown.
local UNKNOWN_CLASS_COLOR = { r = 0.62, g = 0.62, b = 0.62 }

-- Level gap colours, fixed: the client's difficulty colour functions are not
-- verified in Forever. Bands follow the usual con colours, by the enemy's level
-- minus the Character's.
local GAP_NEUTRAL = { 1, 1, 1 }
local GAP_BANDS = {
  { from = 5, color = { 1, 0.1, 0.1 } }, -- red
  { from = 3, color = { 1, 0.5, 0.25 } }, -- orange
  { from = -2, color = { 1, 0.82, 0 } }, -- yellow
  { from = -4, color = { 0.25, 0.75, 0.25 } }, -- green
  { from = -math.huge, color = { 0.62, 0.62, 0.62 } }, -- grey
}

---Atlases and NineSlice layouts asked for that this client lacks. The
---self-test fails any of them.
---@type table<string, true>
ns.UI.MissingAtlases = {}

---Sets `atlas` on the texture if the client has it. Otherwise `fallback` runs,
---for a texture that does a job, such as a highlight; with no fallback the
---texture is decorative and is hidden.
---@param texture Texture
---@param atlas string
---@param fallback fun(texture: Texture)?
---@return boolean found
function ns.UI.SafeSetAtlas(texture, atlas, fallback)
  if C_Texture.GetAtlasInfo(atlas) then
    texture:SetAtlas(atlas)
    return true
  end
  ns.UI.MissingAtlases[atlas] = true
  if fallback then
    fallback(texture)
  else
    texture:Hide()
  end
  return false
end

---A single line of text, cut with an ellipsis when it does not fit its width.
---The caller places and sizes it, and may turn word wrap on.
---@param parent Frame
---@param style KnownFoesTextStyle
---@param justify "LEFT"|"RIGHT"?
---@return FontString
function ns.UI.AddText(parent, style, justify)
  local text = parent:CreateFontString(nil, "ARTWORK", FONTS[style])
  text:SetJustifyH(justify or "LEFT")
  text:SetWordWrap(false)
  return text
end

---The client's colour for the class, or grey when the class is unknown.
---@param class string? Class file token, such as `"MAGE"`.
---@return number r
---@return number g
---@return number b
function ns.UI.ClassColor(class)
  local color = class and RAID_CLASS_COLORS[class] or UNKNOWN_CLASS_COLOR
  return color.r, color.g, color.b
end

---The colour of a level gap: red to grey from much higher to much lower than
---the Character, white when the gap is unknown. The signed number is always
---shown with it, so colour is never the only cue.
---@param gap integer? Enemy level minus the Character's; nil when unknown.
---@return number r
---@return number g
---@return number b
function ns.UI.GapColor(gap)
  if gap then
    for _, band in ipairs(GAP_BANDS) do
      if gap >= band.from then
        return unpack(band.color)
      end
    end
  end
  return unpack(GAP_NEUTRAL)
end

---Shows the class icon, trimmed of its border, or a question mark when the
---class is unknown, and returns the localised class name to show with it, so a
---class is never told by colour or icon alone.
---@param icon Texture
---@param class string? Class file token.
---@return string className
function ns.UI.SetClass(icon, class)
  local function questionMark(texture)
    texture:Show()
    texture:SetTexture(UNKNOWN_CLASS_ICON)
    texture:SetTexCoord(unpack(ICON_TRIM))
  end
  if not class then
    questionMark(icon)
    return ns.L.UNKNOWN_CLASS
  end
  icon:Show()
  ns.UI.SafeSetAtlas(icon, "classicon-" .. class:lower(), questionMark)
  return LOCALIZED_CLASS_NAMES_MALE[class] or class
end
