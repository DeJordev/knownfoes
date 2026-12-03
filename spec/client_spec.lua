-- Behaviour of the simulated client itself, so a failing scenario points at
-- the addon rather than at the simulator.

-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local simulator = require("spec.support.client")
---@diagnostic disable-next-line: undefined-global
local support = require("spec.support.addon")

describe("Simulated client", function()
  local client, enemy

  before_each(function()
    client = simulator.start()
    enemy = simulator.enemy()
  end)

  ---Records one death to `enemy` without leaving a sighting behind.
  local function dieToEnemy()
    client:die({ recap = enemy })
  end

  it("runs on its own clock, which only moves when advanced", function()
    dieToEnemy()
    client:advance(90)
    dieToEnemy()

    local first, second = client:encounters()[1], client:encounters()[2]
    assert.equal(90, second.time - first.time)
  end)

  it("fails when the addon reads a global it does not fake", function()
    assert.has_error(function()
      return client:global("UnitHealth")
    end, "no fake for client global UnitHealth")
  end)

  it("holds an alert during combat and shows it when combat ends", function()
    dieToEnemy()
    client:enterCombat()
    client:see(enemy)
    assert.is_false(client:shows("Known Enemy"))

    client:leaveCombat()
    assert.is_true(client:shows("Known Enemy"))
  end)

  it("records nothing inside an instance, and again after leaving it", function()
    client:enterInstance()
    dieToEnemy()
    assert.equal(0, #client:encounters())

    client:leaveInstance()
    dieToEnemy()
    assert.equal(1, #client:encounters())
  end)

  it("offers the units seen when a death has no recap, and takes a click", function()
    client:see(enemy)
    client:die()
    client:click(enemy.name)

    assert.equal(enemy.guid, client:encounters()[1].enemy.id)
  end)

  it("refuses a click that matches nothing visible", function()
    assert.has_error(function()
      client:click("Nobody")
    end, 'expected one visible button "Nobody", found 0')
  end)

  it("makes any client read return secret values, until told otherwise", function()
    client:makeSecret("C_DeathRecap.GetRecapEvents")
    dieToEnemy()
    assert.equal(0, #client:encounters())

    client:reveal("C_DeathRecap.GetRecapEvents")
    dieToEnemy()
    assert.equal(1, #client:encounters())
  end)

  it("rejects making an unknown read secret", function()
    assert.has_error(function()
      client:makeSecret("UnitHealth")
    end, "no fake for client read UnitHealth")
  end)

  it("refuses to save a secret value", function()
    dieToEnemy()
    client:encounters()[1].zone = support.SECRET

    assert.has_error(function()
      client:reload()
    end, "SavedVariables cannot hold KnownFoesDB: <secret>")
  end)

  it("runs the addon in the client's locale", function()
    client = simulator.start({ locale = "esES" })
    client:slash("/knownfoes")

    assert.is_true(client:shows("Known Foes: enemigos conocidos"))
  end)

  it("opens and closes the history by slash command", function()
    client:slash("/knownfoes")
    assert.is_true(client:shows("Known Foes: Known Enemies"))

    client:slash("/knownfoes")
    assert.is_false(client:shows("Known Foes: Known Enemies"))
  end)

  it("keeps what the addon prints", function()
    client:enterCombat()
    client:slash("/knownfoes")

    assert.same({ "Known Foes: the history window opens only out of combat." }, client.printed)
  end)

  it("calls the compartment functions the TOC names", function()
    client:hoverCompartment()
    assert.is_true(client:shows("No deaths recorded."))
    client:leaveCompartment()
    assert.is_false(client:shows("No deaths recorded."))

    client:clickCompartment("RightButton")
    assert.is_true(client:shows("Show the minimap button"))
  end)

  it("places the minimap button where it is dragged, also after a reload", function()
    client:dragMinimapButton(0, 200)
    client:reload()

    local x, y = client:minimapButtonCenter()
    assert.same({ 0, 75 }, { math.floor(x + 0.5), math.floor(y + 0.5) })
  end)

  it("keeps account data across Characters and preferences with each one", function()
    local first = client.character
    dieToEnemy()
    client:clickCompartment("RightButton")
    client:click("Show the minimap button")
    assert.is_false(client:global("KnownFoesCharDB").minimapButton)

    client:relog(simulator.character({ name = "Borin" }))
    assert.equal(1, #client:encounters())
    assert.is_true(client:global("KnownFoesCharDB").minimapButton)

    client:relog(first)
    assert.is_false(client:global("KnownFoesCharDB").minimapButton)
  end)
end)
