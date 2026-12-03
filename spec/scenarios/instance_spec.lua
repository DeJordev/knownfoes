-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local simulator = require("spec.support.client")

describe("Inside an instance", function()
  local client, enemy

  before_each(function()
    client = simulator.start()
    enemy = simulator.enemy()
    client:die({ recap = enemy })
    client:enterInstance()
  end)

  it("neither records a death nor offers to pick the killer", function()
    client:see(enemy)
    client:advance(1)
    client:die({ recap = enemy })
    client:die()

    assert.equal(1, #client:encounters())
    assert.is_false(client:shows("Who killed you?"))
  end)

  it("raises no alert for a Known Enemy, and does again outside", function()
    client:see(enemy)
    assert.is_false(client:shows("Known Enemy"))

    client:leaveInstance()
    client:see(enemy)
    assert.is_true(client:shows("Known Enemy"))
  end)
end)
