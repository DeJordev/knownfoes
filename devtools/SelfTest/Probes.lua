-- Declarative checks of client APIs, sound kits, templates and atlases that
-- Known Foes depends on. Runs once per `/kfselftest` and on demand via
-- `/kfselftest probe`. Ordinary addon reads only: no unit calls, no protected
-- calls, no timers, no saved-data writes of its own.

local _, host = ...

---@class SelfTestProbeResult
---@field name string
---@field result SelfTestResult
---@field detail string?

-- Dotted global paths that must exist in the client.
local GLOBALS = {
  "C_AddOnProfiler.IsEnabled",
  "C_DeathRecap.GetRecapEvents",
  "C_Texture.GetAtlasInfo",
  "Enum.TooltipDataType.Unit",
  "FlashClientIcon",
  "NineSliceUtil.ApplyLayoutByName",
  "PlaySound",
  "Settings.OpenToCategory",
  "Settings.RegisterCanvasLayoutCategory",
  "TooltipDataProcessor.AddTooltipPostCall",
  "issecretvalue",
}

-- `SOUNDKIT` entries the addon can play (Preferences.SOUNDS).
local SOUNDKITS = {
  "RAID_WARNING",
  "READY_CHECK",
  "UI_RAID_BOSS_WHISPER_WARNING",
  "ALARM_CLOCK_WARNING_3",
}

-- Frame templates the views instantiate.
local TEMPLATES = {
  { "Frame", "ButtonFrameTemplate" },
  { "Frame", "InsetFrameTemplate" },
  { "EditBox", "SearchBoxTemplate" },
  { "Button", "UIPanelButtonTemplate" },
  { "CheckButton", "UICheckButtonTemplate" },
  { "EditBox", "InputBoxTemplate" },
  { "Frame", "NineSlicePanelTemplate" },
}

-- Required atlases queried via `C_Texture.GetAtlasInfo`.
local ATLASES = {
  "Options_HorizontalDivider",
  "auctionhouse-ui-sortarrow",
  "Options_List_Hover",
}

host.Probes = {}

---@param path string Dotted global name, e.g. `"Settings.OpenToCategory"`.
---@return any
local function lookup(path)
  local current = _G
  for part in path:gmatch("[^.]+") do
    if type(current) ~= "table" then
      return nil
    end
    current = rawget(current, part)
  end
  return current
end

---@param name string
---@param missing string[]
---@return SelfTestProbeResult
local function outcome(name, missing)
  if #missing == 0 then
    return { name = name, result = "pass" }
  end
  return { name = name, result = "fail", detail = "missing: " .. table.concat(missing, ", ") }
end

---@return SelfTestProbeResult
local function checkGlobals()
  local missing = {}
  for _, path in ipairs(GLOBALS) do
    if lookup(path) == nil then
      missing[#missing + 1] = path
    end
  end
  return outcome("capabilities: globals", missing)
end

---@return SelfTestProbeResult
local function checkSoundKits()
  local missing = {}
  for _, key in ipairs(SOUNDKITS) do
    if type(SOUNDKIT) ~= "table" or type(SOUNDKIT[key]) ~= "number" then
      missing[#missing + 1] = key
    end
  end
  return outcome("capabilities: soundkits", missing)
end

---@type Frame?
local scratchParent

---@return SelfTestProbeResult
local function checkTemplates()
  if not scratchParent then
    scratchParent = CreateFrame("Frame") --[[@as Frame]]
    scratchParent:Hide()
  end
  local missing = {}
  for _, entry in ipairs(TEMPLATES) do
    local ok, frame = pcall(CreateFrame, entry[1], nil, scratchParent, entry[2])
    if not ok then
      missing[#missing + 1] = entry[2]
    elseif frame and frame.Hide then
      frame:Hide()
    end
  end
  return outcome("capabilities: templates", missing)
end

---@return SelfTestProbeResult
local function checkAtlases()
  local missing = {}
  local getInfo = type(C_Texture) == "table" and C_Texture.GetAtlasInfo or nil
  for _, atlas in ipairs(ATLASES) do
    if not getInfo or getInfo(atlas) == nil then
      missing[#missing + 1] = atlas
    end
  end
  return outcome("capabilities: atlases", missing)
end

---Runs every capability probe and returns one result per category.
---@return SelfTestProbeResult[]
function host.Probes.Run()
  return {
    checkGlobals(),
    checkSoundKits(),
    checkTemplates(),
    checkAtlases(),
  }
end
