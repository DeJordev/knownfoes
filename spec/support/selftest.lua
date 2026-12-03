-- Test support: generates the self-test addon from the product and loads it into
-- the simulated client, with the client calls only the harness makes.

-- `require`, `io`, `loadstring` and `setfenv` are standard Lua 5.1 but absent
-- from or restricted in the client.
---@diagnostic disable-next-line: undefined-global
local selftest = require("scripts.selftest")
---@diagnostic disable-next-line: undefined-global
local manifest = require("scripts.manifest")
---@diagnostic disable-next-line: undefined-global
local simulator = require("spec.support.client")

local function read(path)
  ---@diagnostic disable-next-line: undefined-global
  local file = assert(io.open(path))
  local text = file:read("*a")
  file:close()
  return text
end

-- Client reads about other players and the Character. The copy gets these facts
-- from its script, so the real ones must never be called.
local PLAYER_READS = {
  "GetRealZoneText",
  "GetSubZoneText",
  "UnitClass",
  "UnitGUID",
  "UnitIsEnemy",
  "UnitIsPlayer",
  "UnitLevel",
  "UnitName",
  "UnitRace",
}

---Loads the self-test addon into a new session, as the client would before it
---applies SavedVariables. `session.load` finishes loading it.
---@param globals table? Globals other addons left before this one loads.
local function install(globals)
  local client = simulator.new()
  local env = client:environment({ "KnownFoesDB", "KnownFoesCharDB", "KnownFoesSelfTestDB" })
  local session = { client = client, env = env, realLoaded = false, cvars = { uiScale = "0.9" } }

  env.C_AddOns = {
    IsAddOnLoaded = function(name)
      assert(name == "KnownFoes")
      return session.realLoaded, session.realLoaded
    end,
  }
  env.C_CVar = {
    GetCVar = function(name)
      return session.cvars[name]
    end,
    SetCVar = function(name, value)
      session.cvars[name] = value
    end,
  }
  session.timers, session.shots = {}, 0
  env.C_Timer = {
    After = function(seconds, callback)
      session.timers[#session.timers + 1] = { at = client.now + seconds, callback = callback }
    end,
  }
  env.Screenshot = function()
    session.shots = session.shots + 1
    env.C_Timer.After(0, function()
      client:fire("SCREENSHOT_SUCCEEDED")
    end)
  end
  -- Milliseconds the client's high resolution clock shows.
  session.clockMs = 1000
  env.debugprofilestop = function()
    return session.clockMs
  end
  session.memoryKB, session.recentMs, session.profiling = 150, 0, true
  env.UpdateAddOnMemoryUsage = function() end
  env.GetAddOnMemoryUsage = function(name)
    assert(name == "KnownFoesSelfTest")
    return session.memoryKB
  end
  env.Enum.AddOnProfilerMetric = { RecentAverageTime = 1 }
  env.C_AddOnProfiler = {
    IsEnabled = function()
      return session.profiling
    end,
    GetAddOnMetric = function(name, metric)
      assert(name == "KnownFoesSelfTest" and metric == 1)
      return session.recentMs
    end,
  }
  env.GetTime = function()
    return client.now
  end
  env.GetPhysicalScreenSize = function()
    return 1920, 1080
  end
  env.UIParent.GetScale = function()
    return tonumber(session.cvars.uiScale)
  end
  local handler = function(message)
    session.unhandled = message
  end
  env.geterrorhandler = function()
    return handler
  end
  env.seterrorhandler = function(new)
    handler = new
  end
  env.hooksecurefunc = function(owner, name, hook)
    local original = owner[name]
    owner[name] = function(...)
      local result = original(...)
      hook(...)
      return result
    end
  end
  -- Closing the game's settings hides whichever category it shows.
  local panels = {}
  local register = env.Settings.RegisterCanvasLayoutCategory
  env.Settings.RegisterCanvasLayoutCategory = function(panel, name)
    panels[#panels + 1] = panel
    return register(panel, name)
  end
  env.SettingsPanel = {}
  env.HideUIPanel = function(frame)
    assert(frame == env.SettingsPanel)
    for _, panel in ipairs(panels) do
      panel:Hide()
    end
  end
  env.GetBuildInfo = function()
    return "1.60.1", "71139"
  end
  local function forbidden()
    error("the copy read the real client", 0)
  end
  for _, name in ipairs(PLAYER_READS) do
    env[name] = forbidden
  end
  env.C_DeathRecap = { GetRecapLink = forbidden, GetRecapEvents = forbidden }
  for name, value in pairs(globals or {}) do
    env[name] = value
  end

  local files = selftest.Generate(read("KnownFoes_Forever.toc"), read, "abc1234")
  local contents = {}
  for _, file in ipairs(files) do
    contents[file.path] = file.content
  end
  local host = {}
  for _, path in ipairs(manifest.Files(files[1].content)) do
    ---@diagnostic disable-next-line: undefined-global
    local chunk = assert(loadstring(contents[path], "@" .. path))
    ---@diagnostic disable-next-line: undefined-global
    setfenv(chunk, env)
    chunk("KnownFoesSelfTest", host)
  end
  session.host = host

  ---Runs timers, in order, until none is left or `stop` answers true.
  ---@param stop (fun(): boolean)?
  function session.wait(stop)
    for _ = 1, 5000 do
      if #session.timers == 0 or (stop and stop()) then
        return
      end
      table.sort(session.timers, function(a, b)
        return a.at < b.at
      end)
      local timer = table.remove(session.timers, 1)
      client:advance(math.max(timer.at - client.now, 0))
      timer.callback()
    end
    error("the run never ended")
  end

  ---Applies SavedVariables and fires `ADDON_LOADED`, `loadMs` after the files ran.
  ---@param saved table<string, any>?
  ---@param loadMs number?
  function session.load(saved, loadMs)
    for name, value in pairs(saved or {}) do
      env[name] = value
    end
    session.clockMs = session.clockMs + (loadMs or 0)
    client:fire("ADDON_LOADED", "KnownFoesSelfTest")
  end

  ---Types the slash command, lets the run finish and returns what it saved.
  function session.run()
    client:slash("/kfselftest")
    session.wait()
    local runs = env.KnownFoesSelfTestDB.runs
    return runs[#runs]
  end
  client.env = env
  return session
end

---@return integer events Registrations over every frame.
local function registrations(session)
  local count = 0
  for _, frame in ipairs(session.client.frames) do
    for _ in pairs(frame.events) do
      count = count + 1
    end
  end
  return count
end

return { install = install, read = read, registrations = registrations }
