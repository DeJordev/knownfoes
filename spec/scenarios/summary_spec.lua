-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local simulator = require("spec.support.client")

local ALERT, NEMESIS_ALERT = "Known Enemy", "Known Enemy · Nemesis"

describe("Reading the Summary", function()
  local client, vexa, morg

  before_each(function()
    client = simulator.start()
    vexa = simulator.enemy({ name = "Vexa", surname = "Thorn" })
    morg = simulator.enemy({ name = "Morg", surname = "Stone" })
    -- Vexa has the most deaths; Morg the newest one.
    for _, killer in ipairs({ vexa, vexa, morg }) do
      client:advance(60)
      client:die({ recap = killer })
    end
  end)

  it("tops the history window with the deaths, the Nemesis and the most Encounters", function()
    client:slash("/knownfoes")

    assert.is_true(client:shows("Deaths: 3 · Kills: 0"))
    assert.is_true(client:shows("Known Enemies: 2"))
    assert.is_true(client:shows("Nemesis: Vexa Thorn"))
    assert.is_true(client:shows("Vexa Thorn · 2"))
    assert.is_true(client:shows("Morg Stone · 1"))
  end)

  it("lists the recent deaths, newest first, with their dates", function()
    client:slash("/knownfoes")

    assert.is_true(client:shows("Morg Stone · 01/15/27 08:03"))
    assert.is_true(client:shows("Vexa Thorn · 01/15/27 08:02"))
  end)

  it("stays the same while searching, since it covers the whole account", function()
    client:slash("/knownfoes")
    client:search("morg")

    assert.is_true(client:shows("Nemesis: Vexa Thorn"))
  end)

  it("keeps a Muted Known Enemy as the Nemesis", function()
    client:slash("/knownfoes")
    client:click("Vexa Thorn")
    client:click("Mute")
    client:click("Back")

    assert.is_true(client:shows("Nemesis: Vexa Thorn"))
  end)

  it("follows a new death the next time the window opens", function()
    client:slash("/knownfoes")
    client:slash("/knownfoes")
    for _ = 1, 2 do
      client:advance(60)
      client:die({ recap = morg })
    end
    client:slash("/knownfoes")

    assert.is_true(client:shows("Deaths: 5"))
    assert.is_true(client:shows("Nemesis: Morg Stone"))
  end)

  it("is not shown without a history", function()
    local empty = simulator.start()
    empty:slash("/knownfoes")

    assert.is_false(empty:shows("Deaths:"))
    assert.is_true(empty:shows("No Known Enemies yet."))
  end)

  it("marks the Nemesis in its Recognition Alert, and no other Known Enemy", function()
    client:advance(30)
    client:see(vexa, "target")
    assert.is_true(client:shows(NEMESIS_ALERT))

    client:advance(30)
    client:see(morg, "target")
    assert.is_true(client:shows(ALERT))
    assert.is_false(client:shows("Nemesis"))
  end)

  it("marks as the Nemesis whoever overtakes it after a new death", function()
    for _ = 1, 2 do
      client:advance(60)
      client:die({ recap = morg })
    end

    client:advance(30)
    client:see(vexa, "target")
    assert.is_false(client:shows("Nemesis"))

    client:advance(30)
    client:see(morg, "target")
    assert.is_true(client:shows(NEMESIS_ALERT))
  end)

  describe("the zones where the Character died most", function()
    ---Dies `times` times to `killer` in `zone`.
    local function dieIn(zone, times, killer)
      client:travel(zone, "Somewhere in " .. zone)
      for _ = 1, times do
        client:advance(60)
        client:die({ recap = killer })
      end
    end

    it("lists the zones with their deaths, most first, whatever the subzone", function()
      dieIn("Tanaris", 3, vexa)
      dieIn("Feralas", 2, morg)
      dieIn("Tanaris", 1, morg)
      client:slash("/knownfoes")

      assert.is_true(client:shows("Deadliest zones"))
      assert.is_true(client:shows("Tanaris · 4"))
      assert.is_true(client:shows("Feralas · 2"))
      assert.is_false(client:shows("Somewhere in Tanaris · "))
    end)

    it("shows only the three with the most deaths, the newest zone winning a tie", function()
      for _, zone in ipairs({ "Un'Goro", "Silithus", "Feralas", "Tanaris" }) do
        dieIn(zone, zone == "Un'Goro" and 1 or 2, vexa)
      end
      client:slash("/knownfoes")

      assert.is_true(client:shows("Ashenvale · 3"))
      assert.is_true(client:shows("Tanaris · 2"))
      assert.is_true(client:shows("Feralas · 2"))
      assert.is_false(client:shows("Silithus · 2"))
      assert.is_false(client:shows("Un'Goro · 1"))
    end)

    it("counts the zone of the setup deaths too, and covers the whole account while searching", function()
      client:slash("/knownfoes")
      client:search("morg")

      assert.is_true(client:shows("Ashenvale · 3"))
    end)

    it("follows a new death the next time the window opens", function()
      client:slash("/knownfoes")
      client:slash("/knownfoes")
      dieIn("Tanaris", 4, vexa)
      client:slash("/knownfoes")

      assert.is_true(client:shows("Tanaris · 4"))
      assert.is_true(client:shows("Ashenvale · 3"))
    end)

    it("answers in Spanish in a Spanish client", function()
      client = simulator.start({ locale = "esES" })
      client:travel("Tanaris")
      client:die({ recap = vexa })
      client:slash("/knownfoes")

      assert.is_true(client:shows("Zonas más mortales"))
      assert.is_true(client:shows("Tanaris · 1"))
    end)
  end)
end)
