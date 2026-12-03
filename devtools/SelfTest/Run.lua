-- `/kfselftest`: checks that a run is safe, then plays it a step at a time, so
-- the client can draw each surface before it is checked and photographed. The
-- results go to `KnownFoesSelfTestDB` for `make selftest-report`. Does only what
-- any addon may do: it creates and reads its own frames, takes screenshots and
-- changes the UI scale, which it puts back however the run ends. No unit,
-- protected or network call. `/kfselftest perf` measures instead (`Perf.lua`).

local _, host = ...

local LOCALES = { "enUS", "esES" }
-- Runs kept in the saved results.
local KEPT = 10
-- The smallest UI scale the client offers.
local MIN_SCALE = 0.64
-- Seconds for the client to draw a change, and to take a screenshot. File names
-- hold whole seconds, so the second wait also keeps them apart.
local SETTLE, SHOOT = 0.5, 1.2
-- The names of screenshot files, from the client's local time.
local STAMP = "%m%d%y_%H%M%S"
local PREFIX = "Known Foes Self-Test: "

---One check in one locale.
---@class SelfTestCase
---@field name string
---@field locale string
---@field result SelfTestResult
---@field detail string? Why it did not pass.

---A screenshot the run asked for.
---@class SelfTestShot
---@field surface string
---@field locale string
---@field taken string Local time of the request, as in the file's name.
---@field saved string? Local time at which the client confirmed the file.
---@field failed boolean?

---One run, as saved. A refused run has no cases.
---@class SelfTestRun
---@field startedAt integer Seconds since the epoch.
---@field build string The source the copy was made from.
---@field client string? Client version and build.
---@field clientLocale string?
---@field refused string? Why nothing ran.
---@field interrupted string? Why the run stopped early.
---@field finished boolean? Whether every step ran.
---@field cases SelfTestCase[]?
---@field shots SelfTestShot[]?
---@field restoreError string? Why the UI scale may not be as it was.

---The results SavedVariable.
---@class KnownFoesSelfTestDB
---@field schema 2
---@field runs SelfTestRun[] Oldest first.
---@field measurements SelfTestMeasurement[]? Oldest first.

---A step returns the seconds to wait before the next one, and `true` to run
---again instead of moving on.
---@alias SelfTestStep fun(): number?, boolean?

---The run in progress.
---@class SelfTestSession
---@field record SelfTestRun
---@field steps SelfTestStep[]
---@field next integer
---@field restoreScale fun()
---@field errors string[] Lua errors since the current surface opened.
---@field restoreErrors fun()?  Nil when errors cannot be captured.
---@field copy SelfTestCopy?
---@field shot SelfTestShot?

---@type SelfTestSession?
local session

---The run in progress, for code that only runs during one.
---@return SelfTestSession
local function running()
  return assert(session, "no run in progress")
end

local events = CreateFrame("Frame") --[[@as Frame]]

---The first value of a client read; nil when the read fails or is secret.
---@param read function
---@return any
function host.Ask(read, ...)
  local ok, value = pcall(read, ...)
  if ok and not issecretvalue(value) then
    return value
  end
  return nil
end

-- Each question must get a definite "no" for a run to start or go on.
local GUARDS = {
  {
    holds = function()
      return C_AddOns.IsAddOnLoaded("KnownFoes")
    end,
    refusal = "Known Foes is loaded: disable it and /reload",
    unknown = "cannot tell whether Known Foes is loaded",
  },
  {
    holds = function()
      return InCombatLockdown()
    end,
    refusal = "in combat",
    unknown = "cannot tell whether the Character is in combat",
  },
  {
    holds = function()
      return IsInInstance()
    end,
    refusal = "in an instance",
    unknown = "cannot tell whether the Character is in an instance",
  },
}

---@return string? reason Why a run or measurement must not start or go on.
function host.Refusal()
  for _, guard in ipairs(GUARDS) do
    local holds = host.Ask(guard.holds)
    if holds ~= false then
      return holds == true and guard.refusal or guard.unknown
    end
  end
  return nil
end

---Remembers the UI scale and returns a function that puts it back if it changed.
---Raises an error when the scale cannot be read.
---@return fun() restore
---@return fun() lower Sets the smallest scale.
local function keepScale()
  local saved = {}
  for _, name in ipairs({ "useUiScale", "uiScale" }) do
    saved[name] = C_CVar.GetCVar(name)
  end
  assert(saved.uiScale, "no UI scale")
  local function set(name, value)
    if saved[name] and C_CVar.GetCVar(name) ~= value then
      C_CVar.SetCVar(name, value)
    end
  end
  return function()
    set("uiScale", saved.uiScale)
    set("useUiScale", saved.useUiScale)
  end, function()
    set("useUiScale", "1")
    set("uiScale", tostring(MIN_SCALE))
  end
