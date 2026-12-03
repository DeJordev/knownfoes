-- `/kfselftest perf`: what the addon costs to load and to keep in memory with a
-- full history, and its CPU while idle. A measurement takes two logins, the first
-- with an empty history, which measures the harness itself, and the second with
-- a synthetic one at the cap. Each login times the client loading the saved
-- variables, starts a copy of the addon and, after two minutes idle with its
-- history window never opened, reads memory and CPU. The report subtracts the
-- first from the second. Last file of the TOC, so that the load time starts here.

local addonName, host = ...

-- Encounters the product keeps at most.
local CAP = 2000
-- Measurements kept in the saved results.
local KEPT = 10
-- Seconds for the login to settle before the copy starts, and idle before reading.
local SETTLE, IDLE = 10, 120
local PREFIX = "Known Foes Self-Test: "

---What one login showed. A read the client did not give is absent.
---@class SelfTestLoginSample
---@field encounters integer In the history the copy started with.
---@field loadMs number? From the last file running to `ADDON_LOADED`.
---@field memoryKB number?
---@field recentMs number? The profiler's recent average time per frame.
---@field profiling boolean? Whether the profiler was on.

---One measurement, as saved. It is waiting for a login until it holds `cap` or
---`interrupted`.
---@class SelfTestMeasurement
---@field startedAt integer Seconds since the epoch.
---@field build string The source the copy was made from.
---@field client string? Client version and build.
---@field empty SelfTestLoginSample?
---@field cap SelfTestLoginSample?
---@field interrupted string? Why it ended without a result.

---@return SelfTestMeasurement? measurement The one that is not over.
local function waiting()
  local saved = KnownFoesSelfTestDB
  local measurements = type(saved) == "table" and saved.measurements
  local measurement = type(measurements) == "table" and measurements[#measurements]
  if measurement and not measurement.cap and not measurement.interrupted then
    return measurement
  end
  return nil
end

---@return boolean pending Whether a measurement still needs the saved history.
function host.Measuring()
  return waiting() ~= nil
end

---The copy's saved data is the measurement's: none of it outlives it. Unless
---the real addon is surely not loaded, these globals may hold the user's own
---history (see `Load.lua`), so they are left alone.
local function removeHistory()
  local realLoaded = host.Ask(function()
    return C_AddOns.IsAddOnLoaded("KnownFoes")
  end)
  if realLoaded == false then
    KnownFoesDB = nil
    KnownFoesCharDB = nil
  end
end

local events = CreateFrame("Frame") --[[@as Frame]]
---The measurement being taken in this session.
---@type SelfTestMeasurement?
local current

local function stopWatching()
  current = nil
  events:UnregisterAllEvents()
end

---@param measurement SelfTestMeasurement
---@param reason string
local function interrupt(measurement, reason)
  stopWatching()
  measurement.interrupted = reason
  removeHistory()
  print(PREFIX .. "measurement stopped: " .. reason .. ".")
end

---@param measurement SelfTestMeasurement
---@param sample SelfTestLoginSample
local function read(measurement, sample)
  if pcall(UpdateAddOnMemoryUsage) then
    sample.memoryKB = host.Ask(GetAddOnMemoryUsage, addonName)
  end
  sample.profiling = host.Ask(function()
    return C_AddOnProfiler.IsEnabled()
  end)
  sample.recentMs = host.Ask(function()
    return C_AddOnProfiler.GetAddOnMetric(addonName, Enum.AddOnProfilerMetric.RecentAverageTime)
  end)

  stopWatching()
  if not measurement.empty then
    measurement.empty = sample
    KnownFoesDB, KnownFoesCharDB = host.SyntheticHistory(CAP), nil
    print(PREFIX .. "first half done. Log out to the character screen, log back in and wait.")
  else
    measurement.cap = sample
    removeHistory()
    print(PREFIX .. "measurement done. /reload to save it and to clear the copy.")
  end
end

---Runs `step` after `seconds`, unless the measurement ended meanwhile or may no
---longer go on.
---@param measurement SelfTestMeasurement
---@param seconds number
---@param step fun()
local function later(measurement, seconds, step)
  C_Timer.After(seconds, function()
    if current ~= measurement then
      return
    end
    local reason = host.Refusal()
    if reason then
      interrupt(measurement, reason)
      return
    end
    local ok, problem = pcall(step)
    if not ok then
      interrupt(measurement, tostring(problem))
    end
  end)
end

---Takes this login's half of a waiting measurement.
---@param loadMs number?
local function take(loadMs)
  local measurement = waiting()
  if not measurement then
    return
  end
  if measurement.build ~= host.build then
    interrupt(measurement, "the self-test was reinstalled")
    return
  end
  current = measurement
  for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_LOGOUT", "PLAYER_ENTERING_WORLD" }) do
    events:RegisterEvent(event)
  end
  local history = KnownFoesDB
  local sample = {
    encounters = type(history) == "table" and type(history.encounters) == "table" and #history.encounters or 0,
    loadMs = loadMs,
  }
  print(PREFIX .. "measuring for a little over two minutes. Do not open anything or enter combat.")
  later(measurement, SETTLE, function()
    local ns, addon = host.Instantiate("enUS")
    local script = ns.Script --[[@as SelfTestScript]]
    script.Fire("ADDON_LOADED", addon)
    script.Fire("PLAYER_LOGIN")
    script.Fire("PLAYER_ENTERING_WORLD")
    later(measurement, IDLE, function()
      read(measurement, sample)
    end)
  end)
end

---Starts a measurement, which the next two logins take.
function host.Measure()
  if host.Running() then
    print(PREFIX .. "a run is already running.")
    return
  end
  if host.Measuring() then
    print(PREFIX .. "a measurement is waiting: log out to the character screen and log back in.")
    return
  end
  local reason = host.Refusal()
  if reason then
    print(PREFIX .. "refused: " .. reason)
    return
  end
  local saved = host.Results()
  saved.measurements = saved.measurements or {}
  table.insert(saved.measurements, { startedAt = time(), build = host.build, client = host.ClientBuild() })
  while #saved.measurements > KEPT do
    table.remove(saved.measurements, 1)
  end
  KnownFoesDB, KnownFoesCharDB = host.SyntheticHistory(0), nil
  print(PREFIX .. "measurement ready. Log out to the character screen, log back in and wait.")
end

local fileRunAt

events:SetScript("OnEvent", function(self, event, loaded)
  if event == "ADDON_LOADED" then
    if loaded == addonName then
      local now = host.Ask(debugprofilestop)
      self:UnregisterEvent("ADDON_LOADED")
      take(now and fileRunAt and now - fileRunAt)
    end
  elseif current then
    if event == "PLAYER_REGEN_DISABLED" then
      interrupt(current, "in combat")
    elseif event == "PLAYER_LOGOUT" then
      interrupt(current, "logout or reload")
    else
      local reason = host.Refusal()
      if reason then
        interrupt(current, reason)
      end
    end
  end
end)
-- The one event registered outside a run: saved variables, which say whether a
-- measurement is waiting, load only after this file.
events:RegisterEvent("ADDON_LOADED")

fileRunAt = host.Ask(debugprofilestop)
