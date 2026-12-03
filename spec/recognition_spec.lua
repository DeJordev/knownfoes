-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local support = require("spec.support.addon")

local function loadRecognition()
  return support.load("Domain/Secret.lua", "Domain/Recognition.lua").Domain.Recognition
end

local KNOWN = { id = "Player-1-A", name = "Grimtusk", surname = "Bloodaxe", count = 3, lastTime = 1000 }

local function sighting(fields)
  fields = fields or {}
  return {
    id = fields.id or KNOWN.id,
    isPlayer = fields.isPlayer ~= false,
    isEnemy = fields.isEnemy ~= false,
    class = fields.class,
  }
end

local function recognizer(options)
  options = options or {}
  return loadRecognition().New({
    lookup = function(id)
      if id == KNOWN.id then
        return KNOWN
      end
    end,
    isMuted = options.isMuted or function()
      return false
    end,
    isSecret = support.isSecret,
  })
end

---Three Known Enemies, `a`, `b` and `c`, and a recognizer that knows them.
local function crowd(options)
  options = options or {}
  local known = {}
  for _, id in ipairs({ "a", "b", "c" }) do
    known[id] = { id = id, name = "Foe" .. id, count = 1, lastTime = 0 }
  end
  local r = loadRecognition().New({
    lookup = function(id)
      return known[id]
    end,
    isMuted = options.isMuted or function()
      return false
    end,
    isSecret = support.isSecret,
  })
  return r, known.a, known.b, known.c
end

describe("Domain.Recognition sightings", function()
  it("alerts for a visible Known Enemy, with its facts and time since the last Encounter", function()
    local alert = recognizer():Sighted(sighting({ class = "MAGE" }), 5000, false)

    assert.are.equal(KNOWN, alert.knownEnemy)
    assert.are.equal("MAGE", alert.class)
    assert.are.equal(4000, alert.since)
  end)

  it("falls back to the stored class when the unit gives none", function()
    local known = { id = "Player-1-B", name = "Velinde", count = 1, lastTime = 0, class = "ROGUE" }
    local alert = loadRecognition()
      .New({
        lookup = function()
          return known
        end,
        isMuted = function()
          return false
        end,
        isSecret = support.isSecret,
      })
      :Sighted(sighting({ id = known.id }), 10, false)

    assert.are.equal("ROGUE", alert.class)
  end)

  it("ignores players that are not Known Enemies", function()
    assert.is_nil(recognizer():Sighted(sighting({ id = "Player-1-Z" }), 5000, false))
  end)

  it("ignores a Muted Known Enemy", function()
    local muted = recognizer({
      isMuted = function(id)
        return id == KNOWN.id
      end,
    })

    assert.is_nil(muted:Sighted(sighting(), 5000, false))
  end)

  it("considers only players hostile to the Character", function()
    local r = recognizer()

    assert.is_nil(r:Sighted(sighting({ isEnemy = false }), 5000, false))
    assert.is_nil(r:Sighted(sighting({ isPlayer = false }), 5000, false))
  end)

  it("ignores a unit with no identifier, such as a cleared target", function()
    assert.is_nil(recognizer():Sighted({ isPlayer = false, isEnemy = false }, 5000, false))
  end)

  it("ignores a sighting with any secret value", function()
    local r = recognizer()

    assert.is_nil(r:Sighted(sighting({ id = support.SECRET }), 5000, false))
    assert.is_nil(r:Sighted(sighting({ class = support.SECRET }), 5000, false))
  end)
end)

