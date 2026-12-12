-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local support = require("spec.support.addon")

local SECRET, isSecret = support.SECRET, support.isSecret

local PLAYER_GUID = "Player-1-0000000A"
local KILLER_GUID = "Player-1-0000000B"
-- Combat log flags read from a hostile player and a hostile NPC in the death recap.
local HOSTILE_PLAYER_FLAGS = 66888
local HOSTILE_NPC_FLAGS = 68168

local function loadDomain()
  return support.load("Domain/Secret.lua", "Domain/Encounter.lua").Domain
end

---A death to a hostile player, shaped like the input the platform layer builds.
local function playerDeath()
  return {
    playerGUID = PLAYER_GUID,
    zone = "Stranglethorn Vale",
    subzone = "Grom'gol Base Camp",
    character = { name = "Ownname", surname = "Ownsurname", level = 40 },
    events = {
      {
        sourceGUID = KILLER_GUID,
        sourceName = "Killername Killersurname",
        sourceFlags = HOSTILE_PLAYER_FLAGS,
        destGUID = PLAYER_GUID,
        timestamp = 1795888175.88,
      },
      {
        sourceGUID = "Creature-0-1-0-1-1562-0000000001",
        sourceName = "Some NPC",
        sourceFlags = HOSTILE_NPC_FLAGS,
        destGUID = PLAYER_GUID,
        timestamp = 1795888130.497,
      },
    },
  }
end

describe("Domain.Secret.Contains", function()
  it("finds a secret value at any depth", function()
    local Secret = loadDomain().Secret
    assert.is_true(Secret.Contains(SECRET, isSecret))
    assert.is_true(Secret.Contains({ a = { b = { SECRET } } }, isSecret))
  end)

  it("accepts plain values and tables", function()
    local Secret = loadDomain().Secret
    assert.is_false(Secret.Contains("text", isSecret))
    assert.is_false(Secret.Contains({ a = 1, b = { "x", true } }, isSecret))
  end)
end)

