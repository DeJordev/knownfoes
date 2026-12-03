-- Shows a Recognition Alert when a Known Enemy becomes visible, fills
-- the class and race their Encounters lack, and feeds every visible unit to the
-- recent sightings. Unit events are registered only in the open world; in
-- an instance only the next loading screen is listened for, to notice leaving.

local _, ns = ...

local Platform = ns.Platform
local FromEncounters, Nemesis = ns.Domain.KnownEnemies.FromEncounters, ns.Domain.KnownEnemies.Nemesis
local Store = ns.Persistence.Store
local Show = ns.Recognition.Toast.Show

-- Events that make a unit visible, with the unit each one is about. The
-- nameplate event passes its unit as the first argument instead.
local UNIT_EVENTS = {
  NAME_PLATE_UNIT_ADDED = false,
  PLAYER_TARGET_CHANGED = "target",
  UPDATE_MOUSEOVER_UNIT = "mouseover",
}

---Starts recognition over `db`. Call once, at `PLAYER_LOGIN`: the first
---`PLAYER_ENTERING_WORLD` follows it.
---@param db KnownFoesDB
---@param sightings KnownFoesSightings Receives every unit made visible.
---@param prefs KnownFoesCharDB Read at each alert, so turning alerts off takes effect at once.
function ns.Recognition.Start(db, sightings, prefs)
  -- Known Enemies by identifier, rebuilt on the first sighting after the
  -- stored Encounters change.
  ---@type table<string, KnownFoesKnownEnemy>
  local byId = {}
  ---@type string? Identifier of the Nemesis among `byId`.
  local nemesisId
  local indexedRevision = -1

  ---@param id string
  ---@return KnownFoesKnownEnemy?
  local function lookup(id)
    if Store.Revision() ~= indexedRevision then
      byId = {}
      local list = FromEncounters(db.encounters)
      for _, knownEnemy in ipairs(list) do
        byId[knownEnemy.id] = knownEnemy
      end
      local nemesis = Nemesis(list)
      nemesisId = nemesis and nemesis.id
      indexedRevision = Store.Revision()
    end
    return byId[id]
  end

  local recognizer = ns.Domain.Recognition.New({
    lookup = lookup,
    isMuted = function(id)
      return Store.IsMuted(db, id)
    end,
    isSecret = issecretvalue,
    cooldown = function()
      return prefs.alertCooldown
    end,
  })

  -- Alerts turned off are dropped, not held. Sightings and the recognizer
  -- keep running: recording needs the sightings.
  ---@param group KnownFoesAlertGroup?
  local function showIfAny(_, group)
    if group and prefs.alerts then
      -- The sighting's lookup just refreshed the Nemesis.
      Show(group, nemesisId)
    end
  end

  ---@type KnownFoesEventHandler
  local function onEvent(event, unit)
    if event == "PLAYER_ENTERING_WORLD" then
      local toggle = Platform.IsOpenWorld() and Platform.On or Platform.Off
      for name in pairs(UNIT_EVENTS) do
        toggle(name, onEvent)
      end
      toggle("PLAYER_REGEN_ENABLED", onEvent)
    elseif event == "PLAYER_REGEN_ENABLED" then
      showIfAny(recognizer:CombatEnded(Platform.Now()))
    else
      local sighting, now = Platform.ReadSighting(UNIT_EVENTS[event] or unit), Platform.Now()
      local seen = sightings:Add(sighting, now)
      -- The lookup keeps the history scan to sightings of Known Enemies.
      if seen and lookup(seen.id) then
        Store.FillEnemyFacts(db, seen, issecretvalue)
      end
      showIfAny(recognizer:Sighted(sighting, now, Platform.InCombat()))
    end
  end
  Platform.On("PLAYER_ENTERING_WORLD", onEvent)
end
