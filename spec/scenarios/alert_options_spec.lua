-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local simulator = require("spec.support.client")

local FLASH = "Flash the taskbar icon with each alert"
local SOUND = "Play a sound with each alert"
local CHOICE = "Alert sound: "

describe("The optional ways an alert gets noticed", function()
  local client, alpha, bravo

  before_each(function()
    client = simulator.start()
    alpha = simulator.enemy({ name = "Alpha", surname = "Aa" })
    bravo = simulator.enemy({ name = "Bravo", surname = "Bb" })
    client:die({ recap = alpha })
    client:advance(60)
    client:die({ recap = bravo })
    client:advance(600)
  end)

  local function openSettings()
    client:clickCompartment("RightButton")
  end

  describe("flashing the client's taskbar icon", function()
    it("is off by default", function()
      client:see(alpha)

      assert.equal(0, client.flashes)
    end)

    it("flashes once per alert when the Character turns it on in the settings", function()
      openSettings()
      client:click(FLASH)
      client:see(alpha, "nameplate1")

      assert.equal(1, client.flashes)
    end)

    it("flashes once for a group of Known Enemies, not once for each", function()
      client:global("KnownFoesCharDB").flash = true
      client:see(alpha, "nameplate1")
      client:see(bravo, "nameplate2")

      assert.equal(1, client.flashes)
    end)

    it("does not flash when alerts are off, or for a Muted Known Enemy", function()
      client:global("KnownFoesCharDB").flash = true
      client:global("KnownFoesCharDB").alerts = false
      client:see(alpha)
      assert.equal(0, client.flashes)

      client:global("KnownFoesCharDB").alerts = true
      client:slash("/knownfoes mute Bravo")
      client:see(bravo)
      assert.equal(0, client.flashes)
    end)

    it("keeps the choice for the Character after a reload", function()
      openSettings()
      client:click(FLASH)
      client:reload()

      assert.is_true(client:global("KnownFoesCharDB").flash)
    end)
  end)

  describe("choosing the alert sound", function()
    it("plays the current sound by default", function()
      client:global("KnownFoesCharDB").sound = true
      client:see(alpha)

      assert.same({ client.sounds.RAID_WARNING }, client.soundsPlayed)
    end)

    it("plays each choice as the button cycles through them, and keeps the last", function()
      openSettings()
      assert.is_true(client:shows(CHOICE .. "Raid warning"))

      client:click(CHOICE)
      assert.is_true(client:shows(CHOICE .. "Ready check"))
      assert.same({ client.sounds.READY_CHECK }, client.soundsPlayed)

      client:reload()
      assert.equal("READY_CHECK", client:global("KnownFoesCharDB").soundChoice)
    end)

    it("uses the chosen sound for the next alert, only while sound is on", function()
      openSettings()
      client:click(CHOICE)
      client.soundsPlayed = {}
      client:see(alpha)
      assert.same({}, client.soundsPlayed)

      client:click(SOUND)
      client:advance(600)
      client:see(alpha, "nameplate2")
      assert.same({ client.sounds.READY_CHECK }, client.soundsPlayed)
    end)

    it("falls back to the default sound when the client lacks the chosen one", function()
      client:global("KnownFoesCharDB").sound = true
      client:global("KnownFoesCharDB").soundChoice = "READY_CHECK"
      client.env.SOUNDKIT.READY_CHECK = nil
      client:see(alpha)

      assert.same({ client.sounds.RAID_WARNING }, client.soundsPlayed)
    end)

    it("shows the choice in Spanish", function()
      client = simulator.start({ locale = "esES" })
      client:clickCompartment("RightButton")

      assert.is_true(client:shows("Sonido de alerta: Aviso de banda"))
    end)
  end)
end)
