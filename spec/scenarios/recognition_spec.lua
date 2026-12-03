-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local simulator = require("spec.support.client")

local ALERT = "Known Enemy"

describe("Recognising a killer", function()
  local client, killer

  before_each(function()
    client = simulator.start()
    killer = simulator.enemy({ name = "Grimtusk", surname = "Bloodaxe", class = "MAGE", level = 22 })
    client:see(killer)
    client:die({ recap = killer })
  end)

  it("stores the death with the facts seen on the killer", function()
    assert.equal(1, #client:encounters())
    local enemy = client:encounters()[1].enemy
    assert.same(
      { killer.guid, "Grimtusk", "Bloodaxe", "MAGE", "Orc", 22 },
      { enemy.id, enemy.name, enemy.surname, enemy.class, enemy.race, enemy.level }
    )
  end)

  it("alerts once when the killer comes into view again", function()
    assert.is_false(client:shows(ALERT))

    client:advance(30)
    client:see(killer, "target")
    assert.is_true(client:shows(ALERT))
    assert.is_true(client:shows("Grimtusk Bloodaxe"))

    client:advance(30)
    assert.is_false(client:shows(ALERT))
    client:see(killer, "mouseover")
    assert.is_false(client:shows(ALERT))
  end)

  it("keeps the history across a reload and still recognises the killer", function()
    client:reload()

    assert.equal(1, #client:encounters())
    client:see(killer)
    assert.is_true(client:shows(ALERT))
  end)

  it("does nothing with a unit whose identifier the client keeps secret", function()
    client:makeSecret("UnitGUID")
    client:see(killer, "target")

    assert.is_false(client:shows(ALERT))
  end)

  it("keeps the alert on screen for its whole motion, then removes it", function()
    client:see(killer)

    client:advance(8)
    assert.is_true(client:shows(ALERT))
    client:advance(2)
    assert.is_false(client:shows(ALERT))
  end)
end)

describe("Recognising a killer in a client without the dark tooltip layout", function()
  it("draws the alert with the default tooltip layout", function()
    local client = simulator.start({ missingAtlases = { "TooltipDefaultDarkLayout" } })
    local killer = simulator.enemy({ name = "Grimtusk", surname = "Bloodaxe", class = "MAGE" })
    client:see(killer)
    client:die({ recap = killer })

    client:advance(30)
    client:see(killer, "target")

    assert.equal("TooltipDefaultLayout", client:alert().layout)
  end)
end)
