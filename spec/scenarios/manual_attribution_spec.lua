-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local simulator = require("spec.support.client")

local QUESTION = "Who killed you?"

describe("Picking the killer after an unexplained death", function()
  local client, rogue, mage

  before_each(function()
    client = simulator.start()
    rogue = simulator.enemy({ name = "Vexa", class = "ROGUE" })
    mage = simulator.enemy({ name = "Morg", class = "MAGE" })
    client:see(rogue)
    client:see(mage, "target")
    client:die()
  end)

  it("records the death against the player picked and closes", function()
    assert.is_true(client:shows(QUESTION))
    client:click("Vexa")

    assert.is_false(client:shows(QUESTION))
    assert.equal(1, #client:encounters())
    local encounter = client:encounters()[1]
    assert.equal(rogue.guid, encounter.enemy.id)
    assert.equal("user", encounter.provenance["enemy.id"])
  end)

  local closers = {
    Dismiss = function()
      client:click("Dismiss")
    end,
    ["its close button"] = function()
      client:closeWindow()
    end,
    Escape = function()
      client:escape()
    end,
  }
  for _, way in ipairs({ "Dismiss", "its close button", "Escape" }) do
    it("records nothing when closed with " .. way, function()
      closers[way]()

      assert.is_false(client:shows(QUESTION))
      assert.equal(0, #client:encounters())
    end)
  end

  it("says what a click on a row does in its tooltip", function()
    client:hover("Vexa")

    assert.same({ "Click to record them as your killer" }, client:tooltipLines())
  end)
end)