describe("Domain.Encounter.FromDeath", function()
  it("stores the facts of a death to a hostile player", function()
    local encounter = assert(loadDomain().Encounter.FromDeath(playerDeath(), isSecret, {}))
    assert.are.same({
      outcome = "death",
      time = 1795888175.88,
      zone = "Stranglethorn Vale",
      subzone = "Grom'gol Base Camp",
      character = { name = "Ownname", surname = "Ownsurname", level = 40 },
      enemy = { id = KILLER_GUID, idKind = "guid", name = "Killername", surname = "Killersurname" },
      provenance = {
        time = "observed",
        zone = "observed",
        subzone = "observed",
        ["character.name"] = "observed",
        ["character.surname"] = "observed",
        ["character.level"] = "observed",
        ["enemy.id"] = "observed",
        ["enemy.name"] = "inferred",
        ["enemy.surname"] = "inferred",
      },
    }, encounter)
  end)

  it("leaves enemy class, race and level unknown with no recent sightings: the recap has none", function()
    local enemy = loadDomain().Encounter.FromDeath(playerDeath(), isSecret, {}).enemy
    assert.is_nil(enemy.class)
    assert.is_nil(enemy.race)
    assert.is_nil(enemy.level)
  end)

  local function sightingOf(id)
    return { id = id, name = "Othername", surname = "Othersurname", class = "ROGUE", race = "Orc", level = 42 }
  end

  it("takes class, race and level from the recent sighting of the killer, marked observed", function()
    local recent = { sightingOf("Player-1-0000000C"), sightingOf(KILLER_GUID) }
    recent[1].class, recent[1].race, recent[1].level = "MAGE", "Troll", 10
    local encounter = assert(loadDomain().Encounter.FromDeath(playerDeath(), isSecret, recent))
    assert.are.same({
      id = KILLER_GUID,
      idKind = "guid",
      name = "Killername",
      surname = "Killersurname",
      class = "ROGUE",
      race = "Orc",
      level = 42,
    }, encounter.enemy)
    assert.are.equal("observed", encounter.provenance["enemy.class"])
    assert.are.equal("observed", encounter.provenance["enemy.race"])
    assert.are.equal("observed", encounter.provenance["enemy.level"])
    assert.are.equal("inferred", encounter.provenance["enemy.name"])
  end)

  it("keeps unknown the facts the sighting of the killer lacks", function()
    local recent = { { id = KILLER_GUID, name = "Killername", class = "ROGUE" } }
    local encounter = assert(loadDomain().Encounter.FromDeath(playerDeath(), isSecret, recent))
    assert.are.equal("ROGUE", encounter.enemy.class)
    for _, fact in ipairs({ "race", "level" }) do
      assert.are.equal(nil, encounter.enemy[fact], fact)
      assert.are.equal(nil, encounter.provenance["enemy." .. fact], fact)
    end
  end)

  it("leaves class, race and level unknown when the killer was not seen", function()
    local recent = { sightingOf("Player-1-0000000C") }
    local encounter = assert(loadDomain().Encounter.FromDeath(playerDeath(), isSecret, recent))
    for _, fact in ipairs({ "class", "race", "level" }) do
      assert.are.equal(nil, encounter.enemy[fact], fact)
      assert.are.equal(nil, encounter.provenance["enemy." .. fact], fact)
    end
  end)

  it("records the death without the facts of a sighting holding a secret value", function()
    local cases = { "id", "class", "race", "level" }
    for _, field in ipairs(cases) do
      local seen = sightingOf(KILLER_GUID)
      seen[field] = SECRET
      local encounter = assert(loadDomain().Encounter.FromDeath(playerDeath(), isSecret, { seen }))
      assert.are.equal(nil, encounter.enemy.class, field)
      assert.are.equal(nil, encounter.enemy.race, field)
      assert.are.equal(nil, encounter.enemy.level, field)
    end
  end)

  it("stores a name without a space as the name, with the surname unknown", function()
    local death = playerDeath()
    death.events[1].sourceName = "Killername"
    local encounter = loadDomain().Encounter.FromDeath(death, isSecret, {})
    assert.are.equal("Killername", encounter.enemy.name)
    assert.is_nil(encounter.enemy.surname)
    assert.is_nil(encounter.provenance["enemy.surname"])
  end)

  it("treats an empty subzone as unknown", function()
    local death = playerDeath()
    death.subzone = ""
    local encounter = loadDomain().Encounter.FromDeath(death, isSecret, {})
    assert.is_nil(encounter.subzone)
    assert.is_nil(encounter.provenance.subzone)
  end)

  it("uses only the newest recap event as the killing blow", function()
    local death = playerDeath()
    table.insert(death.events, 1, {
      sourceGUID = "Creature-0-1-0-1-1562-0000000002",
      sourceName = "Another NPC",
      sourceFlags = HOSTILE_NPC_FLAGS,
      destGUID = PLAYER_GUID,
      timestamp = 1795888176.1,
    })
    local encounter, reason = loadDomain().Encounter.FromDeath(death, isSecret, {})
    assert.is_nil(encounter)
    assert.are.equal("not-hostile-player", reason)
  end)

  it("records nothing for a death to an NPC", function()
    local death = playerDeath()
    death.events[1].sourceGUID = "Creature-0-1-0-1-1562-0000000001"
    death.events[1].sourceFlags = HOSTILE_NPC_FLAGS
    local encounter, reason = loadDomain().Encounter.FromDeath(death, isSecret, {})
    assert.is_nil(encounter)
    assert.are.equal("not-hostile-player", reason)
  end)

  it("records nothing for a player who is not hostile", function()
    local death = playerDeath()
    death.events[1].sourceFlags = HOSTILE_PLAYER_FLAGS - 0x40 -- reaction bit cleared
    local _, reason = loadDomain().Encounter.FromDeath(death, isSecret, {})
    assert.are.equal("not-hostile-player", reason)
  end)

  it("records nothing for a killing blow without a source", function()
    local death = playerDeath()
    death.events[1].sourceGUID = nil
    death.events[1].sourceName = nil
    death.events[1].sourceFlags = nil
    local _, reason = loadDomain().Encounter.FromDeath(death, isSecret, {})
    assert.are.equal("not-hostile-player", reason)
  end)

  it("records nothing when the recap is about someone else", function()
    local death = playerDeath()
    death.events[1].destGUID = "Player-1-0000000C"
    local _, reason = loadDomain().Encounter.FromDeath(death, isSecret, {})
    assert.are.equal("not-own-death", reason)
  end)

  it("records nothing for an empty recap", function()
    local death = playerDeath()
    death.events = {}
    local _, reason = loadDomain().Encounter.FromDeath(death, isSecret, {})
    assert.are.equal("no-events", reason)
  end)

  it("refuses any secret value before reading it", function()
    local Encounter = loadDomain().Encounter
    local cases = {
      function(d)
        d.events[1].sourceName = SECRET
      end,
      function(d)
        d.events[1].sourceGUID = SECRET
      end,
      function(d)
        d.character.level = SECRET
      end,
      function(d)
        d.zone = SECRET
      end,
      function(d)
        d.events[2].timestamp = SECRET
      end,
    }
    for i, makeSecret in ipairs(cases) do
      local death = playerDeath()
      makeSecret(death)
      local encounter, reason = Encounter.FromDeath(death, isSecret, {})
      assert.are.equal(nil, encounter, "case " .. i)
      assert.are.equal("secret", reason, "case " .. i)
    end
  end)
end)

