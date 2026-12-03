-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local simulator = require("spec.support.client")

describe("In a Spanish client", function()
  local client

  before_each(function()
    client = simulator.start({ locale = "esES" })
    client:die({ recap = simulator.enemy() })
    client:advance(300)
  end)

  ---Fails if a visible text is an English string that Spanish words differently.
  local function assertNoEnglish()
    local english = {}
    local locales = client:strings()
    for key, text in pairs(locales.enUS) do
      if locales.esES[key] ~= text then
        english[text] = true
      end
    end
    local found = {}
    for _, text in ipairs(client:visibleTexts()) do
      if english[text] then
        found[#found + 1] = text
      end
    end
    assert.same({}, found)
  end

  it("summarises the history in Spanish", function()
    client:hoverCompartment()

    assert.is_true(client:shows("Muertes hoy: 1"))
    assert.is_true(client:shows("hace 5 min"))
    assertNoEnglish()
  end)

  it("prints the combat messages in Spanish", function()
    client:enterCombat()
    client:clickMinimapButton("LeftButton")
    client:clickMinimapButton("RightButton")

    assert.same({
      "Known Foes: la ventana de historial solo se abre fuera de combate.",
      "Known Foes: los ajustes se abren desde el minimapa solo fuera de combate.",
    }, client.printed)
  end)

  it("dates the list and the detail with a two-digit year", function()
    client:slash("/knownfoes")
    local row = client:rows()[1]
    assert.equal("15/01/27 08:00", row[#row])
    client:click("Grimtusk")
    assert.equal("15/01/27 08:00", client:rows()[1][1])
  end)

  it("shows the history, the settings and the picker in Spanish", function()
    client:slash("/knownfoes")
    assertNoEnglish()
    client:click("Grimtusk")
    client:click("Borrar")
    assertNoEnglish()
    client:slash("/knownfoes")

    client:clickMinimapButton("RightButton")
    client:click("Borrar todos los datos")
    client:click("Mover alerta")
    assert.is_true(client:shows("Arrastra para mover la alerta"))
    assertNoEnglish()

    client:see(simulator.enemy())
    client:die()
    assert.is_true(client:shows("¿Quién te ha matado?"))
    assertNoEnglish()
  end)
end)
