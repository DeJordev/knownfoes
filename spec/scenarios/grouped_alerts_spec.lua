-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local simulator = require("spec.support.client")

local ONE, MANY, MANY_NEMESIS = "Known Enemy", "Known Enemies", "Known Enemies · Nemesis"

describe("Several Known Enemies coming into view together", function()
  local client, alpha, bravo, charlie, delta, echo, zed

  ---Kills the Character once to `killer`, a minute after the last death.
  local function dieTo(killer)
    client:advance(60)
    client:die({ recap = killer })
  end

  before_each(function()
    client = simulator.start()
    alpha = simulator.enemy({ name = "Alpha", surname = "Aa", class = "MAGE" })
    bravo = simulator.enemy({ name = "Bravo", surname = "Bb", class = "ROGUE" })
    charlie = simulator.enemy({ name = "Charlie", surname = "Cc", class = "PRIEST" })
    delta = simulator.enemy({ name = "Delta", surname = "Dd", class = "HUNTER" })
    echo = simulator.enemy({ name = "Echo", surname = "Ee", class = "DRUID" })
    -- Zed is the Nemesis and never comes into view, so no group has one unless
    -- a scenario makes it so.
    zed = simulator.enemy({ name = "Zed", surname = "Zz" })
    for _, killer in ipairs({ zed, zed, zed, alpha, bravo, charlie, delta, echo }) do
      dieTo(killer)
    end
    client:advance(600)
  end)

  it("shows one alert that lists them, instead of the last replacing the first", function()
    client:see(alpha, "nameplate1")
    client:see(bravo, "nameplate2")

    assert.is_true(client:shows(MANY))
    assert.is_true(client:shows("Alpha Aa"))
    assert.is_true(client:shows("With Bravo Bb"))
    assert.is_false(client:shows(ONE))
  end)

  it("puts the Nemesis first and says so in the title", function()
    client:see(alpha, "nameplate1")
    client:see(zed, "nameplate2")

    assert.is_true(client:shows(MANY_NEMESIS))
    assert.is_true(client:shows("Zed Zz"))
    assert.is_true(client:shows("With Alpha Aa"))
  end)

  it("names two and counts the rest", function()
    for i, who in ipairs({ alpha, bravo, charlie, delta, echo }) do
      client:see(who, "nameplate" .. i)
    end

    assert.is_true(client:shows("Alpha Aa"))
    assert.is_true(client:shows("With Bravo Bb and 3 more"))
  end)

  it("plays the sound once for the group, when the Character turned it on", function()
    client:global("KnownFoesCharDB").sound = true
    client:see(alpha, "nameplate1")
    client:see(bravo, "nameplate2")
    client:see(charlie, "nameplate3")

    assert.equal(1, client:soundCount())
  end)

  it("keeps the alert of one when the next comes into view later", function()
    client:see(alpha, "nameplate1")
    client:advance(3)
    client:see(bravo, "nameplate2")

    assert.is_true(client:shows(ONE))
    assert.is_true(client:shows("Bravo Bb"))
    assert.is_false(client:shows("Alpha Aa"))
  end)

  it("shows the ones held in combat together once it ends", function()
    client:enterCombat()
    client:see(alpha, "nameplate1")
    client:see(bravo, "nameplate2")
    assert.is_false(client:shows(MANY))

    client:advance(20)
    client:leaveCombat()
    assert.is_true(client:shows(MANY))
    assert.is_true(client:shows("With Bravo Bb"))
  end)

  it("still alerts for each of them only once per throttle window", function()
    client:see(alpha, "nameplate1")
    client:see(bravo, "nameplate2")
    client:advance(30)

    client:see(alpha, "target")
    assert.is_false(client:shows(ONE))
    assert.is_false(client:shows(MANY))

    client:advance(300)
    client:see(alpha, "target")
    assert.is_true(client:shows(ONE))
  end)

  it("shows nothing while alerts are off", function()
    client:global("KnownFoesCharDB").alerts = false
    client:see(alpha, "nameplate1")
    client:see(bravo, "nameplate2")

    assert.is_false(client:shows(MANY))
  end)

  it("answers in Spanish in a Spanish client", function()
    client = simulator.start({ locale = "esES" })
    for _, killer in ipairs({ zed, zed, zed, alpha, bravo, charlie, delta, echo }) do
      dieTo(killer)
    end
    client:advance(600)
    for i, who in ipairs({ alpha, bravo, charlie, delta, echo }) do
      client:see(who, "nameplate" .. i)
    end

    assert.is_true(client:shows("Enemigos conocidos"))
    assert.is_true(client:shows("Con Bravo Bb y 3 más"))
  end)
end)