describe("Domain.Encounter.FromAttribution", function()
  local DEATH_TIME = 1795888200

  local function seen()
    return {
      id = KILLER_GUID,
      name = "Killername",
      surname = "Killersurname",
      class = "ROGUE",
      race = "Orc",
      level = 42,
    }
  end

  it("stores the user's pick as the killer, marked as entered by the user", function()
    local encounter = assert(loadDomain().Encounter.FromAttribution(playerDeath(), seen(), DEATH_TIME, isSecret))
    assert.are.same({
      outcome = "death",
      time = DEATH_TIME,
      zone = "Stranglethorn Vale",
      subzone = "Grom'gol Base Camp",
      character = { name = "Ownname", surname = "Ownsurname", level = 40 },
      enemy = {
        id = KILLER_GUID,
        idKind = "guid",
        name = "Killername",
        surname = "Killersurname",
        class = "ROGUE",
        race = "Orc",
        level = 42,
      },
      provenance = {
        time = "observed",
        zone = "observed",
        subzone = "observed",
        ["character.name"] = "observed",
        ["character.surname"] = "observed",
        ["character.level"] = "observed",
        ["enemy.id"] = "user",
        ["enemy.name"] = "user",
        ["enemy.surname"] = "user",
        ["enemy.class"] = "observed",
        ["enemy.race"] = "observed",
        ["enemy.level"] = "observed",
      },
    }, encounter)
  end)

  it("gives no Provenance to facts that are unknown", function()
    local death = playerDeath()
    death.subzone = ""
    local enemy = { id = KILLER_GUID, name = "Killername" }
    local encounter = loadDomain().Encounter.FromAttribution(death, enemy, DEATH_TIME, isSecret)

    assert.is_nil(encounter.subzone)
    assert.are.same({ id = KILLER_GUID, idKind = "guid", name = "Killername" }, encounter.enemy)
    for _, path in ipairs({ "subzone", "enemy.surname", "enemy.class", "enemy.race", "enemy.level" }) do
      assert.are.equal(nil, encounter.provenance[path], path)
    end
  end)

  it("has the shape the saved history accepts on load", function()
    local ns = support.load("Domain/Secret.lua", "Domain/Encounter.lua", "Persistence/Schema.lua")
    local encounter = ns.Domain.Encounter.FromAttribution(playerDeath(), seen(), DEATH_TIME, isSecret)
    assert.is_true(ns.Persistence.Schema.IsEncounter(encounter))
  end)

  it("does not depend on the death recap", function()
    local death = playerDeath()
    death.events = { { sourceName = SECRET } }
    assert.is_table(loadDomain().Encounter.FromAttribution(death, seen(), DEATH_TIME, isSecret))
  end)

  it("refuses any secret value it would store", function()
    local Encounter = loadDomain().Encounter
    local death = playerDeath()
    death.character.name = SECRET
    assert.is_nil(Encounter.FromAttribution(death, seen(), DEATH_TIME, isSecret))
    local enemy = seen()
    enemy.class = SECRET
    assert.is_nil(Encounter.FromAttribution(playerDeath(), enemy, DEATH_TIME, isSecret))
    assert.is_nil(Encounter.FromAttribution(playerDeath(), seen(), SECRET, isSecret))
  end)
end)

