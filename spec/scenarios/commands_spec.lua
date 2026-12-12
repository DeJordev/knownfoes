-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local simulator = require("spec.support.client")

describe("Typing a slash command", function()
  local client, vexa, morg

  before_each(function()
    client = simulator.start()
    vexa = simulator.enemy({ name = "Vexa", surname = "Thorn" })
    morg = simulator.enemy({ name = "Morg", surname = "Stone" })
    for _, killer in ipairs({ vexa, vexa, morg }) do
      client:advance(60)
      client:die({ recap = killer })
    end
  end)

  ---Fires the alert for `who` and says whether it is on screen.
  local function alertsFor(who)
    client:advance(600)
    client:see(who)
    return client:shows("Known Enemy")
  end

  it("lists the commands with help", function()
    client:slash("/knownfoes help")

    assert.same({ "Known Foes: /knownfoes [help, stats, mute <name>, unmute <name>]" }, client.printed)
  end)

  it("still toggles the history without an argument, and ignores trailing spaces", function()
    client:slash("/knownfoes  ")
    assert.is_true(client:shows("Nemesis: Vexa Thorn"))

    client:slash("/knownfoes")
    assert.is_false(client:shows("Nemesis: Vexa Thorn"))
    assert.same({}, client.printed)
  end)

  it("says what it does not know, and changes nothing", function()
    client:slash("/knownfoes dance")

    assert.same({ 'Known Foes: unknown command "dance". Type /knownfoes help.' }, client.printed)
  end)

  it("prints typed text without letting it act as a chat escape code", function()
    client:slash("/knownfoes |cffff0000red")

    assert.same({ 'Known Foes: unknown command "||cffff0000red". Type /knownfoes help.' }, client.printed)
  end)

  describe("stats", function()
    it("prints the deaths, the Known Enemies and the Nemesis, to the Character's own chat", function()
      client:slash("/knownfoes stats")

      assert.same({
        "Known Foes: deaths 3, kills 0, Known Enemies 2.",
        "Known Foes: Nemesis Vexa Thorn, deaths 2.",
      }, client.printed)
    end)

    it("counts the Character's kills, and only deaths on the Nemesis line", function()
      client:kill(vexa)
      client:advance(5)
      client:kill(morg)
      client:slash("/knownfoes stats")

      assert.same({
        "Known Foes: deaths 3, kills 2, Known Enemies 2.",
        "Known Foes: Nemesis Vexa Thorn, deaths 2.",
      }, client.printed)
    end)

    it("prints kills and omits the Nemesis when only kills remain in the history", function()
      client:kill(vexa)
      local saved = client:global("KnownFoesDB")
      for i = #saved.encounters, 1, -1 do
        if saved.encounters[i].outcome == "death" then
          table.remove(saved.encounters, i)
        end
      end
      client:reload()
      client:slash("/knownfoes stats")

      assert.same({ "Known Foes: deaths 0, kills 1, Known Enemies 1." }, client.printed)
    end)

    it("says so with no history", function()
      client = simulator.start()
      client:slash("/knownfoes stats")

      assert.same({ "Known Foes: no deaths recorded." }, client.printed)
    end)
  end)

  describe("mute and unmute", function()
    it("silences a Known Enemy by its full name, ignoring case", function()
      client:slash("/knownfoes mute vexa THORN")

      assert.same({ "Known Foes: muted Vexa Thorn." }, client.printed)
      assert.is_false(alertsFor(vexa))
    end)

    it("takes a name that is alone among the Known Enemies", function()
      client:slash("/knownfoes mute Morg")

      assert.is_false(alertsFor(morg))
    end)

    it("lets alerts through again after unmute", function()
      client:slash("/knownfoes mute Vexa")
      client:slash("/knownfoes unmute vexa")

      assert.same({ "Known Foes: muted Vexa Thorn.", "Known Foes: unmuted Vexa Thorn." }, client.printed)
      assert.is_true(alertsFor(vexa))
    end)

    it("shows the mute in the history window", function()
      client:slash("/knownfoes mute Vexa")
      client:slash("/knownfoes")
      client:click("Vexa Thorn")

      assert.is_true(client:shows("Muted: no alerts"))
    end)

    it("works in combat, which only the windows refuse", function()
      client:enterCombat()
      client:slash("/knownfoes mute Vexa")

      assert.same({ "Known Foes: muted Vexa Thorn." }, client.printed)
    end)

    it("changes nothing for a name no Known Enemy has", function()
      client:slash("/knownfoes mute Nobody")

      assert.same({ 'Known Foes: no Known Enemy named "Nobody".' }, client.printed)
    end)

    it("asks for a name", function()
      client:slash("/knownfoes mute")

      assert.same({ "Known Foes: /knownfoes mute needs the name of a Known Enemy." }, client.printed)
    end)

    it("lists the matches of an ambiguous name and changes nothing", function()
      local other = simulator.enemy({ name = "Vexa", surname = "Ash" })
      client:advance(60)
      client:die({ recap = other })
      client:slash("/knownfoes mute vexa")

      assert.same({
        'Known Foes: several Known Enemies are named "vexa": Vexa Ash, Vexa Thorn. '
          .. "Use the full name, or the history window.",
      }, client.printed)
      assert.is_true(alertsFor(vexa))
    end)

    it("takes the full name even when another Known Enemy shares the first name", function()
      local other = simulator.enemy({ name = "Vexa", surname = "Ash" })
      client:advance(60)
      client:die({ recap = other })
      client:slash("/knownfoes mute Vexa Thorn")

      assert.same({ "Known Foes: muted Vexa Thorn." }, client.printed)
      assert.is_true(alertsFor(other))
    end)
  end)

  it("keeps the unreadable-data message for every command but help", function()
    client = simulator.new()
    client.disk.account.KnownFoesDB = { schema = 999 }
    client:boot()
    client:slash("/knownfoes stats")
    client:slash("/knownfoes mute Vexa")
    client:slash("/knownfoes help")

    local unreadable = "Known Foes: the saved history could not be read. "
      .. "It is not shown, and new deaths are not recorded."
    assert.same({
      unreadable,
      unreadable,
      "Known Foes: /knownfoes [help, stats, mute <name>, unmute <name>]",
    }, client.printed)
  end)

  it("answers in Spanish in a Spanish client", function()
    client = simulator.start({ locale = "esES" })
    client:die({ recap = vexa })
    client:slash("/knownfoes stats")
    client:slash("/knownfoes mute vexa")

    assert.same({
      "Known Foes: muertes 1, bajas 0, enemigos conocidos 1.",
      "Known Foes: Némesis Vexa Thorn, muertes 1.",
      "Known Foes: silenciado Vexa Thorn.",
    }, client.printed)
  end)
end)
