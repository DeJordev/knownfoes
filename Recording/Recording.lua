-- Records an Encounter when the Character dies to a hostile player in the
-- open world, with the class, race and level of the killer's recent
-- sighting. When the death recap names no hostile player killer, it
-- offers the recently seen Enemy Players in the picker instead. It also
-- records, silently, each killing blow the Character lands on a Known Enemy
-- in the open world. In an instance it listens only for the next loading
-- screen, to notice leaving.

local _, ns = ...

local Platform = ns.Platform
local Secret = ns.Domain.Secret
local Encounter = ns.Domain.Encounter
local Add = ns.Persistence.Store.Add
local Picker = ns.Recording.Picker

---Records the death just reported by `PLAYER_DEAD`, or offers the picker.
---@param db KnownFoesDB
---@param sightings KnownFoesSightings
local function onDeath(db, sightings)
  local death = Platform.ReadDeath()
  local diedAt = Platform.Now()
  local recent = sightings:Recent(diedAt)
  local encounter = Encounter.FromDeath(death, issecretvalue, recent)
  if encounter then
    Add(db, encounter, issecretvalue)
    return
  end
  if #recent > 0 then
    Picker.Show(recent, function(enemy)
      local attributed = Encounter.FromAttribution(death, enemy, diedAt, issecretvalue)
      if attributed then
        Add(db, attributed, issecretvalue)
      end
    end)
  end
end

---Returns the newest stored Encounter of `id`, or nil when `id` is not a Known Enemy.
---@param encounters KnownFoesEncounter[]
---@param id any
---@return KnownFoesEncounter?
local function newestEncounterOf(encounters, id)
  local newest
  for _, encounter in ipairs(encounters) do
    if encounter.enemy.id == id and (not newest or encounter.time > newest.time) then
      newest = encounter
    end
  end
  return newest
end

---Records the killing blow just reported by `PARTY_KILL` when the Character
---landed it on a Known Enemy. Shows and prints nothing.
---@param db KnownFoesDB
---@param sightings KnownFoesSightings
---@param attackerGUID string Who landed the killing blow, as the client gives it.
---@param targetGUID string Who died, as the client gives it.
local function onKill(db, sightings, attackerGUID, targetGUID)
  if issecretvalue(attackerGUID) or issecretvalue(targetGUID) then
    return
  end
  local read = Platform.ReadKill()
  if Secret.Contains(read, issecretvalue) then
    return
  end
  if type(read.playerGUID) ~= "string" or read.playerGUID == "" or attackerGUID ~= read.playerGUID then
    return
  end
  local newest = newestEncounterOf(db.encounters, targetGUID)
  if not newest then
    return
  end
  local now = Platform.Now()
  ---@type KnownFoesKill
  local kill = {
    attackerGUID = attackerGUID,
    targetGUID = targetGUID,
    time = now,
    playerGUID = read.playerGUID,
    zone = read.zone,
    subzone = read.subzone,
    character = read.character,
  }
  local encounter = Encounter.FromKill(kill, issecretvalue, sightings:Recent(now), newest)
  if encounter then
    Add(db, encounter, issecretvalue)
  end
end

---Starts recording into `db`. Call once, at `PLAYER_LOGIN`: the first
---`PLAYER_ENTERING_WORLD` follows it.
---@param db KnownFoesDB
---@param sightings KnownFoesSightings Recent sightings: the identified killer's facts, or the choices
---offered when no killer is identified.
function ns.Recording.Start(db, sightings)
  ---@type KnownFoesEventHandler
  local function onEvent(event, ...)
    if event == "PLAYER_ENTERING_WORLD" then
      local toggle = Platform.IsOpenWorld() and Platform.On or Platform.Off
      toggle("PLAYER_DEAD", onEvent)
      toggle("PARTY_KILL", onEvent)
    elseif event == "PLAYER_DEAD" and Platform.IsOpenWorld() then
      onDeath(db, sightings)
    elseif event == "PARTY_KILL" and Platform.IsOpenWorld() then
      onKill(db, sightings, ...)
    end
  end
  Platform.On("PLAYER_ENTERING_WORLD", onEvent)
end
