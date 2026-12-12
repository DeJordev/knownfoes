-- Encounter construction and identity. Pure Lua: the platform layer reads the
-- client and passes plain values in.

local _, ns = ...

local Secret = ns.Domain.Secret

---How a stored fact became known.
---@alias KnownFoesProvenance "observed"|"inferred"|"user"

---The Character that died or landed the killing blow.
---@class KnownFoesCharacter
---@field name string
---@field surname string?
---@field level integer

---The Enemy Player of an Encounter. Absent fields are unknown.
---@class KnownFoesEnemy
---@field id string Stable identifier; its meaning is given by `idKind`.
---@field idKind "guid"
---@field name string
---@field surname string?
---@field class string?
---@field race string?
---@field level integer?

---One stored Encounter. Absent fields are unknown. For a death, `time` is
---the killing blow's time from the death recap, with a fraction, or the time
---of the death when the user picked the killer; for a kill, the time the
---client reported it.
---@class KnownFoesEncounter
---@field outcome "death"|"kill"
---@field time number Seconds since the epoch.
---@field zone string?
---@field subzone string?
---@field character KnownFoesCharacter
---@field enemy KnownFoesEnemy
---@field provenance table<string, KnownFoesProvenance> One entry per fact present, keyed by path (`"enemy.name"`).

---One death recap event, with the fields Recording uses.
---@class KnownFoesRecapEvent
---@field sourceGUID string?
---@field sourceName string?
---@field sourceFlags integer?
---@field destGUID string?
---@field timestamp number

---What the platform layer reads when the Character dies. Values may be secret.
---@class KnownFoesDeath
---@field playerGUID string
---@field zone string
---@field subzone string
---@field character KnownFoesCharacter
---@field events KnownFoesRecapEvent[] Death recap events, newest first.

---What Recording reads when the client reports a killing blow (`PARTY_KILL`).
---Values may be secret.
---@class KnownFoesKill
---@field attackerGUID string Who landed the killing blow.
---@field targetGUID string Who died.
---@field time number Seconds since the epoch.
---@field playerGUID string
---@field zone string
---@field subzone string
---@field character KnownFoesCharacter

-- Combat log object flags (Mainline `COMBATLOG_OBJECT_TYPE_PLAYER` and
-- `COMBATLOG_OBJECT_REACTION_HOSTILE`). Their meaning in Forever's recap is
-- inferred from the values seen for a hostile player and a hostile NPC.
local TYPE_PLAYER = 0x400
local REACTION_HOSTILE = 0x40

---@param flags integer
---@param bit integer A power of two.
---@return boolean
local function hasFlag(flags, bit)
  return math.floor(flags / bit) % 2 == 1
end

---@param event KnownFoesRecapEvent
---@return boolean
local function isHostilePlayer(event)
  local guid, name, flags = event.sourceGUID, event.sourceName, event.sourceFlags
  return type(guid) == "string"
    and guid:sub(1, 7) == "Player-"
    and type(name) == "string"
    and name ~= ""
    and type(flags) == "number"
    and hasFlag(flags, TYPE_PLAYER)
    and hasFlag(flags, REACTION_HOSTILE)
end

---The client gives an empty string for a missing zone or subzone.
---@param text string?
---@return string?
local function known(text)
  if text == "" then
    return nil
  end
  return text
end

---The sighting of the Enemy Player with this identifier. A sighting holding a
---secret value is skipped before its identifier is compared.
---@param recent KnownFoesSeenEnemy[]
---@param id string
---@param isSecret KnownFoesIsSecret
---@return KnownFoesSeenEnemy?
local function sightingOf(recent, id, isSecret)
  for _, seen in ipairs(recent) do
    if not Secret.Contains(seen, isSecret) and seen.id == id then
      return seen
    end
  end
  return nil
end

ns.Domain.Encounter = {}

