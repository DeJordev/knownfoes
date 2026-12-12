-- Test support: a simulated client that runs the whole addon, with no game.
--
-- `start` loads the TOC's files in order into a private environment, restores
-- the SavedVariables and fires the login events. A scenario then plays the game
-- (`see`, `die`, `advance`, `reload`...) and looks at the stored data and the
-- visible text. The environment holds a fake for each client global the addon
-- may use and the standard Lua the client offers; reading anything else fails.
-- Time is the client's own clock, in UTC, and moves only through `advance`.
--
-- The fakes say how the addon expects the client to behave. They prove nothing
-- about how the real client does.

-- `require`, `io`, `os`, `loadfile` and `setfenv` are standard Lua 5.1 but
-- absent from or restricted in the client, so the WoW annotations lack some.
---@diagnostic disable-next-line: undefined-global
local manifest = require("scripts.manifest")
---@diagnostic disable-next-line: undefined-global
local support = require("spec.support.addon")
---@diagnostic disable-next-line: undefined-global
local widgets = require("spec.support.widgets")
---@diagnostic disable-next-line: undefined-global
local io, os, loadfile = io, os, loadfile

local TOC = "KnownFoes_Forever.toc"

-- The `SOUNDKIT` entries the addon lists, with invented IDs.
local SOUND_KITS =
  { RAID_WARNING = 8959, READY_CHECK = 8960, UI_RAID_BOSS_WHISPER_WARNING = 37576, ALARM_CLOCK_WARNING_3 = 12867 }
local ADDON = "KnownFoes"
-- 2027-01-15 08:00 UTC.
local START_TIME = 1800000000
-- Combat log flags seen for a hostile player and a hostile NPC.
local PLAYER_FLAGS, NPC_FLAGS = 0x548, 0xA48

local STANDARD = {
  "assert",
  "error",
  "getmetatable",
  "ipairs",
  "math",
  "next",
  "pairs",
  "pcall",
  "rawequal",
  "rawget",
  "rawset",
  "select",
  "setmetatable",
  "string",
  "table",
  "tonumber",
  "tostring",
  "type",
  "unpack",
  "xpcall",
}

local CLASS_NAMES = {
  enUS = { MAGE = "Mage", ROGUE = "Rogue", WARRIOR = "Warrior" },
  esES = { MAGE = "Mago", ROGUE = "Pícaro", WARRIOR = "Guerrero" },
}
local CLASS_COLORS = {
  MAGE = { r = 0.25, g = 0.78, b = 0.92 },
  ROGUE = { r = 1, g = 0.96, b = 0.41 },
  WARRIOR = { r = 0.78, g = 0.61, b = 0.43 },
}

---A unit the client can show. Absent fields are what the client does not give.
---@class SimulatedUnit
---@field guid string
---@field name string
---@field surname string?
---@field class string? Class file token.
---@field race string? Race file token.
---@field level integer
---@field isPlayer boolean
---@field isEnemy boolean Hostile to the Character.

---@class SimulatedClientOptions
---@field locale string? Defaults to `"enUS"`.
---@field missingAtlases string[]? Atlases and NineSlice layouts the client lacks.

---@class SimulatedClient
---@field locale string
---@field now number The client's clock, seconds since the epoch.
---@field printed string[] Chat messages the addon printed, over every session.
---@field tooltip SimulatedWidget
---@field toc string The TOC file's text.
---@field bindingsXml string? The text of `Bindings.xml`, which the client loads without a TOC entry.
---@field accountNames string[] SavedVariables of the account.
---@field characterNames string[] SavedVariables of each Character.
---@field inCombat boolean
---@field inInstance boolean
---@field zone string Where the Character is; the next death is recorded there.
---@field subzone string
---@field soundsPlayed integer[] Sound kit IDs passed to `PlaySound`, in order.
---@field sounds table<string, integer> The sound kit IDs of the client's `SOUNDKIT` entries the addon lists.
---@field unitTooltipCalls function[] Callbacks added to unit tooltips this session.
---@field flashes integer Times `FlashClientIcon` was called, over every session.
---@field recap table[]? The newest death recap's events.
---@field character SimulatedUnit The logged in Character.
---@field env table The globals of the current session.
---@field namespace table The addon's private namespace in the current session.
---@field frames SimulatedWidget[]
---@field playing SimulatedWidget[]
---@field units table<string, SimulatedUnit>
---@field missingAtlases table<string, true>
---@field secrets table<string, true>
---@field disk { account: table<string, any>, characters: table<string, table<string, any>> }
local Client = {}
Client.__index = Client

local simulator = {}

local created = 0

