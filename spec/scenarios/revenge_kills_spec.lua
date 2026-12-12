-- Revenge kills: a killing blow the Character lands on a Known Enemy in the
-- open world is recorded as a Kill Encounter, silently. Nobody else's kill,
-- and no kill of anyone who is not already a Known Enemy, is recorded.

-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local simulator = require("spec.support.client")

describe("Revenge kills", function()
  local client, enemy

  before_each(function()
    client = simulator.start()
    enemy = simulator.enemy({ class = "ROGUE", race = "Orc", level = 22 })
    client:die({ recap = enemy })
    client:advance(600)
  end)

  ---@return KnownFoesEncounter[]
  local function kills()
    local result = {}
    for _, encounter in ipairs(client:encounters()) do
      if encounter.outcome == "kill" then
        result[#result + 1] = encounter
      end
    end
    return result
  end

  it("records a killing blow on a Known Enemy, with its time and place, and keeps it after a reload", function()
    client:travel("Duskwood", "Raven Hill")
    client:see(enemy)
    client:advance(5)
    client:kill(enemy)
    client:reload()

    local recorded = kills()
    assert.equal(1, #recorded)
    local kill = recorded[1]
    assert.same(
      { client.now, "Duskwood", "Raven Hill", client.character.name, client.character.level },
      { kill.time, kill.zone, kill.subzone, kill.character.name, kill.character.level }
    )
    assert.same({ enemy.guid, enemy.name, enemy.surname, "ROGUE", "Orc", 22 }, {
      kill.enemy.id,
      kill.enemy.name,
      kill.enemy.surname,
      kill.enemy.class,
      kill.enemy.race,
      kill.enemy.level,
    })
    for _, path in ipairs({ "enemy.id", "time", "zone", "subzone", "character.name", "character.level" }) do
      assert.equal("observed", kill.provenance[path], path)
    end
    assert.equal(3, client:global("KnownFoesDB").schema)
  end)

  it("records it silently: no alert, no sound and nothing in chat", function()
    local sounds = client:soundCount()
    client:kill(enemy)

    assert.equal(1, #kills())
    assert.is_false(client:shows("Known Enemy"))
    assert.equal(sounds, client:soundCount())
    assert.same({}, client.printed)
  end)

  it(
    "takes the enemy's facts from the stored Encounter when the victim was not seen, leaving the level unknown",
    function()
      client:kill(enemy)

      local kill = kills()[1]
      assert.same({ enemy.name, "inferred" }, { kill.enemy.name, kill.provenance["enemy.name"] })
      assert.is_nil(kill.enemy.level)
    end
  )

  it("records nothing for the kill of a player who is not a Known Enemy, or of an NPC", function()
    client:kill(simulator.enemy())
    client:kill(simulator.enemy({ guid = "Creature-0-1-0-1-1562-0000000001", isPlayer = false }))

    assert.same({}, kills())
    assert.equal(1, #client:encounters())
  end)

  it("records nothing when someone else lands the killing blow", function()
    client:kill(enemy, { by = simulator.character() })

    assert.same({}, kills())
  end)

  it("records nothing in an instance, and records again outside", function()
    client:enterInstance()
    client:kill(enemy)
    assert.same({}, kills())

    client:leaveInstance()
    client:kill(enemy)
    assert.equal(1, #kills())
  end)

  it("records nothing when the event's identifiers are secret", function()
    client:kill(enemy, { secret = true })

    assert.same({}, kills())
  end)

  for _, read in ipairs({ "UnitGUID", "UnitName", "UnitLevel", "GetRealZoneText", "GetSubZoneText", "IsInInstance" }) do
    it("records nothing when " .. read .. " is secret", function()
      client:makeSecret(read)
      client:kill(enemy)

      assert.same({}, kills())
      client:reload()
    end)
  end

  it("records a kill reported twice within two seconds once", function()
    client:kill(enemy)
    client:advance(2)
    client:kill(enemy)
    assert.equal(1, #kills())

    client:advance(1)
    client:kill(enemy)
    assert.equal(2, #kills())
  end)

  it("keeps a Known Enemy whose deaths fell out of the capped history, with its kills, mute and note", function()
    client:kill(enemy)
    local saved = client:global("KnownFoesDB")
    saved.muted = { [enemy.guid] = true }
    saved.notes = { [enemy.guid] = "Ganks at the docks" }
    for i = 1, 1998 do
      client:advance(1)
      client:die({ recap = simulator.enemy({ name = "Filler" .. i }) })
    end
    assert.equal(2000, #client:encounters())

    client:advance(1)
    client:die({ recap = simulator.enemy({ name = "Last" }) })
    client:reload()

    assert.equal(1, #kills())
    assert.equal("kill", client:encounters()[1].outcome)
    local db = client:global("KnownFoesDB")
    assert.is_true(db.muted[enemy.guid])
    assert.equal("Ganks at the docks", db.notes[enemy.guid])

    client:advance(1)
    client:kill(enemy)
    local encounters = client:encounters()
    assert.same({ "kill", enemy.guid }, { encounters[#encounters].outcome, encounters[#encounters].enemy.id })
  end)
end)