---Builds the Encounter for a death, or says why there is none. The newest
---recap event is the killing blow; only a hostile player's counts. The
---recap has no class, race or level: they come from the killer's recent
---sighting, marked observed, and stay unknown without one.
---Every value is checked for secrets before anything reads it.
---@param death KnownFoesDeath
---@param isSecret KnownFoesIsSecret
---@param recent KnownFoesSeenEnemy[] The Enemy Players seen recently.
---@return KnownFoesEncounter? encounter
---@return "secret"|"no-events"|"not-own-death"|"not-hostile-player"? reason When there is no Encounter.
function ns.Domain.Encounter.FromDeath(death, isSecret, recent)
  if Secret.Contains(death, isSecret) then
    return nil, "secret"
  end
  local killingBlow = death.events[1]
  if not killingBlow then
    return nil, "no-events"
  end
  if killingBlow.destGUID ~= death.playerGUID then
    return nil, "not-own-death"
  end
  if not isHostilePlayer(killingBlow) then
    return nil, "not-hostile-player"
  end

  -- The recap joins name and surname with a space, as the Character's own
  -- `destName` shows. Splitting at the first space is an inference.
  local sourceName = killingBlow.sourceName --[[@as string]]
  local name, surname = sourceName:match("^(%S+)%s+(.+)$")
  name = name or sourceName

  local character = death.character
  local seen = sightingOf(recent, killingBlow.sourceGUID, isSecret) or {}
  local encounter = {
    outcome = "death",
    time = killingBlow.timestamp,
    zone = known(death.zone),
    subzone = known(death.subzone),
    character = { name = character.name, surname = known(character.surname), level = character.level },
    enemy = {
      id = killingBlow.sourceGUID,
      idKind = "guid",
      name = name,
      surname = surname,
      class = seen.class,
      race = seen.race,
      level = seen.level,
    },
  }
  encounter.provenance = {
    time = "observed",
    zone = encounter.zone and "observed",
    subzone = encounter.subzone and "observed",
    ["character.name"] = "observed",
    ["character.surname"] = encounter.character.surname and "observed",
    ["character.level"] = "observed",
    ["enemy.id"] = "observed",
    ["enemy.name"] = "inferred",
    ["enemy.surname"] = surname and "inferred",
    ["enemy.class"] = seen.class and "observed",
    ["enemy.race"] = seen.race and "observed",
    ["enemy.level"] = seen.level and "observed",
  }
  return encounter
end

---Builds the Encounter for a death whose killer the user picked from the
---recent sightings. The killer's identity is marked as entered by the
---user; the facts seen on the unit and the death's time and place are marked
---observed. The death recap is not read.
---@param death KnownFoesDeath
---@param enemy KnownFoesSeenEnemy The user's pick.
---@param diedAt number When the Character died, seconds since the epoch.
---@param isSecret KnownFoesIsSecret
---@return KnownFoesEncounter? encounter Nil when a value to store is secret.
function ns.Domain.Encounter.FromAttribution(death, enemy, diedAt, isSecret)
  local character = death.character
  if Secret.Contains({ death.zone, death.subzone, character, enemy, diedAt }, isSecret) then
    return nil
  end
  local encounter = {
    outcome = "death",
    time = diedAt,
    zone = known(death.zone),
    subzone = known(death.subzone),
    character = { name = character.name, surname = known(character.surname), level = character.level },
    enemy = {
      id = enemy.id,
      idKind = "guid",
      name = enemy.name,
      surname = enemy.surname,
      class = enemy.class,
      race = enemy.race,
      level = enemy.level,
    },
  }
  encounter.provenance = {
    time = "observed",
    zone = encounter.zone and "observed",
    subzone = encounter.subzone and "observed",
    ["character.name"] = "observed",
    ["character.surname"] = encounter.character.surname and "observed",
    ["character.level"] = "observed",
    ["enemy.id"] = "user",
    ["enemy.name"] = "user",
    ["enemy.surname"] = enemy.surname and "user",
    ["enemy.class"] = enemy.class and "observed",
    ["enemy.race"] = enemy.race and "observed",
    ["enemy.level"] = enemy.level and "observed",
  }
  return encounter
end