---@param defaults table
---@param fields table?
---@return SimulatedUnit
local function unit(defaults, fields)
  created = created + 1
  defaults.guid = ("Player-1-%08X"):format(created)
  for key, value in pairs(fields or {}) do
    defaults[key] = value
  end
  return defaults
end

---A hostile player with a new identifier.
---@param fields table? Replaces any default.
---@return SimulatedUnit
function simulator.enemy(fields)
  return unit({
    name = "Grimtusk",
    surname = "Bloodaxe",
    class = "MAGE",
    race = "Orc",
    level = 20,
    isPlayer = true,
    isEnemy = true,
  }, fields)
end

---A Character of the account, with a new identifier.
---@param fields table? Replaces any default.
---@return SimulatedUnit
function simulator.character(fields)
  return unit({
    name = "Aldara",
    surname = "Vale",
    class = "WARRIOR",
    race = "Human",
    level = 20,
    isPlayer = true,
    isEnemy = false,
  }, fields)
end

---Seconds since the epoch of a UTC calendar time.
---@param t { year: integer, month: integer, day: integer, hour: integer?, min: integer?, sec: integer? }
---@return integer
local function utcEpoch(t)
  local year = t.month <= 2 and t.year - 1 or t.year
  local era = math.floor(year / 400)
  local yearOfEra = year - era * 400
  local dayOfYear = math.floor((153 * ((t.month + 9) % 12) + 2) / 5) + t.day - 1
  local dayOfEra = yearOfEra * 365 + math.floor(yearOfEra / 4) - math.floor(yearOfEra / 100) + dayOfYear
  local days = era * 146097 + dayOfEra - 719468
  return days * 86400 + (t.hour or 12) * 3600 + (t.min or 0) * 60 + (t.sec or 0)
end

