-- The seam to the client: every read of client state and every client event the
-- addon reacts to goes through here, so a scripted platform can replace this
-- file. Thin by design: no rules, only calls into the client, whose behaviour is
-- checked in game rather than by tests. Values are copied as the client returns
-- them, secret or not; the domain layer checks them. Widgets and their scripts
-- stay with the views.

local _, ns = ...

local IdFromLink = ns.Domain.Recap.IdFromLink

ns.Platform = {}

---Called with the event's name, then the arguments the client sends with it.
---@alias KnownFoesEventHandler fun(event: FrameEvent,...: any)

-- One frame for each handler, kept for reuse: the client cannot destroy frames.
---@type table<KnownFoesEventHandler, Frame>
local listeners = {}

---Calls `handler` each time the client fires `event`, until `Platform.Off`.
---Subscribing again changes nothing. A handler may subscribe to several events;
---handlers are told apart by identity, so pass the same function to both calls,
---and do not create a new one for each subscription.
---@param event FrameEvent
---@param handler KnownFoesEventHandler
function ns.Platform.On(event, handler)
  local frame = listeners[handler]
  if not frame then
    frame = CreateFrame("Frame") --[[@as Frame]]
    frame:SetScript("OnEvent", function(_, ...)
      handler(...)
    end)
    listeners[handler] = frame
  end
  frame:RegisterEvent(event)
end

---Stops calling `handler` for `event`; its other events are kept. Does nothing
---if it is not subscribed. Safe to call from inside the handler.
---@param event FrameEvent
---@param handler KnownFoesEventHandler
function ns.Platform.Off(event, handler)
  local frame = listeners[handler]
  if frame then
    frame:UnregisterEvent(event)
  end
end

---The client's locale, e.g. `"esES"`.
---@return string
function ns.Platform.Locale()
  return GetLocale()
end

---Seconds since the epoch.
---@return integer
function ns.Platform.Now()
  return time()
end

---Tells whether the client is in combat lockdown.
---@return boolean
function ns.Platform.InCombat()
  return InCombatLockdown()
end

---Epoch seconds at which the current day began on the user's clock.
---@return integer
function ns.Platform.TodayStart()
  local today = date("*t") --[[@as osdate]]
  return time({ year = today.year, month = today.month, day = today.day, hour = 0, min = 0, sec = 0 })
end

---Tells whether the Character is in the open world, outside any instance.
---A secret answer counts as not open world, so nothing is recorded.
---@return boolean
function ns.Platform.IsOpenWorld()
  local inInstance = IsInInstance()
  if issecretvalue(inInstance) then
    return false
  end
  return not inInstance
end

---Copies the fields Recording uses from the newest death recap, newest event
---first, as the client returns them.
---@return KnownFoesRecapEvent[]
local function readRecapEvents()
  local id = IdFromLink(C_DeathRecap.GetRecapLink(), issecretvalue)
  local events = id and C_DeathRecap.GetRecapEvents(id)
  local copies = {}
  if issecretvalue(events) or type(events) ~= "table" then
    return copies
  end
  -- The annotations leave `DeathRecapEventInfo` empty; these fields were seen
  -- in game for player and NPC sources.
  local list = events --[[@as KnownFoesRecapEvent[] ]]
  for i, event in ipairs(list) do
    copies[i] = {
      sourceGUID = event.sourceGUID,
      sourceName = event.sourceName,
      sourceFlags = event.sourceFlags,
      destGUID = event.destGUID,
      timestamp = event.timestamp,
    }
  end
  return copies
end

---Reads what the domain layer needs to build an Encounter for the Character's
---death. Call it at `PLAYER_DEAD`.
---@return KnownFoesDeath
function ns.Platform.ReadDeath()
  local name, surname = UnitName("player")
  return {
    playerGUID = UnitGUID("player"),
    zone = GetRealZoneText(),
    subzone = GetSubZoneText(),
    character = { name = name, surname = surname, level = UnitLevel("player") },
    events = readRecapEvents(),
  }
end

---Reads the Character's side of a killing blow: identifier, place and the
---Character. Call it at `PARTY_KILL`, whose arguments name who struck and who died.
---@return { playerGUID: string, zone: string, subzone: string, character: KnownFoesCharacter }
function ns.Platform.ReadKill()
  local name, surname = UnitName("player")
  return {
    playerGUID = UnitGUID("player"),
    zone = GetRealZoneText(),
    subzone = GetSubZoneText(),
    character = { name = name, surname = surname, level = UnitLevel("player") },
  }
end

---Reads what Recognition and the recent sightings need about a unit:
---identifier, whether it is a player hostile to the Character, name and
---surname (Forever has no realms: `UnitName`'s second value is the surname),
---class and race tokens, and level. Call it in the event that made the unit
---visible.
---@param unit UnitToken `"target"`, `"mouseover"` or a nameplate unit.
---@return KnownFoesSighting
function ns.Platform.ReadSighting(unit)
  local name, surname = UnitName(unit)
  local _, class = UnitClass(unit)
  local _, race = UnitRace(unit)
  return {
    id = UnitGUID(unit),
    isPlayer = UnitIsPlayer(unit),
    isEnemy = UnitIsEnemy("player", unit),
    name = name,
    surname = surname,
    class = class,
    race = race,
    level = UnitLevel(unit),
  }
end

---Calls `handler` each time the client builds a unit's tooltip, with the
---tooltip and the unit's identifier as the client gives it, secret or not.
---The client cannot remove the hook: subscribe once.
---@param handler fun(tooltip: GameTooltip, id: string?)
function ns.Platform.OnUnitTooltip(handler)
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip, data)
    handler(tooltip, data and data.guid)
  end)
end
