-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local simulator = require("spec.support.client")

describe("Writing a note about a Known Enemy", function()
  local client, vexa, morg

  before_each(function()
    client = simulator.start()
    vexa = simulator.enemy({ name = "Vexa", surname = "Thorn" })
    morg = simulator.enemy({ name = "Morg", surname = "Stone" })
    for _, killer in ipairs({ vexa, morg }) do
      client:advance(60)
      client:die({ recap = killer })
    end
    client:slash("/knownfoes")
  end)

  local function openDetail(name)
    client:click(name)
  end

  it("starts with an empty box in the detail, and nothing in the tooltip", function()
    openDetail("Vexa Thorn")

    assert.equal("", client:noteBox():GetText())
    client:click("Back")
    client:hover("Vexa Thorn")
    assert.is_false(client:shows("Note:"))
  end)

  it("keeps what is typed and shows it again when the detail is reopened", function()
    openDetail("Vexa Thorn")
    client:writeNote("Waits at the bridge")
    client:click("Back")
    openDetail("Vexa Thorn")

    assert.equal("Waits at the bridge", client:noteBox():GetText())
  end)

  it("keeps the notes apart, one per Known Enemy", function()
    openDetail("Vexa Thorn")
    client:writeNote("Waits at the bridge")
    client:click("Back")
    openDetail("Morg Stone")

    assert.equal("", client:noteBox():GetText())
  end)

  it("limits the box to 120 characters", function()
    openDetail("Vexa Thorn")

    assert.equal(120, client:noteBox().maxLetters)
  end)

  it("keeps the note through a reload and a relog", function()
    openDetail("Vexa Thorn")
    client:writeNote("Waits at the bridge")
    client:relog()
    client:slash("/knownfoes")
    openDetail("Vexa Thorn")

    assert.equal("Waits at the bridge", client:noteBox():GetText())
  end)

  it("shows the note in the Known Enemy's tooltip", function()
    openDetail("Vexa Thorn")
    client:writeNote("Waits at the bridge")
    client:click("Back")
    client:hover("Vexa Thorn")

    assert.same({
      "Vexa Thorn",
      "Note: Waits at the bridge",
      "Last place: Splintertree Post, Ashenvale",
      "Click to see the Encounters",
    }, client:tooltipLines())
  end)

  it("lets the search find the Known Enemy by its note", function()
    openDetail("Vexa Thorn")
    client:writeNote("Waits at the Bridge")
    client:click("Back")
    client:search("bridge")

    local rows = client:rows()
    assert.equal(1, #rows)
    assert.equal("Vexa Thorn", rows[1][1])
  end)

  it("does not show the note in the Recognition Alert", function()
    openDetail("Vexa Thorn")
    client:writeNote("Waits at the bridge")
    client:slash("/knownfoes")
    client:advance(600)
    client:see(vexa)

    assert.is_true(client:shows("Known Enemy"))
    assert.is_false(client:shows("Waits at the bridge"))
  end)

  it("goes with the Known Enemy when it is deleted", function()
    openDetail("Vexa Thorn")
    client:writeNote("Waits at the bridge")
    client:click("Delete")
    client:click("Delete")
    client:relog()

    assert.is_nil(client:savedNotes())
  end)

  it("goes with a reset of all data", function()
    openDetail("Vexa Thorn")
    client:writeNote("Waits at the bridge")
    client:slash("/knownfoes")
    client:clickCompartment("RightButton")
    client:click("Reset all data")
    client:click("Reset")

    assert.is_nil(client:savedNotes())
  end)

  it("hides the box while the delete question is asked", function()
    openDetail("Vexa Thorn")
    client:click("Delete")

    assert.equal(0, #client:findVisible(function(widget)
      return widget.kind == "EditBox"
    end))
  end)
end)

describe("In a Spanish client, writing a note", function()
  it("labels the box and the tooltip in Spanish", function()
    local client = simulator.start({ locale = "esES" })
    client:die({ recap = simulator.enemy({ name = "Vexa", surname = "Thorn" }) })
    client:slash("/knownfoes")
    client:click("Vexa Thorn")
    assert.is_true(client:shows("Nota:"))
    client:writeNote("Espera en el puente")
    client:click("Volver")
    client:hover("Vexa Thorn")

    assert.is_true(client:shows("Nota: Espera en el puente"))
  end)
end)
