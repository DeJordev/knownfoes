-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local simulator = require("spec.support.client")

describe("Reading the level gap", function()
  local client, killer

  ---Dies to the killer at the given level, seen a moment before; the Character is level 20.
  local function dieAt(level)
    killer.level = level
    client:advance(3600)
    client:see(killer)
    client:advance(5)
    client:die({ recap = killer })
  end

  before_each(function()
    client = simulator.start()
    killer = simulator.enemy({ name = "Vexa", surname = "Thorn" })
  end)

  local function same(a, b)
    return a[1] == b[1] and a[2] == b[2] and a[3] == b[3]
  end

  ---@param text string
  ---@return number[]
  local function colourOf(text)
    return client:text(text).textColor
  end

  it("colours the gap by sign and size, keeping the signed number", function()
    for _, level in ipairs({ 26, 23, 20, 17, 14 }) do
      dieAt(level)
    end
    client:slash("/knownfoes")
    client:click("Vexa Thorn")

    local colours = {}
    for i, text in ipairs({ "+6", "+3", "0", "-3", "-6" }) do
      colours[i] = colourOf(text)
      assert(colours[i], text .. " is not coloured")
    end
    for i = 1, #colours do
      for j = i + 1, #colours do
        assert.is_false(same(colours[i], colours[j]))
      end
    end
  end)

  it("colours gaps of the same band alike", function()
    for _, level in ipairs({ 27, 25, 22, 18 }) do
      dieAt(level)
    end
    client:slash("/knownfoes")
    client:click("Vexa Thorn")

    for _, pair in ipairs({ { "+7", "+5" }, { "+2", "-2" } }) do
      local first = assert(colourOf(pair[1]), pair[1] .. " is not coloured")
      assert.same(first, colourOf(pair[2]))
    end
  end)

  it("keeps an unknown gap neutral, whatever colour the cell had before", function()
    dieAt(30)
    client:advance(3600)
    client:die({ recap = killer }) -- not seen in the last minute: level unknown
    client:slash("/knownfoes")
    client:click("Vexa Thorn")

    assert.same({ 1, 1, 1 }, colourOf("??"))
  end)
end)
