-- The self-test's performance measurement, run against the simulated client over
-- several logins. This shows the harness works, not what the real client costs.

-- Each spec replaces some of the harness's fake client calls.
---@diagnostic disable: duplicate-set-field

-- `require` is standard Lua 5.1 but absent from the client.
---@diagnostic disable-next-line: undefined-global
local harness = require("spec.support.selftest")

local install, registrations = harness.install, harness.registrations

local SAVED = { "KnownFoesDB", "KnownFoesCharDB", "KnownFoesSelfTestDB" }

---Logs out and in again: the saved variables carry over, nothing else does.
---@param session table
---@param loadMs number? Milliseconds from the addon's files to `ADDON_LOADED`.
---@param prepare fun(session: table)? Changes the new client before it loads.
local function relog(session, loadMs, prepare)
  session.client:fire("PLAYER_LOGOUT")
  local saved = {}
  for _, name in ipairs(SAVED) do
    saved[name] = session.env[name]
  end
  local new = install()
  if prepare then
    prepare(new)
  end
  new.load(saved, loadMs)
  return new
end

local function arm()
  local session = install()
  session.load()
  session.client:slash("/kfselftest perf")
  return session
end

---@return table measurement The last one saved.
local function last(session)
  local measurements = session.env.KnownFoesSelfTestDB.measurements
  return measurements[#measurements]
end

local function said(session, text)
  local printed = session.client.printed
  return printed[#printed] ~= nil and printed[#printed]:find(text, 1, true) ~= nil
end

---Both logins of a whole measurement.
local function measure()
  local session = relog(arm(), 4)
  session.memoryKB = 150
  session.wait()
  session = relog(session, 25)
  session.memoryKB, session.recentMs = 4800, 0
  session.wait()
  return session
end

describe("self-test measurement", function()
  it("waits for the next login, with the copy's history empty", function()
    local session = install()
    session.load()
    session.env.KnownFoesDB = { "left by a run" }

    session.client:slash("/kfselftest perf")

    assert.same({ schema = 1, encounters = {} }, session.env.KnownFoesDB)
    assert.is_nil(session.env.KnownFoesCharDB)
    assert.equal("abc1234", last(session).build)
    assert.equal("1.60.1 (71139)", last(session).client)
    assert.equal(0, registrations(session))
    assert.equal(0, #session.timers)
    assert.is_true(said(session, "log back in"))
  end)

  it("measures the empty history, then the capped one, and removes it", function()
    local session = measure()

    local measurement = last(session)
    assert.same({ encounters = 0, loadMs = 4, memoryKB = 150, recentMs = 0, profiling = true }, measurement.empty)
    assert.same({ encounters = 2000, loadMs = 25, memoryKB = 4800, recentMs = 0, profiling = true }, measurement.cap)
    assert.is_nil(measurement.interrupted)
    assert.is_nil(session.env.KnownFoesDB)
    assert.is_nil(session.env.KnownFoesCharDB)
    assert.equal(0, registrations(session))
    assert.is_true(said(session, "/reload"))
  end)

  it("fills the history to the cap the product keeps", function()
    local session = relog(arm(), 4)
    session.wait()

    local history = session.env.KnownFoesDB
    assert.equal(2000, #history.encounters)
    local copy = session.host.Instantiate("enUS")
    assert.equal(2000, #copy.Persistence.Store.Open(history).encounters)
    table.insert(history.encounters, history.encounters[1])
    assert.equal(2000, #copy.Persistence.Store.Open(history).encounters)
  end)

  it("reads memory and CPU only after two minutes idle, with the history window never opened", function()
    local session = relog(arm(), 4)
    local started = session.client.now

    session.wait(function()
      return last(session).empty ~= nil
    end)

    assert.is_true(session.client.now - started >= 120)
    local locale = session.host.Instantiate("enUS").L
    for _, text in ipairs(session.client:visibleTexts()) do
      assert.are_not.equal(locale.SEARCH, text)
    end
  end)

  it("starts the copy as the client would, after its own load is timed", function()
    local session = relog(arm(), 4)
    assert.is_nil(session.env.Minimap.children[1])

    session.wait(function()
      return session.env.Minimap.children[1] ~= nil
    end)

    assert.is_nil(last(session).empty)
  end)

  it("keeps a read the client does not give as unknown", function()
    local session = relog(arm(), 4)
    session.profiling = false
    session.env.GetAddOnMemoryUsage = function()
      error("blocked")
    end
    session.env.C_AddOnProfiler.GetAddOnMetric = nil

    session.wait()

    assert.same({ encounters = 0, loadMs = 4, profiling = false }, last(session).empty)
  end)

  for _, case in ipairs({
    { event = "PLAYER_REGEN_DISABLED", reason = "in combat" },
    { event = "PLAYER_LOGOUT", reason = "logout or reload" },
    {
      event = "PLAYER_ENTERING_WORLD",
      reason = "in an instance",
      prepare = function(session)
        session.client.inInstance = true
      end,
    },
  }) do
    it("ends on " .. case.event .. " and removes the synthetic history", function()
      local session = relog(arm(), 4)
      session.wait()
      session = relog(session, 25)
      if case.prepare then
        case.prepare(session)
      end

      session.client:fire(case.event)

      assert.equal(case.reason, last(session).interrupted)
      assert.is_nil(last(session).cap)
      assert.is_nil(session.env.KnownFoesDB)
      assert.equal(0, registrations(session))
      session.wait()
      assert.is_nil(last(session).cap)
    end)
  end

  it("does not start the copy when a guard fails at login", function()
    local session = relog(arm(), 4, function(new)
      new.realLoaded = true
    end)

    session.wait()

    assert.equal("Known Foes is loaded: disable it and /reload", last(session).interrupted)
    assert.is_nil(last(session).empty)
    assert.is_nil(session.env.Minimap.children[1])
    assert.equal(0, registrations(session))
  end)

  it("never touches the real addon's saved data when both are enabled", function()
    local history, prefs = { "real history" }, { "real preferences" }
    local measurements = arm().env.KnownFoesSelfTestDB
    local session = install({ KnownFoesDB = history, KnownFoesCharDB = prefs })
    session.realLoaded = true

    session.load({ KnownFoesDB = { "synthetic" }, KnownFoesSelfTestDB = measurements })
    session.wait()
    session.client:fire("PLAYER_LOGOUT")

    assert.truthy(last(session).interrupted)
    assert.equal(history, session.env.KnownFoesDB)
    assert.equal(prefs, session.env.KnownFoesCharDB)
  end)

  it("leaves the saved data alone when it cannot tell whether the real addon is loaded", function()
    local history, prefs = { "real history" }, { "real preferences" }
    local measurements = arm().env.KnownFoesSelfTestDB
    local session = install({ KnownFoesDB = history, KnownFoesCharDB = prefs })
    session.realLoaded = nil

    session.load({ KnownFoesDB = { "synthetic" }, KnownFoesSelfTestDB = measurements })
    session.wait()

    assert.truthy(last(session).interrupted)
    assert.equal(history, session.env.KnownFoesDB)
    assert.equal(prefs, session.env.KnownFoesCharDB)
  end)

  it("does not mix two builds in one measurement", function()
    local session = arm()
    last(session).build = "an older one"

    session = relog(session, 4)
    session.wait()

    assert.equal("the self-test was reinstalled", last(session).interrupted)
    assert.is_nil(session.env.KnownFoesDB)
  end)

  it("takes nothing at a login with no measurement waiting", function()
    local session = relog(measure(), 4)

    assert.equal(0, #session.timers)
    assert.equal(0, registrations(session))
    assert.equal(1, #session.env.KnownFoesSelfTestDB.measurements)
  end)

  it("only reacts to its own ADDON_LOADED", function()
    local session = arm()
    local new = install()
    new.env.KnownFoesSelfTestDB = session.env.KnownFoesSelfTestDB

    new.client:fire("ADDON_LOADED", "SomethingElse")

    assert.equal(1, registrations(new))
    assert.equal(0, #new.timers)
  end)

  it("refuses to start where a run would, and saves nothing", function()
    local session = install()
    session.load()
    session.client.inCombat = true
    local history = { "untouched" }
    session.env.KnownFoesDB = history

    session.client:slash("/kfselftest perf")

    assert.equal(history, session.env.KnownFoesDB)
    assert.is_nil(session.env.KnownFoesSelfTestDB)
    assert.is_true(said(session, "refused: in combat"))
  end)

  it("keeps a run and a measurement apart", function()
    local session = arm()
    session.client:slash("/kfselftest")
    assert.is_true(said(session, "measurement"))
    assert.is_nil(session.env.KnownFoesSelfTestDB.runs[1])
    session.client:slash("/kfselftest perf")
    assert.equal(1, #session.env.KnownFoesSelfTestDB.measurements)

    session = install()
    session.load()
    session.client:slash("/kfselftest")
    session.client:slash("/kfselftest perf")

    assert.is_nil(session.env.KnownFoesSelfTestDB.measurements)
    assert.is_true(said(session, "already running"))
  end)

  it("keeps the last ten measurements, and the runs beside them", function()
    local session = install()
    session.load()
    session.run()
    local measurements = {}
    for i = 1, 10 do
      measurements[i] = { startedAt = i, build = "abc1234", interrupted = "in combat" }
    end
    session.env.KnownFoesSelfTestDB.measurements = measurements

    session.client:slash("/kfselftest perf")

    assert.equal(10, #session.env.KnownFoesSelfTestDB.measurements)
    assert.equal(2, session.env.KnownFoesSelfTestDB.measurements[1].startedAt)
    assert.equal(1, #session.env.KnownFoesSelfTestDB.runs)
  end)
end)
