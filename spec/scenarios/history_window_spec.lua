-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local simulator = require("spec.support.client")

local TITLE = "Known Foes: Known Enemies"

describe("Browsing the history", function()
  local client

  before_each(function()
    client = simulator.start()
    local vexa = simulator.enemy({ name = "Vexa", surname = "Thorn" })
    local morg = simulator.enemy({ name = "Morg", surname = "Stone" })
    -- Vexa has the most deaths; Morg the newest one.
    for _, killer in ipairs({ vexa, vexa, morg }) do
      client:advance(60)
      client:die({ recap = killer })
    end
    client:slash("/knownfoes")
  end)

  ---@return string[] names The listed Known Enemies, top first.
  local function listed()
    local names = {}
    for i, row in ipairs(client:rows()) do
      names[i] = row[1]
    end
    return names
  end

  it("lists the latest killer first and sorts by each header", function()
    assert.same({ "Morg Stone", "Vexa Thorn" }, listed())
    client:click("Encounters")
    assert.same({ "Vexa Thorn", "Morg Stone" }, listed())
    client:click("Name")
    assert.same({ "Morg Stone", "Vexa Thorn" }, listed())
    client:click("Encounters")
    client:click("Last encounter")
    assert.same({ "Morg Stone", "Vexa Thorn" }, listed())
  end)

  it("narrows the list while searching, until the search is cleared", function()
    client:search("thorn")
    assert.same({ "Vexa Thorn" }, listed())
    client:search("nobody")
    assert.is_true(client:shows("No Known Enemy matches the search."))

    client:clearSearch()
    assert.equal(2, #listed())
  end)

  -- A full year did not fit the detail's date column in the client.
  it("dates the list and the detail with a two-digit year", function()
    local row = client:rows()[1]
    assert.equal("01/15/27 08:03", row[#row])
    client:click("Morg Stone")
    assert.equal("01/15/27 08:03", client:rows()[1][1])
  end)

  it("closes with its close button", function()
    client:closeWindow()

    assert.is_false(client:shows(TITLE))
  end)

  it("closes with Escape", function()
    client:escape()

    assert.is_false(client:shows(TITLE))
  end)

  it("names each Known Enemy, their last place and the click in the row's tooltip", function()
    client:hover("Vexa Thorn")

    assert.same(
      { "Vexa Thorn", "Last place: Splintertree Post, Ashenvale", "Click to see the Encounters" },
      client:tooltipLines()
    )
  end)

  it("shows a cut place and character in full in the Encounter's tooltip, and no tooltip otherwise", function()
    client:click("Morg Stone")
    client:hover("Splintertree Post")
    assert.same({}, client:tooltipLines())

    client:cut("Splintertree Post")
    client:hover("Splintertree Post")
    assert.same({ "Splintertree Post, Ashenvale", "Aldara Vale (20)" }, client:tooltipLines())
  end)

  it("mutes and unmutes the Known Enemy opened, silencing its alerts", function()
    local vexa = client:encounters()[1].enemy
    client:click("Vexa Thorn")
    client:click("Mute")
    assert.is_true(client:shows("Muted: no alerts"))
    client:see(simulator.enemy({ guid = vexa.id }))
    assert.is_false(client:shows("Encounters: 2"))

    client:click("Unmute")
    assert.is_false(client:shows("Muted: no alerts"))
    client:see(simulator.enemy({ guid = vexa.id }))
    assert.is_true(client:shows("Encounters: 2"))
  end)

  it("deletes a Known Enemy only once confirmed", function()
    client:click("Vexa Thorn")
    client:click("Delete")
    assert.is_true(client:shows("Delete Vexa Thorn and all their Encounters (2)?"))
    client:click("Cancel")
    assert.equal(3, #client:encounters())

    client:click("Delete")
    client:click("Delete")
    assert.equal(1, #client:encounters())
    assert.same({ "Morg Stone" }, listed())
  end)
end)

describe("Browsing the history in a client without the chrome's atlases", function()
  it("still lists, sorts and opens Known Enemies", function()
    local client = simulator.start({
      missingAtlases = {
        "Options_List_Hover",
        "PetList-ButtonHighlight",
        "auctionhouse-ui-sortarrow",
        "classicon-mage",
      },
    })
    local vexa = simulator.enemy({ name = "Vexa", surname = "Thorn", class = "MAGE" })
    client:see(vexa)
    client:die({ recap = vexa })
    client:slash("/knownfoes")

    client:click("Encounters")
    client:click("Vexa Thorn")
    assert.is_true(client:shows("Mage"))
    assert.is_true(client:shows("Back"))
  end)
end)