end

---@return string? build The client's version and build.
function host.ClientBuild()
  local ok, version, build = pcall(GetBuildInfo)
  if ok and not issecretvalue(version) and not issecretvalue(build) then
    return ("%s (%s)"):format(tostring(version), tostring(build))
  end
  return nil
end

---@return KnownFoesSelfTestDB saved The results, new if the saved ones are not understood.
function host.Results()
  local saved = KnownFoesSelfTestDB
  if type(saved) ~= "table" or saved.schema ~= 2 or type(saved.runs) ~= "table" then
    saved = { schema = 2, runs = {} }
    KnownFoesSelfTestDB = saved
  end
  return saved
end

---@return boolean
function host.Running()
  return session ~= nil
end

---@param record SelfTestRun
local function save(record)
  local saved = host.Results()
  table.insert(saved.runs, record)
  while #saved.runs > KEPT do
    table.remove(saved.runs, 1)
  end
end

---@param name string
---@param locale string
---@param result SelfTestResult
---@param detail string?
local function add(name, locale, result, detail)
  local cases = running().record.cases
  cases[#cases + 1] = { name = name, locale = locale, result = result, detail = detail }
end

---Collects Lua errors, passing each on to the handler that was there.
---@return fun()? restore Nil when the client keeps its handler.
local function captureErrors()
  local ok, restore = pcall(function()
    local previous = geterrorhandler()
    local function capture(message, ...)
      if session then
        session.errors[#session.errors + 1] = tostring(message)
      end
      return previous(message, ...)
    end
    seterrorhandler(capture)
    if geterrorhandler() ~= capture then
      return nil
    end
    return function()
      seterrorhandler(previous)
    end
  end)
  return ok and restore or nil
end

---Reports the errors collected since the surface opened.
---@param name string
---@param locale string
---@param always boolean Whether to report that there were none.
local function reportErrors(name, locale, always)
  if #running().errors > 0 then
    add(name, locale, "fail", table.concat(running().errors, "; "))
  elseif always and running().restoreErrors then
    add(name, locale, "pass")
  elseif always then
    add(name, locale, "skipped", "the client's error handler cannot be replaced")
  end
  running().errors = {}
end

---@param surface string
---@param locale string
local function shoot(surface, locale)
  local shot = {
    surface = surface,
    locale = locale,
    taken = date(STAMP) --[[@as string]],
  }
  running().shot = shot
  table.insert(running().record.shots, shot)
  Screenshot()
end

---@param name string
---@param locale string
local function reportShot(name, locale)
  local shot = running().shot
  running().shot = nil
  if not shot or shot.failed then
    add(name, locale, "fail", "the client took no screenshot")
  elseif not shot.saved then
    add(name, locale, "skipped", "the client did not confirm the screenshot")
  else
    add(name, locale, "pass")
  end
end

---Adds a step that creates the copy the surface steps use.
---@param steps SelfTestStep[]
---@param locale string
local function addCopy(steps, locale)
  steps[#steps + 1] = function()
    if running().copy then
      host.CloseCopy(running().copy)
      running().copy = nil
    end
    local ok, copy = pcall(host.SurfaceCopy, locale)
    if ok then
      running().copy = copy
    else
      add("surfaces", locale, "fail", tostring(copy))
    end
  end
end

---Adds a step that opens the surface; the next one runs once it is drawn.
---@param steps SelfTestStep[]
---@param surface SelfTestSurface
local function addOpen(steps, surface)
  steps[#steps + 1] = function()
    running().errors = {}
    if not running().copy then
      return
    end
    local ok, problem = pcall(surface.open, running().copy)
    if not ok then
      running().errors[#running().errors + 1] = tostring(problem)
    end
    return SETTLE
  end
end

---Runs `look` on the surface if it is on screen, and says so if it is not.
---@param surface SelfTestSurface
---@param locale string
---@param suffix string
---@param look fun(roots: Frame[], holder: Frame)
local function inspect(surface, locale, suffix, look)
  if not running().copy then
    return
  end
  local shown, roots, holder = host.OnScreen(running().copy, surface)
  if shown then
    look(roots, holder --[[@as Frame]])
  else
    add(surface.name .. ": on screen" .. suffix, locale, "fail", "the surface did not appear")
  end
end

---@param steps SelfTestStep[]
---@param surface SelfTestSurface
---@param locale string
local function addSurface(steps, surface, locale)
  local name = surface.name .. ": "
  addOpen(steps, surface)
  steps[#steps + 1] = function()
    local photographed = false
    inspect(surface, locale, "", function(roots, holder)
      add(name .. "on screen", locale, "pass")
      local ns = running().copy.ns
      add(name .. "truncated text", locale, host.Checks.Truncated(roots))
      add(name .. "overlapping regions", locale, host.Checks.Overlaps(roots))
      add(name .. "other locale", locale, host.Checks.WrongLocale(roots, ns.locales, locale))
      if surface.escape then
        add(name .. "closes with Escape", locale, host.Checks.Escape(holder))
      end
      if surface.tooltip then
        add(name .. "row tooltip", locale, host.Checks.Tooltip(roots, surface.tooltip))
      end
      shoot(surface.name, locale)
      photographed = true
    end)
    return photographed and SHOOT or nil
  end
  steps[#steps + 1] = function()
    if running().shot then
      reportShot(name .. "screenshot", locale)
    end
    reportErrors(name .. "Lua errors", locale, true)
  end
end

---Restarts the alert and follows its animation to the end.
---@param steps SelfTestStep[]
---@param locale string
local function addAnimation(steps, locale)
  local watch
  steps[#steps + 1] = function()
    if not watch then
      if not running().copy then
        return
      end
      host.ShowAlert(running().copy)
      local shown, _, holder = host.OnScreen(running().copy, { name = "alert", expect = "ALERT_TITLE" } --[[@as any]])
      if not shown then
        add("alert: animation runs in order", locale, "fail", "the alert did not appear")
        return
      end
      watch = host.Animation.Watch(holder)
    end
    local delay, results = host.Animation.Look(watch)
    if delay then
      return delay, true
    end
    for _, found in ipairs(results) do
      add("alert: " .. found.name, locale, found.result, found.detail)
    end
    reportErrors("alert: Lua errors during the animation", locale, false)
  end
end

---The first surface once more at the smallest UI scale, photographed to judge
---the client's chrome by eye. It does not depend on the locale, so one is
---enough.
---@param steps SelfTestStep[]
---@param lower fun()
local function addSmallestScale(steps, lower)
  local locale, surface = LOCALES[1], host.Surfaces[1]
  local name = surface.name .. ": "
  local suffix = " at minimum UI scale"
  steps[#steps + 1] = function()
    lower()
    return SETTLE
  end
  addCopy(steps, locale)
  addOpen(steps, surface)
  steps[#steps + 1] = function()
    local photographed = false
    inspect(surface, locale, suffix, function()
      local scale = UIParent:GetScale()
      if math.abs(scale - MIN_SCALE) > 0.005 then
        add(name .. "screenshot" .. suffix, locale, "skipped", ("the client shows scale %.2f"):format(scale))
        return
      end
      shoot(surface.name .. suffix, locale)
      photographed = true
    end)
    return photographed and SHOOT or nil
  end
  steps[#steps + 1] = function()
    if running().shot then
      reportShot(name .. "screenshot" .. suffix, locale)
    end
    reportErrors(name .. "Lua errors" .. suffix, locale, false)
  end
end

---@param lower fun()
---@return SelfTestStep[]
local function plan(lower)
  local steps = {}
  for _, locale in ipairs(LOCALES) do
    steps[#steps + 1] = function()
      local passed, problem = pcall(host.Loop, locale)
      add(host.LoopName, locale, passed and "pass" or "fail", not passed and tostring(problem) or nil)
      reportErrors(host.LoopName .. ": Lua errors", locale, false)
    end
    addCopy(steps, locale)
    for _, surface in ipairs(host.Surfaces) do
      addSurface(steps, surface, locale)
      if surface.name == "alert" then
        addAnimation(steps, locale)
      end
    end
    steps[#steps + 1] = function()
      if running().copy then
        add("atlases: none fell back", locale, host.Checks.Atlases(running().copy.ns.UI.MissingAtlases))
      end
    end
  end
  steps[#steps + 1] = function()
    for _, found in ipairs(host.Probes.Run()) do
      add(found.name, "-", found.result, found.detail)
    end
  end
  addSmallestScale(steps, lower)
  return steps
end

---@param record SelfTestRun
---@return string
local function summary(record)
  if record.refused then
    return "refused: " .. record.refused
  end
  local count = { pass = 0, fail = 0, skipped = 0 }
  for _, case in ipairs(record.cases) do
    count[case.result] = count[case.result] + 1
  end
  local text = ("%d passed, %d failed, %d skipped. /reload to save the results."):format(
    count.pass,
    count.fail,
    count.skipped
  )
  if record.interrupted then
    text = ("stopped: %s. %s"):format(record.interrupted, text)
  end
  if record.restoreError then
    text = text .. " The UI scale was not restored: check it in Settings."
  end
  return text
end

---Ends the run: clears the screen, puts back what it changed and reports.
---@param interrupted string? Why it stops before the last step.
local function finish(interrupted)
  local current = assert(session)
  session = nil
  events:UnregisterAllEvents()
  if current.copy then
    pcall(host.CloseCopy, current.copy)
  end
  local restored, problem = pcall(current.restoreScale)
  if not restored then
    current.record.restoreError = tostring(problem)
  end
  if current.restoreErrors then
    pcall(current.restoreErrors)
  end
  current.record.interrupted = interrupted
  current.record.finished = not interrupted or nil
  print(PREFIX .. summary(current.record))
end

---Runs steps until one asks to wait.
---@param current SelfTestSession The run the call belongs to.
local function advance(current)
  while session == current do
    local reason = host.Refusal()
    if reason then
      finish(reason)
      return
    end
    local step = current.steps[current.next]
    if not step then
      finish()
      return
    end
    local ok, delay, again = pcall(step)
    if not ok then
      add("self-test step " .. current.next, "-", "fail", tostring(delay))
      delay, again = nil, nil
    end
    if not again then
      current.next = current.next + 1
    end
    if delay then
      C_Timer.After(delay, function()
        advance(current)
      end)
      return
    end
  end
end

-- Registered only while a run is in progress.
local EVENTS = {
  PLAYER_REGEN_DISABLED = function()
    -- Fires before combat locks anything, so everything can still be put back.
    finish("in combat")
  end,
  PLAYER_LOGOUT = function()
    finish("logout or reload")
  end,
  PLAYER_ENTERING_WORLD = function()
    local reason = host.Refusal()
    if reason then
      finish(reason)
    end
  end,
  SCREENSHOT_SUCCEEDED = function()
    local shot = running().shot
    if shot then
      shot.saved = date(STAMP) --[[@as string]]
    end
  end,
  SCREENSHOT_FAILED = function()
    local shot = running().shot
    if shot then
      shot.failed = true
    end
  end,
}

events:SetScript("OnEvent", function(_, event)
  if session then
    EVENTS[event]()
  end
end)

---Starts a run, or records why it cannot start.
---@param record SelfTestRun
local function start(record)
  record.refused = host.Refusal()
  if record.refused then
    return
  end
  local readable, restore, lower = pcall(keepScale)
  if not readable then
    record.refused = "cannot read the UI scale"
    return
  end
  record.cases, record.shots = {}, {}
  session = { record = record, steps = plan(lower), next = 1, restoreScale = restore, errors = {} }
  session.restoreErrors = captureErrors()
  for event in pairs(EVENTS) do
    events:RegisterEvent(event)
  end
end

---Runs only the client capability probes without screenshots or UI scale changes.
local function runProbes()
  ---@type SelfTestRun
  local record = {
    startedAt = time(),
    build = host.build,
    client = host.ClientBuild(),
    clientLocale = host.Ask(GetLocale),
  }
  record.refused = host.Refusal()
  if not record.refused then
    record.cases, record.shots = {}, {}
    for _, found in ipairs(host.Probes.Run()) do
      record.cases[#record.cases + 1] = {
        name = found.name,
        locale = "-",
        result = found.result,
        detail = found.detail,
      }
      if found.result ~= "pass" then
        print(PREFIX .. found.name .. ": " .. (found.detail or found.result))
      end
    end
    record.finished = true
  end
  save(record)
  print(PREFIX .. summary(record))
end

SLASH_KNOWNFOESSELFTEST1 = "/kfselftest"
SlashCmdList.KNOWNFOESSELFTEST = function(message)
  if message:match("^%s*perf%s*$") then
    host.Measure()
    return
  end
  if message:match("^%s*probe%s*$") then
    if session then
      print(PREFIX .. "already running.")
      return
    end
    runProbes()
    return
  end
  if session then
    print(PREFIX .. "already running.")
    return
  end
  -- A run replaces the copy's saved data, which a measurement is using.
  if host.Measuring() then
    print(PREFIX .. "a measurement is waiting: log out to the character screen and log back in.")
    return
  end
  ---@type SelfTestRun
  local record = {
    startedAt = time(),
    build = host.build,
    client = host.ClientBuild(),
    clientLocale = host.Ask(GetLocale),
  }
  start(record)
  -- Saved from the start, so a run cut short still leaves what it found.
  save(record)
  if session then
    print(PREFIX .. "running for about a minute. Leave the screen alone.")
    advance(session)
  else
    print(PREFIX .. summary(record))
  end
end
