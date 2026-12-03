-- The WoW client embeds Lua 5.1. WoW API globals are added here as the addon
-- starts using them.
std = "lua51"
max_line_length = 120
exclude_files = { ".tools/" }

-- Client API globals the addon uses.
read_globals = {
  "ButtonFrameTemplate_HidePortrait",
  "C_Texture",
  "CreateDataProvider",
  "CreateFrame",
  "CreateScrollBoxListLinearView",
  "date",
  "FlashClientIcon",
  "GameTooltip",
  "LOCALIZED_CLASS_NAMES_MALE",
  "Minimap",
  "NineSliceUtil",
  "PlaySound",
  "RAID_CLASS_COLORS",
  "ScrollUtil",
  "Settings",
  "SOUNDKIT",
  "TOOLTIP_DEFAULT_BACKGROUND_COLOR",
  "UIParent",
  "issecretvalue",
  SlashCmdList = { other_fields = true, read_only = false },
  -- Escape hides the frames named here.
  UISpecialFrames = { other_fields = true, read_only = false },
}

-- The globals the addon writes: its SavedVariables, the slash command and the
-- addon compartment functions the TOC names, and the key binding's function and labels.
globals = {
  "KnownFoesDB",
  "KnownFoesCharDB",
  "BINDING_HEADER_KNOWNFOES",
  "BINDING_NAME_KNOWNFOES_TOGGLE",
  "KnownFoes_ToggleHistory",
  "SLASH_KNOWNFOES1",
  "KnownFoes_OnAddonCompartmentClick",
  "KnownFoes_OnAddonCompartmentEnter",
  "KnownFoes_OnAddonCompartmentLeave",
}

-- Reads of client state. Only `Platform/` may use them, so a scripted platform
-- can stand in for the client.
files["Platform/"].read_globals = {
  "C_DeathRecap",
  "Enum",
  "GetLocale",
  "GetRealZoneText",
  "GetSubZoneText",
  "InCombatLockdown",
  "IsInInstance",
  "time",
  "TooltipDataProcessor",
  "UnitClass",
  "UnitGUID",
  "UnitIsEnemy",
  "UnitIsPlayer",
  "UnitLevel",
  "UnitName",
  "UnitRace",
}

files["spec/"] = { std = "+busted" }

-- The self-test addon is a development tool, never packaged. Its harness asks
-- the real client these questions.
files["devtools/"] = {
  read_globals = {
    "C_AddOnProfiler",
    "C_AddOns",
    "C_CVar",
    "C_Timer",
    "debugprofilestop",
    "Enum",
    "GetAddOnMemoryUsage",
    "GetBuildInfo",
    "geterrorhandler",
    "GetLocale",
    "GetPhysicalScreenSize",
    "GetTime",
    "HideUIPanel",
    "hooksecurefunc",
    "InCombatLockdown",
    "IsInInstance",
    "Screenshot",
    "seterrorhandler",
    "SettingsPanel",
    "time",
    "UpdateAddOnMemoryUsage",
  },
  globals = { "KnownFoesSelfTestDB", "SLASH_KNOWNFOESSELFTEST1" },
}

-- Translated strings stay on one line each, however long.
files["Locales/"] = { max_line_length = false }
