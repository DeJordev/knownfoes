-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local simulator = require("spec.support.client")

describe("The Known Enemy line in the unit tooltip", function()
  local client, vexa

  before_each(function()
    client = simulator.start()
    vexa = simulator.enemy({ name = "Vexa", surname = "Thorn" })
    client:die({ recap = vexa })
    client:advance(60)
    client:die({ recap = vexa })
    client:advance(300)
  end)

  it("says how often a Known Enemy killed the Character and when last", function()
    assert.same({ "Known Foes: killed you ×2, last 5 min ago" }, client:hoverUnit(vexa))
  end)

  it("adds nothing for a player who never killed the Character", function()
    assert.same({}, client:hoverUnit(simulator.enemy()))
  end)

  it("adds nothing for a Muted Known Enemy", function()
    client:slash("/knownfoes mute Vexa")

    assert.same({}, client:hoverUnit(vexa))
  end)

  it("adds nothing in an instance", function()
    client:enterInstance()

    assert.same({}, client:hoverUnit(vexa))
  end)

  it("adds nothing, and does not fail, when the client keeps the identifier secret", function()
    assert.same({}, client:hoverUnit(vexa, { secret = true }))
  end)

  it("adds nothing for a tooltip that has no unit", function()
    assert.same({}, client:hoverUnit(nil))
  end)

  it("still adds the line in combat while the identifier is readable", function()
    client:enterCombat()

    assert.same({ "Known Foes: killed you ×2, last 5 min ago" }, client:hoverUnit(vexa))
  end)

  it("follows a new death at once", function()
    client:die({ recap = vexa })

    assert.same({ "Known Foes: killed you ×3, last just now" }, client:hoverUnit(vexa))
  end)

  it("speaks the client's language", function()
    client = simulator.start({ locale = "esES" })
    client:die({ recap = vexa })
    client:advance(300)

    assert.same({ "Known Foes: te ha matado ×1, la última hace 5 min" }, client:hoverUnit(vexa))
  end)
end)