describe("Domain.Encounter.IsSameEncounter", function()
  it("matches the same killer at the same time", function()
    local Encounter = loadDomain().Encounter
    local a = Encounter.FromDeath(playerDeath(), isSecret, {})
    local b = Encounter.FromDeath(playerDeath(), isSecret, {})
    assert.is_true(Encounter.IsSameEncounter(a, b))
  end)

  it("tells apart two deaths to the same killer", function()
    local Encounter = loadDomain().Encounter
    local a = Encounter.FromDeath(playerDeath(), isSecret, {})
    local later = playerDeath()
    later.events[1].timestamp = later.events[1].timestamp + 1
    local b = Encounter.FromDeath(later, isSecret, {})
    assert.is_false(Encounter.IsSameEncounter(a, b))
  end)

  it("matches kills of the same Known Enemy at most two seconds apart", function()
    local IsSameEncounter = loadDomain().Encounter.IsSameEncounter
    local function kill(time)
      return { outcome = "kill", time = time, enemy = { id = KILLER_GUID } }
    end
    assert.is_true(IsSameEncounter(kill(100), kill(102)))
    assert.is_true(IsSameEncounter(kill(102), kill(100)))
    assert.is_false(IsSameEncounter(kill(100), kill(103)))
  end)

  it("tells a kill apart from a death at the same time", function()
    local IsSameEncounter = loadDomain().Encounter.IsSameEncounter
    local death = { outcome = "death", time = 100, enemy = { id = KILLER_GUID } }
    local kill = { outcome = "kill", time = 100, enemy = { id = KILLER_GUID } }
    assert.is_false(IsSameEncounter(death, kill))
  end)
end)