---Builds the Encounter for a killing blow the Character landed on a Known
---Enemy, or says why there is none. Only existing Known Enemies get kills:
---`fallback` is their newest stored Encounter. The enemy's facts come from
---the victim's recent sighting, marked observed; without one, name, surname,
---class and race come from `fallback` (name and surname marked inferred,
---class and race keeping its Provenance) and the level stays unknown.
---Every value is checked for secrets before anything reads it.
---@param kill KnownFoesKill
---@param isSecret KnownFoesIsSecret
---@param recent KnownFoesSeenEnemy[] The Enemy Players seen recently.
---@param fallback KnownFoesEncounter? The victim's newest stored Encounter; nil when the victim is no Known Enemy.
---@return KnownFoesEncounter? encounter
---@return "secret"|"not-own-kill"|"not-known-enemy"? reason When there is no Encounter.
function ns.Domain.Encounter.FromKill(kill, isSecret, recent, fallback)
  if Secret.Contains(kill, isSecret) then
    return nil, "secret"
  end
  if type(kill.playerGUID) ~= "string" or kill.playerGUID == "" or kill.attackerGUID ~= kill.playerGUID then
    return nil, "not-own-kill"
  end
  if not fallback or fallback.enemy.id ~= kill.targetGUID then
    return nil, "not-known-enemy"
  end

  local seen = sightingOf(recent, kill.targetGUID, isSecret)
  local stored = fallback.enemy
  local name, surname, nameProvenance = stored.name, stored.surname, "inferred"
  if seen then
    name, surname, nameProvenance = seen.name, seen.surname, "observed"
  end
  local seenFacts = seen or {}
  local class = seenFacts.class or stored.class
  local race = seenFacts.race or stored.race

  local character = kill.character
  local encounter = {
    outcome = "kill",
    time = kill.time,
    zone = known(kill.zone),
    subzone = known(kill.subzone),
    character = { name = character.name, surname = known(character.surname), level = character.level },
    enemy = {
      id = kill.targetGUID,
      idKind = "guid",
      name = name,
      surname = surname,
      class = class,
      race = race,
      level = seenFacts.level,
    },
  }
  ---@param fact "class"|"race"
  ---@return KnownFoesProvenance?
  local function factProvenance(fact)
    if seenFacts[fact] then
      return "observed"
    end
    return stored[fact] and (fallback.provenance["enemy." .. fact] or "inferred")
  end
  encounter.provenance = {
    time = "observed",
    zone = encounter.zone and "observed",
    subzone = encounter.subzone and "observed",
    ["character.name"] = "observed",
    ["character.surname"] = encounter.character.surname and "observed",
    ["character.level"] = "observed",
    ["enemy.id"] = "observed",
    ["enemy.name"] = nameProvenance,
    ["enemy.surname"] = surname and nameProvenance,
    ["enemy.class"] = factProvenance("class"),
    ["enemy.race"] = factProvenance("race"),
    ["enemy.level"] = seenFacts.level and "observed",
  }
  return encounter
end

---The most seconds between two reports of the same kill: the client may
---report one killing blow more than once.
local KILL_REPEAT = 2

---Tells whether two Encounters record the same event: same outcome and
---Enemy Player, and the same killing blow time for a death or at most
---`KILL_REPEAT` seconds apart for a kill.
---@param a KnownFoesEncounter
---@param b KnownFoesEncounter
---@return boolean
function ns.Domain.Encounter.IsSameEncounter(a, b)
  if a.outcome ~= b.outcome or a.enemy.id ~= b.enemy.id then
    return false
  end
  if a.outcome == "kill" then
    return math.abs(a.time - b.time) <= KILL_REPEAT
  end
  return a.time == b.time
end

---The enemy's level minus the Character's at the Encounter: positive
---when the enemy was higher. Derived when shown, never stored.
---@param encounter KnownFoesEncounter
---@return integer? gap Nil when either level is unknown.
function ns.Domain.Encounter.LevelGap(encounter)
  local enemyLevel, characterLevel = encounter.enemy.level, encounter.character.level
  if type(enemyLevel) ~= "number" or type(characterLevel) ~= "number" then
    return nil
  end
  return enemyLevel - characterLevel
end