describe("Domain.Recognition throttle", function()
  it("alerts at most once per Known Enemy in 5 minutes", function()
    local r = recognizer()

    assert.is_table(r:Sighted(sighting(), 5000, false))
    assert.is_nil(r:Sighted(sighting(), 5001, false))
    assert.is_nil(r:Sighted(sighting(), 5299, false))
  end)

  it("alerts again once 5 minutes have passed", function()
    local r = recognizer()
    r:Sighted(sighting(), 5000, false)

    assert.is_table(r:Sighted(sighting(), 5300, false))
  end)

  it("throttles each Known Enemy on its own", function()
    local other = { id = "Player-1-B", name = "Velinde", count = 1, lastTime = 0 }
    local r = loadRecognition().New({
      lookup = function(id)
        return ({ [KNOWN.id] = KNOWN, [other.id] = other })[id]
      end,
      isMuted = function()
        return false
      end,
      isSecret = support.isSecret,
    })
    r:Sighted(sighting(), 5000, false)

    assert.is_table(r:Sighted(sighting({ id = other.id }), 5001, false))
  end)
end)

describe("Domain.Recognition in combat", function()
  it("holds the alert while in combat and shows it after combat ends", function()
    local r = recognizer()

    assert.is_nil(r:Sighted(sighting(), 5000, true))
    local alert = r:CombatEnded(5030)
    assert.are.equal(KNOWN, alert.knownEnemy)
    assert.are.equal(4030, alert.since)
  end)

  it("shows a held alert only once", function()
    local r = recognizer()
    r:Sighted(sighting(), 5000, true)
    r:CombatEnded(5030)

    assert.is_nil(r:CombatEnded(5040))
  end)

  it("drops a held alert when combat lasts longer than a minute after the sighting", function()
    local r = recognizer()
    r:Sighted(sighting(), 5000, true)

    assert.is_nil(r:CombatEnded(5061))
  end)

  it("holds every sighted Known Enemy and shows them together, once each", function()
    local r, a, b = crowd()
    r:Sighted(sighting({ id = a.id }), 5000, true)
    r:Sighted(sighting({ id = b.id }), 5010, true)
    r:Sighted(sighting({ id = a.id }), 5020, true)

    local alert, group = r:CombatEnded(5030)
    assert.are.equal(a, alert.knownEnemy)
    assert.are.same({ a, b }, { group.alerts[1].knownEnemy, group.alerts[2].knownEnemy })
    assert.is_false(group.extended)
    assert.is_nil(r:CombatEnded(5031))
  end)

  it("drops only the held sightings that are too old or muted", function()
    local muted
    local r, a, b, c = crowd({
      isMuted = function(id)
        return id == muted
      end,
    })
    r:Sighted(sighting({ id = a.id }), 5000, true)
    r:Sighted(sighting({ id = b.id }), 5050, true)
    r:Sighted(sighting({ id = c.id }), 5055, true)
    muted = c.id

    local _, group = r:CombatEnded(5065)
    assert.are.same({ b }, { group.alerts[1].knownEnemy })
    assert.are.equal(1, #group.alerts)
  end)

  it("starts the throttle of every Known Enemy in a released group", function()
    local r, a, b = crowd()
    r:Sighted(sighting({ id = a.id }), 5000, true)
    r:Sighted(sighting({ id = b.id }), 5001, true)
    r:CombatEnded(5030)

    assert.is_nil(r:Sighted(sighting({ id = a.id }), 5100, false))
    assert.is_nil(r:Sighted(sighting({ id = b.id }), 5100, false))
  end)

  it("does not use up the throttle with a dropped alert", function()
    local r = recognizer()
    r:Sighted(sighting(), 5000, true)
    r:CombatEnded(5100)

    assert.is_table(r:Sighted(sighting(), 5101, false))
  end)

  it("starts the throttle when a held alert is shown", function()
    local r = recognizer()
    r:Sighted(sighting(), 5000, true)
    r:CombatEnded(5030)

    assert.is_nil(r:Sighted(sighting(), 5100, false))
  end)

  it("does not hold a Known Enemy that is throttled", function()
    local r = recognizer()
    r:Sighted(sighting(), 5000, false)
    r:Sighted(sighting(), 5100, true)

    assert.is_nil(r:CombatEnded(5110))
  end)

  it("drops a held alert for a Known Enemy muted during combat", function()
    local muted = false
    local r = recognizer({
      isMuted = function()
        return muted
      end,
    })
    r:Sighted(sighting(), 5000, true)
    muted = true

    assert.is_nil(r:CombatEnded(5010))
  end)
end)

describe("Domain.Recognition.Ago", function()
  it("gives minutes, hours or days, rounded down", function()
    local Ago = loadRecognition().Ago

    assert.are.same({ "minutes", 1 }, { Ago(60) })
    assert.are.same({ "minutes", 59 }, { Ago(3599) })
    assert.are.same({ "hours", 1 }, { Ago(3600) })
    assert.are.same({ "hours", 23 }, { Ago(86399) })
    assert.are.same({ "days", 1 }, { Ago(86400) })
    assert.are.same({ "days", 40 }, { Ago(40 * 86400 + 5) })
  end)

  it("says now for under a minute, and for a time in the future", function()
    local Ago = loadRecognition().Ago

    assert.are.equal("now", (Ago(59.5)))
    assert.are.equal("now", (Ago(-10)))
  end)
end)

describe("Domain.Recognition groups", function()
  it("gives a lone alert a group of its own", function()
    local r, a = crowd()
    local alert, group = r:Sighted(sighting({ id = a.id }), 5000, false)

    assert.are.equal(1, #group.alerts)
    assert.are.equal(alert, group.alerts[1])
    assert.is_false(group.extended)
  end)

  it("adds the Known Enemies seen within two seconds of the first to its group", function()
    local r, a, b, c = crowd()
    r:Sighted(sighting({ id = a.id }), 5000, false)
    local _, group = r:Sighted(sighting({ id = b.id }), 5001, false)
    assert.is_true(group.extended)
    local alert, same = r:Sighted(sighting({ id = c.id }), 5001.9, false)

    assert.are.equal(group, same)
    assert.are.equal(c, alert.knownEnemy)
    assert.are.same({ a, b, c }, {
      group.alerts[1].knownEnemy,
      group.alerts[2].knownEnemy,
      group.alerts[3].knownEnemy,
    })
  end)

  it("starts a new group two seconds after the first, and measures from the first only", function()
    local r, a, b, c = crowd()
    r:Sighted(sighting({ id = a.id }), 5000, false)
    r:Sighted(sighting({ id = b.id }), 5001.5, false)
    local _, group = r:Sighted(sighting({ id = c.id }), 5002, false)

    assert.are.equal(1, #group.alerts)
    assert.is_false(group.extended)
  end)

  it("keeps the alert of a Known Enemy once it is throttled out of the group", function()
    local r, a = crowd()
    r:Sighted(sighting({ id = a.id }), 5000, false)

    assert.is_nil(r:Sighted(sighting({ id = a.id }), 5001, false))
  end)

  describe("Order", function()
    local function names(alerts)
      local result = {}
      for i, alert in ipairs(alerts) do
        result[i] = alert.knownEnemy.id
      end
      return result
    end
    local function alerts(...)
      local result = {}
      for i, id in ipairs({ ... }) do
        result[i] = { knownEnemy = { id = id } }
      end
      return result
    end

    it("puts the Nemesis first and keeps the others in order", function()
      local shown, more = loadRecognition().Order(alerts("a", "b", "c"), "c", 3)

      assert.are.same({ "c", "a", "b" }, names(shown))
      assert.are.equal(0, more)
    end)

    it("keeps the first ones that fit and counts the rest", function()
      local shown, more = loadRecognition().Order(alerts("a", "b", "c", "d", "e"), nil, 3)

      assert.are.same({ "a", "b", "c" }, names(shown))
      assert.are.equal(2, more)
    end)

    it("keeps the Nemesis even when it came last", function()
      local shown, more = loadRecognition().Order(alerts("a", "b", "c", "d"), "d", 2)

      assert.are.same({ "d", "a" }, names(shown))
      assert.are.equal(2, more)
    end)

    it("does not change the group it is given", function()
      local group = alerts("a", "b")
      loadRecognition().Order(group, "b", 3)

      assert.are.same({ "a", "b" }, names(group))
    end)
  end)
end)
