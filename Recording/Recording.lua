-- Records an Encounter when the Character dies to a hostile player in the
-- open world, with the class, race and level of the killer's recent
-- sighting. When the death recap names no hostile player killer, it
-- offers the recently seen Enemy Players in the picker instead. In an
-- instance it listens only for the next loading screen, to notice leaving.

local _, ns = ...

local Platform = ns.Platform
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

---Starts recording into `db`. Call once, at `PLAYER_LOGIN`: the first
---`PLAYER_ENTERING_WORLD` follows it.
---@param db KnownFoesDB
---@param sightings KnownFoesSightings Recent sightings: the identified killer's facts, or the choices
---offered when no killer is identified.
function ns.Recording.Start(db, sightings)
  ---@type KnownFoesEventHandler
  local function onEvent(event)
    if event == "PLAYER_ENTERING_WORLD" then
      local toggle = Platform.IsOpenWorld() and Platform.On or Platform.Off
      toggle("PLAYER_DEAD", onEvent)
    elseif event == "PLAYER_DEAD" and Platform.IsOpenWorld() then
      onDeath(db, sightings)
    end
  end
  Platform.On("PLAYER_ENTERING_WORLD", onEvent)
end
