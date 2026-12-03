-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local simulator = require("spec.support.client")

describe("Learning about a killer", function()
  local client, killer

  before_each(function()
    client = simulator.start()
    killer = simulator.enemy({ class = "MAGE", race = "Orc", level = 23 })
  end)

  ---@return KnownFoesEncounter
  local function newest()
    local encounters = client:encounters()
    return encounters[#encounters]
  end

  it("takes class, race and level from a sighting just before the death", function()
    client:see(killer)
    client:advance(20)
    client:die({ recap = killer })

    local encounter = newest()
    assert.same({ "MAGE", "Orc", 23 }, { encounter.enemy.class, encounter.enemy.race, encounter.enemy.level })
    assert.same(
      { "observed", "observed", "observed" },
      { encounter.provenance["enemy.id"], encounter.provenance["enemy.class"], encounter.provenance["enemy.level"] }
    )

    client:slash("/knownfoes")
    assert.is_true(client:shows("Mage"))
    client:click(killer.name)
    assert.is_true(client:shows("+3"))
  end)

  it("leaves them unknown when the killer was not seen in the last minute", function()
    client:see(killer)
    client:advance(61)
    client:die({ recap = killer })

    local enemy = newest().enemy
    assert.same({}, { enemy.class, enemy.race, enemy.level })
    client:slash("/knownfoes")
    assert.is_true(client:shows("Unknown"))
    client:click(killer.name)
    assert.is_true(client:shows("??"))
  end)

  it("fills only class and race on a later sighting, and keeps them after a reload", function()
    client:die({ recap = killer })
    client:advance(120)
    client:see(killer, "target")
    client:reload()

    local encounter = newest()
    assert.same({ "MAGE", "Orc" }, { encounter.enemy.class, encounter.enemy.race })
    assert.is_nil(encounter.enemy.level)
    assert.equal("observed", encounter.provenance["enemy.class"])
    assert.is_nil(encounter.provenance["enemy.level"])

    client:slash("/knownfoes")
    assert.is_true(client:shows("Mage"))
    client:click(killer.name)
    assert.is_true(client:shows("??"))
  end)
end)
