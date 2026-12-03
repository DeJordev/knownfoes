-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local simulator = require("spec.support.client")

local ALERTS = "Show an alert when a Known Enemy is in sight"
local MOVE_ALERT = "Move alert"
local LOCK_ALERT = "Lock alert"
local PREVIEW = "Drag to move the alert"

describe("Changing the settings", function()
  local client, enemy

  before_each(function()
    client = simulator.start()
    enemy = simulator.enemy({ name = "Vexa", surname = "Thorn" })
    client:die({ recap = enemy })
  end)

  local function openSettings()
    client:clickCompartment("RightButton")
  end

  it("stops the alerts of a Character that turns them off", function()
    openSettings()
    client:click(ALERTS)
    client:reload()
    client:see(enemy)

    assert.is_false(client:shows("Vexa Thorn"))
  end)

  it("keeps the sound choice after a reload", function()
    openSettings()
    client:click("Play a sound with each alert")
    client:reload()

    assert.is_true(client:global("KnownFoesCharDB").sound)
  end)

  it("lists muted Known Enemies and unmutes them", function()
    client:slash("/knownfoes")
    client:click("Vexa Thorn")
    client:click("Mute")
    client:slash("/knownfoes")
    openSettings()
    assert.same({ { "Unmute", "Vexa Thorn" } }, client:rows())

    client:click("Unmute")
    assert.same({}, client:rows())
    assert.is_true(client:shows("No muted Known Enemies."))
  end)

  it("resets all data only once confirmed", function()
    openSettings()
    client:click("Reset all data")
    assert.is_true(client:shows("Delete all 1 Encounters"))
    client:click("Cancel")
    assert.equal(1, #client:encounters())

    client:click("Reset all data")
    client:click("Reset")
    assert.equal(0, #client:encounters())
  end)

  it("shows a preview while the alert is unlocked and keeps where it is dragged", function()
    openSettings()
    client:click(MOVE_ALERT)
    assert.is_true(client:shows(PREVIEW))
    assert.is_true(client:shows(LOCK_ALERT))
    client:dragAlert(120, -80)

    client:reload()
    assert.is_true(client:shows(PREVIEW))
    client:click("Lock")
    assert.is_false(client:shows(PREVIEW))

    client:reload()
    client:see(enemy)
    assert.same({ "TOPLEFT", 120, -80 }, client:alertPosition())
  end)

  it("lets the user configure alert cooldown, alert duration and unit tooltips", function()
    openSettings()
    assert.is_true(client:shows("Alert cooldown: 5 min"))
    client:click("Alert cooldown: 5 min")
    assert.is_true(client:shows("Alert cooldown: 10 min"))

    assert.is_true(client:shows("Alert duration: 8 s"))
    client:click("Alert duration: 8 s")
    assert.is_true(client:shows("Alert duration: 12 s"))

    client:click("Show encounter count in unit tooltips")
    client:reload()

    local prefs = client:global("KnownFoesCharDB")
    assert.equal(600, prefs.alertCooldown)
    assert.equal(12, prefs.alertDuration)
    assert.is_false(prefs.tooltip)

    client:see(enemy)
    assert.is_true(client:shows("Vexa Thorn"))
    client:advance(301)
    client:see(enemy, "nameplate2")
    assert.is_false(client:shows("Vexa Thorn"))
    client:advance(300)
    client:see(enemy, "nameplate3")
    assert.is_true(client:shows("Vexa Thorn"))
  end)

  describe("the sample alert", function()
    local SAMPLE = "Show a sample alert"
    local SAMPLE_NAME = "Sample Enemy"

    it("plays the whole alert with invented data and leaves the history alone", function()
      local before = #client:encounters()
      openSettings()
      client:click(SAMPLE)

      assert.is_true(client:shows(SAMPLE_NAME))
      client:advance(8)
      assert.is_true(client:shows(SAMPLE_NAME))
      client:advance(2)
      assert.is_false(client:shows(SAMPLE_NAME))
      assert.equal(before, #client:encounters())
    end)

    it("plays the sound only when the Character turned it on", function()
      openSettings()
      client:click(SAMPLE)
      assert.equal(0, client:soundCount())

      client:click("Play a sound with each alert")
      client:click(SAMPLE)
      assert.equal(1, client:soundCount())
    end)

    it("plays even when the alerts are off", function()
      openSettings()
      client:click(ALERTS)
      client:click(SAMPLE)

      assert.is_true(client:shows(SAMPLE_NAME))
    end)

    it("does nothing in combat", function()
      openSettings()
      client:enterCombat()
      client:click(SAMPLE)

      assert.is_false(client:shows(SAMPLE_NAME))
    end)
  end)

  it("spaces the check boxes and the sound button below them without vertical overlap", function()
    openSettings()
    local panel
    for _, frame in ipairs(client.frames) do
      if frame:IsVisible() then
        for _, child in ipairs(frame.children) do
          if child:GetObjectType() == "CheckButton" then
            panel = frame
            break
          end
        end
      end
    end
    assert.is_not_nil(panel)
    local topRows = {}
    for _, child in ipairs(panel.children) do
      local kind = child:GetObjectType()
      if kind == "CheckButton" or (kind == "Button" and child.points[1] and child.points[1][1] == "TOPLEFT") then
        local y = child.points[1][3]
        local height = child.height or 0
        topRows[#topRows + 1] = { top = y, bottom = y - height }
      end
    end
    assert.is_true(#topRows >= 6)
    table.sort(topRows, function(a, b)
      return a.top > b.top
    end)
    for i = 2, #topRows do
      assert(topRows[i - 1].bottom >= topRows[i].top, "row " .. (i - 1) .. " overlaps row " .. i)
    end
  end)
end)
