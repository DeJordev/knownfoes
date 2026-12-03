-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local simulator = require("spec.support.client")

describe("Reading the streaks", function()
  local client

  before_each(function()
    client = simulator.start()
    local vexa = simulator.enemy({ name = "Vexa", surname = "Thorn" })
    local morg = simulator.enemy({ name = "Morg", surname = "Stone" })
    -- Vexa: one death, then three two minutes apart. Morg: one death.
    for _, step in ipairs({ { 0, vexa }, { 3600, vexa }, { 120, vexa }, { 120, vexa }, { 3600, morg } }) do
      client:advance(step[1] + 1)
      client:die({ recap = step[2] })
    end
    client:slash("/knownfoes")
  end)

  it("marks each death of a streak in the detail with its length, and no other", function()
    client:click("Vexa Thorn")

    local marked = {}
    for i, row in ipairs(client:rows()) do
      marked[i] = false
      for _, text in ipairs(row) do
        marked[i] = marked[i] or text == "×3"
      end
    end
    assert.same({ true, true, true, false }, marked)
  end)

  it("names the longest streak in the Known Enemy's tooltip, if there is one", function()
    client:hover("Vexa Thorn")
    assert.same({
      "Vexa Thorn",
      "Last place: Splintertree Post, Ashenvale",
      "Longest streak: ×3 in 4 min",
      "Click to see the Encounters",
    }, client:tooltipLines())

    client:hover("Morg Stone")
    assert.is_false(client:shows("streak"))
  end)
end)