describe("Domain.Encounter.FromKill", function()
  local KILL_TIME = 1795888300

  ---A killing blow by the Character, shaped like the input Recording builds.
  local function ownKill()
    return {
      attackerGUID = PLAYER_GUID,
      targetGUID = KILLER_GUID,
      time = KILL_TIME,
      playerGUID = PLAYER_GUID,
      zone = "Stranglethorn Vale",
      subzone = "",
      character = { name = "Ownname", surname = "Ownsurname", level = 41 },
    }
  end

  ---The Known Enemy's newest stored Encounter.
  local function stored()
    return {
      outcome = "death",
      time = 1795888175.88,
      character = { name = "Ownname", level = 40 },
      enemy = {
        id = KILLER_GUID,
        idKind = "guid",
        name = "Killername",
        surname = "Killersurname",
        class = "ROGUE",
        race = "Orc",
        level = 42,
      },
      provenance = { ["enemy.class"] = "observed", ["enemy.race"] = "observed" },
    }
  end

  it("takes the enemy's facts from a recent sighting, marked observed", function()
    local seen =
      { id = KILLER_GUID, name = "Killername", surname = "Newsurname", class = "ROGUE", race = "Orc", level = 43 }
    local encounter = assert(loadDomain().Encounter.FromKill(ownKill(), isSecret, { seen }, stored()))
    assert.are.same({
      outcome = "kill",
      time = KILL_TIME,
      zone = "Stranglethorn Vale",
      character = { name = "Ownname", surname = "Ownsurname", level = 41 },
      enemy = {
        id = KILLER_GUID,
        idKind = "guid",
        name = "Killername",
        surname = "Newsurname",
        class = "ROGUE",
        race = "Orc",
        level = 43,
      },
      provenance = {
        time = "observed",
        zone = "observed",
        ["character.name"] = "observed",
        ["character.surname"] = "observed",
        ["character.level"] = "observed",
        ["enemy.id"] = "observed",
        ["enemy.name"] = "observed",
        ["enemy.surname"] = "observed",
        ["enemy.class"] = "observed",
        ["enemy.race"] = "observed",
        ["enemy.level"] = "observed",
      },
    }, encounter)
  end)

  it("falls back to the stored Encounter without a sighting, leaving the level unknown", function()
    local encounter = assert(loadDomain().Encounter.FromKill(ownKill(), isSecret, {}, stored()))
    assert.are.same({
      id = KILLER_GUID,
      idKind = "guid",
      name = "Killername",
      surname = "Killersurname",
      class = "ROGUE",
      race = "Orc",
    }, encounter.enemy)
    local provenance = encounter.provenance
    assert.are.same(
      { "inferred", "inferred", "observed", "observed" },
      { provenance["enemy.name"], provenance["enemy.surname"], provenance["enemy.class"], provenance["enemy.race"] }
    )
    assert.is_nil(provenance["enemy.level"])
  end)

  it("fills class and race missing from the sighting from the stored Encounter", function()
    local seen = { id = KILLER_GUID, name = "Killername", level = 43 }
    local encounter = assert(loadDomain().Encounter.FromKill(ownKill(), isSecret, { seen }, stored()))
    assert.are.same({ "ROGUE", "Orc", 43 }, { encounter.enemy.class, encounter.enemy.race, encounter.enemy.level })
    assert.is_nil(encounter.enemy.surname)
  end)

  it("has the shape the saved history accepts on load", function()
    local ns = support.load("Domain/Secret.lua", "Domain/Encounter.lua", "Persistence/Schema.lua")
    local encounter = ns.Domain.Encounter.FromKill(ownKill(), isSecret, {}, stored())
    assert.is_true(ns.Persistence.Schema.IsEncounter(encounter))
  end)

  it("records nothing for a killing blow by someone else", function()
    local kill = ownKill()
    kill.attackerGUID = "Player-1-0000000C"
    local encounter, reason = loadDomain().Encounter.FromKill(kill, isSecret, {}, stored())
    assert.is_nil(encounter)
    assert.are.equal("not-own-kill", reason)
  end)

  it("records nothing when the attacker and player identifiers are missing", function()
    local kill = ownKill()
    kill.attackerGUID, kill.playerGUID = nil, nil
    local encounter, reason = loadDomain().Encounter.FromKill(kill, isSecret, {}, stored())
    assert.is_nil(encounter)
    assert.are.equal("not-own-kill", reason)
  end)

  it("records nothing for a victim who is not a Known Enemy", function()
    local encounter, reason = loadDomain().Encounter.FromKill(ownKill(), isSecret, {}, nil)
    assert.is_nil(encounter)
    assert.are.equal("not-known-enemy", reason)
  end)

  it("records nothing when any value read is secret", function()
    local Encounter = loadDomain().Encounter
    for _, field in ipairs({ "attackerGUID", "targetGUID", "playerGUID", "zone", "subzone", "time" }) do
      local kill = ownKill()
      kill[field] = SECRET
      local encounter, reason = Encounter.FromKill(kill, isSecret, {}, stored())
      assert.is_nil(encounter)
      assert.are.equal("secret", reason, field)
    end
    local kill = ownKill()
    kill.character.level = SECRET
    assert.is_nil(Encounter.FromKill(kill, isSecret, {}, stored()))
  end)
end)

describe("Domain.Encounter.LevelGap", function()
  local function withLevels(characterLevel, enemyLevel)
    return {
      character = { name = "Ownname", level = characterLevel },
      enemy = { id = KILLER_GUID, level = enemyLevel },
    }
  end

  it("is the enemy's level minus the Character's", function()
    local LevelGap = loadDomain().Encounter.LevelGap
    assert.are.equal(3, LevelGap(withLevels(40, 43)))
    assert.are.equal(-5, LevelGap(withLevels(40, 35)))
    assert.are.equal(0, LevelGap(withLevels(40, 40)))
  end)

  it("is unknown when the enemy's level is unknown", function()
    assert.is_nil(loadDomain().Encounter.LevelGap(withLevels(40, nil)))
  end)
end)
