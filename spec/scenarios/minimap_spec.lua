-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local simulator = require("spec.support.client")

local HISTORY = "Known Foes: Known Enemies"
local SETTING = "Show the minimap button"

describe("Minimap access", function()
  local client

  before_each(function()
    client = simulator.start()
  end)

  ---@return string[] lines The tooltip's, which must be on screen.
  local function tooltip()
    assert.is_true(client.tooltip.shown)
    return client.tooltip.lines
  end

  ---@return integer x
  ---@return integer y
  local function buttonAt()
    local x, y = client:minimapButtonCenter()
    return math.floor(x + 0.5), math.floor(y + 0.5)
  end

  local entries = {
    {
      name = "minimap button",
      hover = function()
        client:hoverMinimapButton()
      end,
      leave = function()
        client:leaveMinimapButton()
      end,
      click = function(mouseButton)
        client:clickMinimapButton(mouseButton)
      end,
    },
    {
      name = "compartment entry",
      hover = function()
        client:hoverCompartment()
      end,
      leave = function()
        client:leaveCompartment()
      end,
      click = function(mouseButton)
        client:clickCompartment(mouseButton)
      end,
    },
  }

  for _, entry in ipairs(entries) do
    describe("through the " .. entry.name, function()
      it("summarises the history the window shows", function()
        local first = simulator.enemy({ name = "Vexa", surname = "Thorn" })
        local second = simulator.enemy({ name = "Morg", surname = "Stone" })
        client:die({ recap = first })
        client:advance(86400)
        client:die({ recap = first })
        client:advance(60)
        client:die({ recap = second })
        client:advance(300)

        entry.hover()
        assert.same({
          "Known Foes",
          "Known Enemies: 2",
          "Last death: Morg Stone, 5 min ago",
          "Deaths today: 2",
          "Left-click: open or close the history",
          "Right-click: open the settings",
        }, tooltip())
        entry.leave()
        assert.is_false(client.tooltip.shown)

        client:slash("/knownfoes")
        assert.equal(2, #client:rows())
      end)

      it("says so when there is no death yet", function()
        entry.hover()

        assert.same(
          { "Known Enemies: 0", "No deaths recorded.", "Deaths today: 0" },
          { tooltip()[2], tooltip()[3], tooltip()[4] }
        )
      end)

      it("opens and closes the history with a left click", function()
        entry.click("LeftButton")
        assert.is_true(client:shows(HISTORY))
        entry.click("LeftButton")
        assert.is_false(client:shows(HISTORY))
      end)

      it("opens the settings with a right click", function()
        entry.click("RightButton")

        assert.is_true(client:shows(SETTING))
      end)

      it("only prints why in combat", function()
        client:enterCombat()
        entry.click("LeftButton")
        entry.click("RightButton")

        assert.is_false(client:shows(HISTORY))
        assert.is_false(client:shows(SETTING))
        assert.same({
          "Known Foes: the history window opens only out of combat.",
          "Known Foes: the settings open from the minimap only out of combat.",
        }, client.printed)
      end)
    end)
  end

  it("closes the history when combat starts", function()
    client:slash("/knownfoes")
    client:enterCombat()

    assert.is_false(client:shows(HISTORY))
  end)

  it("names the button, so minimap button collectors can gather it", function()
    local button = client:minimapButton()
    assert.equal("KnownFoesMinimapButton", button.name)
    assert.equal(button, client.env.KnownFoesMinimapButton)
    -- Collectors skip names ending in digits (EllesmereUI does).
    assert.is_nil(button.name:match("%d$"))
  end)

  it("keeps a dragged button on the edge through a reload and a relog, opening nothing", function()
    client:dragMinimapButton(-200, 0)
    assert.same({ -75, 0 }, { buttonAt() })
    assert.is_false(client:shows(HISTORY))

    client:reload()
    assert.same({ -75, 0 }, { buttonAt() })
    client:relog()
    assert.same({ -75, 0 }, { buttonAt() })
  end)

  it("hides the button for this Character only, leaving the compartment entry", function()
    local first, second = client.character, simulator.character({ name = "Borin" })
    client:dragMinimapButton(-200, 0)
    client:clickCompartment("RightButton")
    client:click(SETTING)
    assert.is_false(client:minimapButtonShown())

    client:reload()
    assert.is_false(client:minimapButtonShown())
    client:clickCompartment("LeftButton")
    assert.is_true(client:shows(HISTORY))

    client:relog(second)
    assert.is_true(client:minimapButtonShown())
    -- The default place, bottom left.
    assert.same({ -53, -53 }, { buttonAt() })

    client:relog(first)
    assert.is_false(client:minimapButtonShown())
    client:clickCompartment("RightButton")
    client:click(SETTING)
    assert.is_true(client:minimapButtonShown())
    assert.same({ -75, 0 }, { buttonAt() })
  end)
end)
