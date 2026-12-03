-- Namespace and lifecycle. Loaded last, after every other file in the TOC.
--
-- The addon keeps all of its state in the private namespace the client passes
-- to each file. The only globals it creates are its SavedVariables and addon
-- compartment functions (both named in the TOC), the slash command, and the
-- key binding's function and labels (`Bindings.xml`).

local addonName, ns = ...

---Strings for the client locale, with enUS for any key it lacks.
ns.L = ns.Locale.Resolve(ns.locales, ns.Platform.Locale())

---The account-wide history, or nil when the saved data is not understood. In
---that case nothing is recorded and the saved data is left as it is.
---@type KnownFoesDB?
local db

---The Character's preferences: saved ones, or defaults in memory only when the
---saved data is not understood.
---@type KnownFoesCharDB
local prefs

local function onSlashCommand(argument)
  ns.Commands.Run(db, argument)
end

---The key binding's action: the same as `/knownfoes` with no argument, so it
---follows the same rules, including none in combat.
function KnownFoes_ToggleHistory()
  ns.Commands.Run(db, "")
end

-- The names the client's Keybindings panel shows for `Bindings.xml`.
BINDING_HEADER_KNOWNFOES = ns.L.SETTINGS_TITLE
BINDING_NAME_KNOWNFOES_TOGGLE = ns.L.BINDING_TOGGLE

---Runs once, when the client has loaded this addon's files and SavedVariables.
local function onAddonLoaded()
  db = ns.Persistence.Store.Open(KnownFoesDB)
  if db then
    KnownFoesDB = db
  end
  local reason
  prefs, reason = ns.Persistence.Preferences.Open(KnownFoesCharDB)
  if not reason then
    KnownFoesCharDB = prefs
  end
  SLASH_KNOWNFOES1 = "/knownfoes"
  SlashCmdList.KNOWNFOES = onSlashCommand
end

---Runs once, when the player enters the world for the first time this session.
local function onPlayerLogin()
  if db then
    -- In memory only, so a reload or logout empties it.
    local sightings = ns.Domain.Sightings.New(issecretvalue)
    ns.Recording.Start(db, sightings)
    ns.Recognition.Toast.Setup(prefs)
    ns.Recognition.Start(db, sightings, prefs)
    ns.Recognition.Tooltip.Start(db, prefs)
    ns.Settings.Register(db, prefs)
  end
  ns.MinimapAccess.Setup(db, prefs)
end

---@type KnownFoesEventHandler
local function onEvent(event, loadedName)
  if event == "ADDON_LOADED" then
    if loadedName == addonName then
      ns.Platform.Off("ADDON_LOADED", onEvent)
      onAddonLoaded()
    end
  elseif event == "PLAYER_LOGIN" then
    ns.Platform.Off("PLAYER_LOGIN", onEvent)
    onPlayerLogin()
  end
end
ns.Platform.On("ADDON_LOADED", onEvent)
ns.Platform.On("PLAYER_LOGIN", onEvent)