---The fake client globals. Each reads the client's state when called.
---@param client SimulatedClient
---@return table<string, any>
local function fakes(client)
  local function lookup(token)
    if token == "player" then
      return client.character
    end
    return client.units[token]
  end
  ---A fake that reads one fact of a unit, or `none` when there is no unit.
  local function unitRead(read, none)
    return function(token)
      local found = lookup(token)
      if found then
        return read(found)
      end
      return none
    end
  end

  local function newFrame(kind, parent)
    local frame = widgets.new(kind, parent)
    frame.clock = function()
      return client.now
    end
    frame.onPlay = function(group)
      group.endsAt = client.now + widgets.duration(group)
      client.playing[#client.playing + 1] = group
    end
    client.frames[#client.frames + 1] = frame
    return frame
  end

  local minimap = widgets.new("Minimap")
  minimap:SetSize(140, 140)
  minimap.center = { 0, 0 }
  local tooltip = widgets.new("GameTooltip")
  tooltip.shown, tooltip.lines = false, {}
  function tooltip:SetOwner(owner)
    self.owner, self.lines = owner, {}
  end
  function tooltip:GetOwner()
    return self.owner
  end
  function tooltip:SetText(text)
    self.lines = { text }
  end
  function tooltip:AddLine(text)
    self.lines[#self.lines + 1] = text
  end
  client.tooltip = tooltip

  local categories = {}

  ---@param frame SimulatedWidget
  ---@return SimulatedWidget fontString
  local function text(frame)
    return widgets.new("FontString", frame)
  end

  -- What each client template the addon uses adds to a new frame. Templates
  -- with nothing here only draw.
  local templates = {
    ButtonFrameTemplate = function(frame)
      frame.Inset = newFrame("Frame", frame)
      frame.TitleText = text(frame)
      frame.CloseButton = newFrame("Button", frame)
      frame.CloseButton.isCloseButton = true
      frame.CloseButton:SetScript("OnClick", function()
        frame:Hide()
      end)
      function frame:SetTitle(title)
        self.TitleText.text = title
      end
      function frame:SetPortraitToAsset(asset)
        self.portrait = asset
      end
    end,
    InputBoxTemplate = function() end,
    InsetFrameTemplate = function() end,
    MinimalScrollBar = function() end,
    NineSlicePanelTemplate = function(frame)
      -- The client's template fills its parent.
      frame:SetAllPoints()
    end,
    SearchBoxTemplate = function(box)
      box.Instructions = text(box)
      box.clearButton = newFrame("Button", box)
      box.clearButton:Hide()
      box.clearButton:SetScript("OnClick", function()
        box:SetText("")
      end)
      box:SetScript("OnTextChanged", function(self)
        local empty = self.text == ""
        self.Instructions:SetShown(empty)
        self.clearButton:SetShown(not empty)
      end)
    end,
    UICheckButtonTemplate = function(box)
      box:SetSize(32, 32)
      box.Text = text(box)
    end,
    UIPanelButtonTemplate = function(button)
      button:SetFontString(text(button))
    end,
    WowScrollBoxList = function() end,
  }

  local globals
  globals = {
    ButtonFrameTemplate_HidePortrait = function(frame)
      frame.portrait = nil
    end,
    C_Texture = {
      ---Every atlas exists unless the scenario lists it as missing.
      GetAtlasInfo = function(atlas)
        if client.missingAtlases and client.missingAtlases[atlas] then
          return nil
        end
        return { width = 16, height = 16 }
      end,
    },
    CreateDataProvider = function(list)
      return list
    end,
    CreateFrame = function(kind, name, parent, template)
      assert(template == nil or templates[template], "no fake for frame template " .. tostring(template))
      local frame = newFrame(kind, parent)
      if template then
        templates[template](frame)
      end
      if name then
        frame.name, globals[name] = name, frame
      end
      return frame
    end,
    CreateScrollBoxListLinearView = function()
      return {
        SetElementExtent = function() end,
        SetElementInitializer = function(self, elementType, initializer)
          self.elementType, self.initializer = elementType, initializer
        end,
      }
    end,
    C_DeathRecap = {
      GetRecapLink = function()
        if client.recap then
          return "|Hdeath:1|h[Death Recap]|h"
        end
        return nil
      end,
      GetRecapEvents = function()
        return client.recap
      end,
    },
    GameTooltip = tooltip,
    GetLocale = function()
      return client.locale
    end,
    GetRealZoneText = function()
      return client.zone
    end,
    GetSubZoneText = function()
      return client.subzone
    end,
    InCombatLockdown = function()
      return client.inCombat
    end,
    IsInInstance = function()
      if client.inInstance then
        return true, "party"
      end
      return false, "none"
    end,
    LOCALIZED_CLASS_NAMES_MALE = CLASS_NAMES[client.locale] or CLASS_NAMES.enUS,
    Minimap = minimap,
    NineSliceUtil = {
      ---Fails on a layout the scenario lists as missing, as the client's
      ---does on a name it does not know.
      ApplyLayoutByName = function(frame, layout)
        assert(not client.missingAtlases[layout], "unknown NineSlice layout " .. layout)
        frame.layout = layout
      end,
    },
    PlaySound = function(soundKitID)
      client.soundsPlayed[#client.soundsPlayed + 1] = soundKitID
    end,
    RAID_CLASS_COLORS = CLASS_COLORS,
    SOUNDKIT = {
      RAID_WARNING = SOUND_KITS.RAID_WARNING,
      READY_CHECK = SOUND_KITS.READY_CHECK,
      UI_RAID_BOSS_WHISPER_WARNING = SOUND_KITS.UI_RAID_BOSS_WHISPER_WARNING,
      ALARM_CLOCK_WARNING_3 = SOUND_KITS.ALARM_CLOCK_WARNING_3,
    },
    Enum = { TooltipDataType = { Unit = 2 } },
    TooltipDataProcessor = {
      AddTooltipPostCall = function(dataType, callback)
        assert(dataType == 2, "only unit tooltips are simulated")
        client.unitTooltipCalls[#client.unitTooltipCalls + 1] = callback
      end,
    },
    FlashClientIcon = function()
      client.flashes = client.flashes + 1
    end,
    ScrollUtil = {
      InitScrollBoxListWithScrollBar = function(list, _, view)
        list.view = view
      end,
    },
    Settings = {
      RegisterCanvasLayoutCategory = function(panel)
        -- The client shows a category's panel only while it is open.
        panel.shown = false
        local id = #categories + 1
        categories[id] = panel
        return {
          GetID = function()
            return id
          end,
        }
      end,
      RegisterAddOnCategory = function() end,
      OpenToCategory = function(id)
        categories[id]:Show()
      end,
    },
    SlashCmdList = {},
    TOOLTIP_DEFAULT_BACKGROUND_COLOR = {
      GetRGB = function()
        return 0.09, 0.09, 0.09
      end,
    },
    UIParent = widgets.new("Frame"),
    UISpecialFrames = {},
    UnitClass = unitRead(function(found)
      local names = CLASS_NAMES[client.locale] or CLASS_NAMES.enUS
      return names[found.class], found.class
    end),
    UnitGUID = unitRead(function(found)
      return found.guid
    end),
    UnitIsEnemy = function(_, token)
      local found = lookup(token)
      return found ~= nil and found.isEnemy
    end,
    UnitIsPlayer = unitRead(function(found)
      return found.isPlayer
    end, false),
    UnitLevel = unitRead(function(found)
      return found.level
    end, 0),
    UnitName = unitRead(function(found)
      return found.name, found.surname
    end),
    UnitRace = unitRead(function(found)
      return found.race, found.race
    end),
    date = function(format, at)
      return os.date("!" .. format, math.floor(at or client.now))
    end,
    issecretvalue = support.isSecret,
    print = function(message)
      client.printed[#client.printed + 1] = message
    end,
    time = function(calendar)
      if calendar then
        return utcEpoch(calendar)
      end
      return math.floor(client.now)
    end,
  }
  return globals
end

---Makes `read` return a secret for each value while `name` is marked secret.
---@param client SimulatedClient
---@param name string
---@param read function
---@return function
local function secretable(client, name, read)
  return function(...)
    local function conceal(...)
      if not client.secrets[name] then
        return ...
      end
      local values = {}
      local count = math.max(select("#", ...), 1)
      for i = 1, count do
        values[i] = support.SECRET
      end
      return unpack(values, 1, count)
    end
    return conceal(read(...))
  end
end

-- Reads of client state, which a scenario can make secret.
local READS = {
  "C_DeathRecap.GetRecapEvents",
  "C_DeathRecap.GetRecapLink",
  "GetLocale",
  "GetRealZoneText",
  "GetSubZoneText",
  "InCombatLockdown",
  "IsInInstance",
  "UnitClass",
  "UnitGUID",
  "UnitIsEnemy",
  "UnitIsPlayer",
  "UnitLevel",
  "UnitName",
  "UnitRace",
  "time",
}

---@param env table
---@param name string `"Read"` or `"Namespace.Read"`.
---@return table owner
---@return string key
local function locate(env, name)
  local namespace, key = name:match("^([%w_]+)%.([%w_]+)$")
  if namespace then
    return env[namespace], key
  end
  return env, name
end

---The names of the SavedVariables the TOC declares under a metadata key.
---@param toc string
---@param key string
---@return string[]
local function savedVariables(toc, key)
  local names = {}
  for name in (toc:match("\n## " .. key .. ":([^\r\n]*)") or ""):gmatch("[%w_]+") do
    names[#names + 1] = name
  end
  return names
end

---@param path string
---@return string
local function readFile(path)
  local file = assert(io.open(path))
  local text = file:read("*a")
  file:close()
  return text
end

---A copy of a value as the client would write and read it back.
---@param value any
---@param name string The SavedVariable, for the error.
---@return any
local function saved(value, name)
  local kind = type(value)
  if support.isSecret(value) or kind == "function" or kind == "userdata" or kind == "thread" then
    error(("SavedVariables cannot hold %s: %s"):format(name, tostring(value)), 0)
  end
  if kind ~= "table" then
    return value
  end
  local copy = {}
  for key, nested in pairs(value) do
    copy[saved(key, name)] = saved(nested, name)
  end
  return copy
end

---Reads a global as the addon would, SavedVariables included.
---@param name string
---@return any
function Client:global(name)
  return self.env[name]
end

---Fires a client event to every frame registered for it.
---@param event string
function Client:fire(event, ...)
  local targets = {}
  for _, frame in ipairs(self.frames) do
    if frame.events[event] then
      targets[#targets + 1] = frame
    end
  end
  for _, frame in ipairs(targets) do
    if frame.events[event] then
      widgets.run(frame, "OnEvent", event, ...)
    end
  end
end

---The globals of a new session: a fake for each client global the addon may use
---and the standard Lua the client offers. Whatever the previous session created
---is gone. Reading any other global fails, except the ones named.
---@param mayBeAbsent string[] Globals that may read as nil, such as SavedVariables.
---@return table env
function Client:environment(mayBeAbsent)
  self.frames, self.playing, self.units, self.recap = {}, {}, {}, nil
  self.unitTooltipCalls = {}

  local env = fakes(self)
  for _, name in ipairs(READS) do
    local owner, key = locate(env, name)
    owner[key] = secretable(self, name, owner[key])
  end
  for _, name in ipairs(STANDARD) do
    env[name] = _G[name]
  end
  env._G = env

  local absent = {}
  for _, name in ipairs(mayBeAbsent) do
    absent[name] = true
  end
  setmetatable(env, {
    __index = function(_, name)
      if not absent[name] then
        error("no fake for client global " .. tostring(name), 0)
      end
    end,
  })
  return env
end

---Starts a session: loads the addon, restores the SavedVariables and logs in.
function Client:boot()
  local toc = readFile(TOC)
  local account = savedVariables(toc, "SavedVariables")
  local perCharacter = savedVariables(toc, "SavedVariablesPerCharacter")
  -- A SavedVariable that was never written reads as nil; any other missing
  -- global is a client API with no fake.
  local mayBeAbsent = {}
  for _, names in ipairs({ account, perCharacter }) do
    for _, name in ipairs(names) do
      mayBeAbsent[#mayBeAbsent + 1] = name
    end
  end
  local env = self:environment(mayBeAbsent)
  self.env, self.toc, self.accountNames, self.characterNames = env, toc, account, perCharacter

  local namespace = {}
  self.namespace = namespace
  -- The client reads this file as XML; only its `Binding` bodies matter here.
  self.bindingsXml = readFile("Bindings.xml")
  for _, path in ipairs(manifest.Files(toc)) do
    local chunk = assert(loadfile(path))
    setfenv(chunk, env)
    chunk(ADDON, namespace)
  end

  local mine = self.disk.characters[self.character.guid] or {}
  for _, name in ipairs(account) do
    env[name] = saved(self.disk.account[name], name)
  end
  for _, name in ipairs(perCharacter) do
    env[name] = saved(mine[name], name)
  end
  self:fire("ADDON_LOADED", ADDON)
  self:fire("PLAYER_LOGIN")
  self:fire("PLAYER_ENTERING_WORLD")
end

---A client with no saved data, out of combat in the open world, with nothing
---loaded yet. For a spec that loads other files than the addon's.
---@param options SimulatedClientOptions?
---@return SimulatedClient
function simulator.new(options)
  options = options or {}
  local missing = {}
  for _, atlas in ipairs(options.missingAtlases or {}) do
    missing[atlas] = true
  end
  return setmetatable({
    locale = options.locale or "enUS",
    missingAtlases = missing,
    now = START_TIME,
    printed = {},
    character = simulator.character(),
    secrets = {},
    inCombat = false,
    inInstance = false,
    zone = "Ashenvale",
    subzone = "Splintertree Post",
    soundsPlayed = {},
    sounds = SOUND_KITS,
    flashes = 0,
    unitTooltipCalls = {},
    disk = { account = {}, characters = {} },
  }, Client) --[[@as SimulatedClient]]
end

---Starts a client with no saved data and logs in with the addon loaded.
---@param options SimulatedClientOptions?
---@return SimulatedClient
function simulator.start(options)
  local client = simulator.new(options)
  client:boot()
  return client
end

---The names of the client globals the simulator fakes.
---@return table<string, true>
function simulator.fakedGlobals()
  local names = {}
  local globals = fakes({} --[[@as any]])
  for name in pairs(globals) do
    names[name] = true
  end
  return names
end

---Logs out and in again, as the same Character or another one of the account.
---SavedVariables are written and read back; everything in memory is lost.
---@param character SimulatedUnit? Defaults to the current one.
function Client:relog(character)
  local mine = {}
  for _, name in ipairs(self.accountNames) do
    self.disk.account[name] = saved(self.env[name], name)
  end
  for _, name in ipairs(self.characterNames) do
    mine[name] = saved(self.env[name], name)
  end
  self.disk.characters[self.character.guid] = mine
  if character then
    self.character, self.inCombat, self.inInstance = character, false, false
  end
  self:boot()
end

---`/reload`: a new session for the same Character, where it was.
function Client:reload()
  self:relog()
end

---Moves the clock forward and finishes the animations that end meanwhile.
---@param seconds number
function Client:advance(seconds)
  self.now = self.now + seconds
  local playing = self.playing
  self.playing = {}
  for _, group in ipairs(playing) do
    if group.endsAt and group.endsAt <= self.now then
      group.endsAt = nil
      widgets.run(group, "OnFinished")
    elseif group.endsAt then
      self.playing[#self.playing + 1] = group
    end
  end
end

---Makes a unit visible: as a nameplate, the target or under the mouse.
---@param who SimulatedUnit
---@param token "nameplate1"|"target"|"mouseover"|string? Defaults to `"nameplate1"`.
function Client:see(who, token)
  token = token or "nameplate1"
  self.units[token] = who
  if token == "target" then
    self:fire("PLAYER_TARGET_CHANGED")
  elseif token == "mouseover" then
    self:fire("UPDATE_MOUSEOVER_UNIT")
  else
    self:fire("NAME_PLATE_UNIT_ADDED", token)
  end
end

---Kills the Character. With `recap`, the death recap names that unit as the
---source of the killing blow; without it there is no recap.
---@param options { recap: SimulatedUnit? }?
function Client:die(options)
  local killer = options and options.recap
  self.recap = nil
  if killer then
    local name = killer.surname and (killer.name .. " " .. killer.surname) or killer.name
    self.recap = {
      {
        sourceGUID = killer.guid,
        sourceName = name,
        sourceFlags = killer.isPlayer and PLAYER_FLAGS or NPC_FLAGS,
        destGUID = self.character.guid,
        timestamp = self.now,
      },
    }
  end
  self:fire("PLAYER_DEAD")
end

---Reports a killing blow on `victim` (`PARTY_KILL`), landed by the Character
---unless `by` names someone else. `secret` makes both identifiers secret.
---@param victim SimulatedUnit
---@param options { by: SimulatedUnit?, secret: boolean? }?
function Client:kill(victim, options)
  options = options or {}
  ---@type any, any
  local attacker, target = (options.by or self.character).guid, victim.guid
  if options.secret then
    attacker, target = support.SECRET, support.SECRET
  end
  self:fire("PARTY_KILL", attacker, target)
end

---Moves the Character: the next deaths are recorded in this zone.
---@param zone string
---@param subzone string?
function Client:travel(zone, subzone)
  self.zone, self.subzone = zone, subzone or ""
end

function Client:enterCombat()
  self:fire("PLAYER_REGEN_DISABLED")
  self.inCombat = true
end

function Client:leaveCombat()
  self.inCombat = false
  self:fire("PLAYER_REGEN_ENABLED")
end

---Passes a loading screen into an instance.
function Client:enterInstance()
  self.inInstance = true
  self:fire("PLAYER_ENTERING_WORLD")
end

---Passes a loading screen back to the open world.
function Client:leaveInstance()
  self.inInstance = false
  self:fire("PLAYER_ENTERING_WORLD")
end

---Makes a client read return secret values from now on.
---@param name string Such as `"UnitGUID"` or `"C_DeathRecap.GetRecapEvents"`.
function Client:makeSecret(name)
  for _, read in ipairs(READS) do
    if read == name then
      self.secrets[name] = true
      return
    end
  end
  error("no fake for client read " .. name, 0)
end

---Undoes `makeSecret`.
---@param name string
function Client:reveal(name)
  self.secrets[name] = nil
end

---Types a slash command, such as `"/knownfoes"`; anything after the first space
---is passed to the command.
---@param line string
function Client:slash(line)
  local command, message = line:match("^(%S+)%s*(.*)$")
  for key, handler in pairs(self.env.SlashCmdList) do
    if rawget(self.env, "SLASH_" .. key .. "1") == command then
      handler(message)
      return
    end
  end
  error("unknown slash command " .. command, 0)
end

---Presses the key bound to a `Bindings.xml` binding: runs its body in the
---addon's environment, as the client does.
---@param name string The binding's name, such as `"KNOWNFOES_TOGGLE"`.
function Client:pressBinding(name)
  local xml = assert(self.bindingsXml, "no Bindings.xml in the addon folder")
  local body = assert(xml:match('<Binding[^>]-name="' .. name .. '"[^>]*>(.-)</Binding>'), "no binding " .. name)
  local chunk = assert(loadstring(body))
  setfenv(chunk, self.env)
  chunk()
end

---@param metadata string A TOC metadata key naming an addon compartment function.
---@return function
function Client:compartment(metadata)
  local name = assert(self.toc:match("\n## " .. metadata .. ": ([%w_]+)"), "not in the TOC: " .. metadata)
  return self.env[name]
end

---@return SimulatedWidget button The addon's button on the minimap.
function Client:minimapButton()
  return assert(self.env.Minimap.children[1], "no minimap button")
end

---Drags the minimap button and drops it with its centre at an offset from the
---minimap's.
---@param x number Offset to the right.
---@param y number Offset upwards.
function Client:dragMinimapButton(x, y)
  local button = self:minimapButton()
  widgets.run(button, "OnDragStart", "LeftButton")
  local centerX, centerY = self.env.Minimap:GetCenter()
  button.center = { centerX + x, centerY + y }
  widgets.run(button, "OnDragStop")
end

---@return number x Offset of the minimap button's centre from the minimap's.
---@return number y
function Client:minimapButtonCenter()
  local x, y = self:minimapButton():GetCenter()
  local centerX, centerY = self.env.Minimap:GetCenter()
  return x - centerX, y - centerY
end

---@return boolean
function Client:minimapButtonShown()
  local button = self.env.Minimap.children[1]
  return button ~= nil and widgets.isVisible(button)
end

---Clicks the addon's button on the minimap.
---@param mouseButton "LeftButton"|"RightButton"
function Client:clickMinimapButton(mouseButton)
  assert(self:minimapButtonShown(), "the minimap button is hidden")
  widgets.run(self:minimapButton(), "OnClick", mouseButton)
end

function Client:hoverMinimapButton()
  assert(self:minimapButtonShown(), "the minimap button is hidden")
  widgets.run(self:minimapButton(), "OnEnter")
end

function Client:leaveMinimapButton()
  widgets.run(self:minimapButton(), "OnLeave")
end

---@return SimulatedWidget frame The Recognition Alert, or its preview, on screen.
function Client:alert()
  local L = self.namespace.L
  local found = self:findVisible(function(widget)
    return widget.kind == "FontString" and (widget.text == L.ALERT_TITLE or widget.text == L.ALERT_TITLE_NEMESIS)
  end)
  return assert(found[1], "no alert on screen").parent
end

---@return integer count Sounds played since the client started.
function Client:soundCount()
  return #self.soundsPlayed
end

---Drags the alert's preview and drops it anchored at an offset from the
---screen's top left corner, as the client re-anchors a dragged frame.
---@param x number Offset to the right.
---@param y number Offset upwards.
function Client:dragAlert(x, y)
  local alert = self:alert()
  widgets.run(alert, "OnDragStart", "LeftButton")
  alert.points = { { "TOPLEFT", self.env.UIParent, "TOPLEFT", x, y } }
  widgets.run(alert, "OnDragStop")
end

---@return { [1]: string, [2]: number, [3]: number } position The anchor point and offsets of
---the alert on screen.
function Client:alertPosition()
  local point, _, _, x, y = self:alert():GetPoint()
  return { point, x, y }
end

---Clicks the addon's entry in the addon compartment.
---@param mouseButton "LeftButton"|"RightButton"
function Client:clickCompartment(mouseButton)
  self:compartment("AddonCompartmentFunc")(ADDON, mouseButton)
end

function Client:hoverCompartment()
  self:compartment("AddonCompartmentFuncOnEnter")(ADDON, widgets.new("Button"))
end

function Client:leaveCompartment()
  self:compartment("AddonCompartmentFuncOnLeave")(ADDON, widgets.new("Button"))
end

---@param test fun(widget: SimulatedWidget): boolean
---@return SimulatedWidget[] found Every visible widget that passes, in no particular order.
function Client:findVisible(test)
  local found, seen = {}, {}
  local function visit(widget)
    if not seen[widget] and widget.shown then
      seen[widget] = true
      if widgets.isVisible(widget) and test(widget) then
        found[#found + 1] = widget
      end
      for _, child in ipairs(widget.children) do
        visit(child)
      end
    end
  end
  for _, frame in ipairs(self.frames) do
    visit(frame)
  end
  return found
end

---The texts of the one visible list, top row first, each row's in the order
---the addon created them. Empty texts are left out.
---@return string[][]
function Client:rows()
  local lists = self:findVisible(function(widget)
    return widget.rows ~= nil
  end)
  assert(#lists == 1, "expected one visible list, found " .. #lists)
  local rows = {}
  for _, row in ipairs(lists[1].rows) do
    if row.shown then
      local texts = {}
      local function collect(widget)
        if widget.shown then
          if widget.kind == "FontString" and widget.text ~= "" then
            texts[#texts + 1] = widget.text
          end
          for _, child in ipairs(widget.children) do
            collect(child)
          end
        end
      end
      collect(row)
      rows[#rows + 1] = texts
    end
  end
  return rows
end

---@return string[] texts Every non-empty text on screen, tooltip included, in no particular order.
function Client:visibleTexts()
  local texts = {}
  for _, widget in
    ipairs(self:findVisible(function(found)
      return found.kind == "FontString" and found.text ~= ""
    end))
  do
    texts[#texts + 1] = widget.text
  end
  if self.tooltip.shown then
    for _, line in ipairs(self.tooltip.lines) do
      texts[#texts + 1] = line
    end
  end
  return texts
end

---@return table<string, table<string, string>> locales The addon's string tables by locale.
function Client:strings()
  return self.namespace.locales
end

---@return SimulatedWidget box The one visible edit box.
function Client:searchBox()
  local boxes = self:findVisible(function(widget)
    return widget.kind == "EditBox"
  end)
  assert(#boxes == 1, "expected one visible search field, found " .. #boxes)
  return boxes[1]
end

---@return SimulatedWidget box The one visible edit box of the history detail.
function Client:noteBox()
  return self:searchBox()
end

---Types `text` in the note box of the history detail, as the user would.
---@param text string
function Client:writeNote(text)
  local box = self:noteBox()
  box:SetText(text)
  widgets.run(box, "OnTextChanged", true)
end

---@return table<string, string>? notes The notes in the account's saved history.
function Client:savedNotes()
  local db = self.env.KnownFoesDB
  return db and db.notes
end

---Types `text` in the visible search field, replacing what it holds.
---@param text string
function Client:search(text)
  self:searchBox():SetText(text)
end

---Clicks the button inside the search field that empties it.
function Client:clearSearch()
  for _, child in ipairs(self:searchBox().children) do
    if child.kind == "Button" and widgets.isVisible(child) then
      widgets.run(child, "OnClick", "LeftButton")
      return
    end
  end
  error("no visible button to clear the search", 0)
end

---Tells whether the user can read `text`, whole or as part of a longer one, in
---a visible widget or the tooltip.
---@param text string
---@return boolean
function Client:shows(text)
  if self.tooltip.shown then
    for _, line in ipairs(self.tooltip.lines) do
      if line:find(text, 1, true) then
        return true
      end
    end
  end
  return #self:findVisible(function(widget)
    return widget.kind == "FontString" and widget.text:find(text, 1, true) ~= nil
  end) > 0
end

---Presses Escape: the client hides each shown frame named in `UISpecialFrames`.
function Client:escape()
  for _, name in ipairs(self.env.UISpecialFrames) do
    local frame = rawget(self.env, name)
    if frame and frame:IsShown() then
      frame:Hide()
    end
  end
end

---Clicks the close button in the corner of the one visible window.
function Client:closeWindow()
  local buttons = self:findVisible(function(widget)
    return widget.isCloseButton == true
  end)
  assert(#buttons == 1, "expected one visible close button, found " .. #buttons)
  buttons[1]:Click()
end

---@param text string
---@return SimulatedWidget fontString The one visible text that contains `text`, or else the one that is `text`.
function Client:text(text)
  local found = self:findVisible(function(widget)
    return widget.kind == "FontString" and widget.text:find(text, 1, true) ~= nil
  end)
  if #found > 1 then
    local exact = {}
    for _, widget in ipairs(found) do
      if widget.text == text then
        exact[#exact + 1] = widget
      end
    end
    found = exact
  end
  assert(#found == 1, ('expected one visible text "%s", found %d'):format(text, #found))
  return found[1]
end

---Moves the mouse over the widget that shows `text` and has a tooltip.
---@param text string
function Client:hover(text)
  local widget = self:text(text) ---@type SimulatedWidget?
  while widget and not widget.scripts.OnEnter do
    widget = widget.parent
  end
  assert(widget, "nothing to hover with " .. text)
  -- The client sends OnEnter only to a frame that takes the mouse.
  assert(widget.mouseEnabled, "the mouse does not reach the widget with " .. text)
  widgets.run(widget, "OnEnter")
end

---Builds the tooltip of a unit, as the client does when the mouse rests on it,
---and runs the addon's callbacks on it. The client has sized the tooltip before
---the callbacks run, so a line added there counts only once `Show` sizes it again.
---@param who SimulatedUnit? Nil for a tooltip that carries no unit.
---@param options { secret: boolean? }? `secret` hides the unit's identifier.
---@return string[] lines What the addon added to the tooltip and sized to fit.
function Client:hoverUnit(who, options)
  local lines, added = {}, {}
  local tooltip = {
    AddLine = function(_, text)
      added[#added + 1] = text
    end,
    Show = function()
      for _, text in ipairs(added) do
        lines[#lines + 1] = text
      end
      added = {}
    end,
  }
  ---@type any
  local guid = who and who.guid
  if options and options.secret then
    guid = support.SECRET
  end
  for _, callback in ipairs(self.unitTooltipCalls) do
    callback(tooltip, who and { guid = guid } or {})
  end
  return lines
end

---@return string[] lines The tooltip's lines, or none while it is hidden.
function Client:tooltipLines()
  return self.tooltip.shown and self.tooltip.lines or {}
end

---Makes the client report the visible text containing `text` as cut, as it
---would when the text is wider than its cell.
---@param text string
function Client:cut(text)
  self:text(text).truncated = true
end

---Clicks the one visible, enabled button labelled with `text`: by a text
---inside it or, for a check box, by the label anchored to it.
---@param text string
function Client:click(text)
  local labels = self:findVisible(function(widget)
    return widget.kind == "FontString" and widget.text:find(text, 1, true) ~= nil
  end)
  local buttons, seen = {}, {}
  for _, label in ipairs(labels) do
    local anchor = label.points[1] and label.points[1][2]
    local button = label.parent
    if type(anchor) == "table" and anchor.kind == "CheckButton" then
      button = anchor
    end
    while button and not button.scripts.OnClick do
      button = button.parent
    end
    if button and button.enabled and not seen[button] then
      seen[button] = true
      buttons[#buttons + 1] = button
    end
  end
  if #buttons ~= 1 then
    error(('expected one visible button "%s", found %d'):format(text, #buttons), 0)
  end
  local button = buttons[1]
  if button.kind == "CheckButton" then
    button.checked = not button.checked
  end
  widgets.run(button, "OnClick", "LeftButton")
end

---The account's stored Encounters, oldest first.
---@return KnownFoesEncounter[]
function Client:encounters()
  local db = self.env.KnownFoesDB
  return db and db.encounters or {}
end

return simulator
