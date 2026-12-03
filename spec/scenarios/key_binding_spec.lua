-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local simulator = require("spec.support.client")

local HISTORY = "Known Foes: Known Enemies"

describe("The history key binding", function()
  local client

  before_each(function()
    client = simulator.start()
    client:die({ recap = simulator.enemy({ name = "Vexa", surname = "Thorn" }) })
  end)

  it("opens and closes the history window like the slash command", function()
    client:pressBinding("KNOWNFOES_TOGGLE")
    assert.is_true(client:shows(HISTORY))

    client:pressBinding("KNOWNFOES_TOGGLE")
    assert.is_false(client:shows(HISTORY))
  end)

  it("opens nothing in combat, and says so", function()
    client:enterCombat()
    client:pressBinding("KNOWNFOES_TOGGLE")

    assert.is_false(client:shows(HISTORY))
    assert.same({ "Known Foes: the history window opens only out of combat." }, client.printed)
  end)

  it("says the saved history cannot be read instead of failing", function()
    client = simulator.new()
    client.disk.account.KnownFoesDB = { schema = 999 }
    client:boot()
    client:pressBinding("KNOWNFOES_TOGGLE")

    assert.equal(1, #client.printed)
    assert.is_true(client.printed[1]:find("could not be read", 1, true) ~= nil)
  end)

  it("names its header and action in the client's Keybindings, in the client's language", function()
    assert.equal("Known Foes", client:global("BINDING_HEADER_KNOWNFOES"))
    assert.equal("Open or close the history", client:global("BINDING_NAME_KNOWNFOES_TOGGLE"))

    client = simulator.start({ locale = "esES" })
    assert.equal("Abrir o cerrar el historial", client:global("BINDING_NAME_KNOWNFOES_TOGGLE"))
  end)

  it("assigns its own category in Bindings.xml without an uncategorised header row", function()
    ---@diagnostic disable-next-line: undefined-global
    local file = assert(io.open("Bindings.xml", "r"))
    local xml = file:read("*a")
    file:close()

    assert.is_truthy(xml:find('category="BINDING_HEADER_KNOWNFOES"', 1, true))
    assert.is_nil(xml:find("header=", 1, true))
  end)
end)
