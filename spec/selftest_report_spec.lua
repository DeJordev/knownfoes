-- `require` is standard Lua 5.1 but absent from the client.
---@diagnostic disable-next-line: undefined-global
local report = require("scripts.selftest-report")

---A SavedVariables file as the client writes it, holding the given runs.
---@param runs string Lua source of the `runs` entries.
---@return string
local function savedFile(runs)
  return ([[

KnownFoesDB = {
["schema"] = 1,
}
KnownFoesSelfTestDB = {
["schema"] = 1,
["runs"] = {
%s
},
}
]]):format(runs)
end

local PASSED = [[
{
  startedAt = 1800000000, build = "abc1234", client = "1.60.1 (71139)", clientLocale = "enUS", finished = true,
  cases = {
    { name = "loop", locale = "enUS", result = "pass" },
    { name = "loop", locale = "esES", result = "pass" },
  },
},]]
local FAILED = [[
{
  startedAt = 1800000100, build = "abc1234-dirty", client = "1.60.1 (71139)", clientLocale = "esES",
  restoreError = "blocked",
  cases = {
    { name = "loop", locale = "enUS", result = "fail", detail = "Run.lua:3: a | b\nsecond line" },
  },
},]]
local REFUSED = [[
{ startedAt = 1800000200, build = "abc1234", clientLocale = "enUS", refused = "in combat" },]]

describe("self-test report", function()
  it("reads the runs of every account, oldest first", function()
    local runs = report.Runs({ savedFile(REFUSED), savedFile(PASSED) })

    assert.same({ 1800000000, 1800000200 }, { runs[1].startedAt, runs[2].startedAt })
  end)

  it("finds no run in a file without results", function()
    assert.same({}, report.Runs({ "KnownFoesDB = nil", "", 'KnownFoesSelfTestDB = "junk"' }))
  end)

  it("rejects a file that is not a SavedVariables file", function()
    assert.has_error(function()
      report.Runs({ "not lua at all (" })
    end)
    assert.has_error(function()
      report.Runs({ "\27Lua" })
    end, "compiled code is not a SavedVariables file")
  end)

  it("gives the file no globals to call", function()
    assert.has_error(function()
      report.Runs({ "os.exit(1)" })
    end)
  end)

  it("reports a passed run with its build, client and cases", function()
    local text = report.Markdown(report.Runs({ savedFile(PASSED) }))

    assert.truthy(text:find("# Self-test report", 1, true))
    assert.truthy(text:find("## 2027-01-15 08:00:00 UTC: PASS", 1, true))
    assert.truthy(text:find("- Build: abc1234\n", 1, true))
    assert.truthy(text:find("- Client: 1.60.1 (71139), enUS\n", 1, true))
    assert.truthy(text:find("| loop | enUS | pass |  |\n", 1, true))
    assert.truthy(text:find("| loop | esES | pass |  |\n", 1, true))
  end)

  it("lists the newest run first and says why one failed or was refused", function()
    local text = report.Markdown(report.Runs({ savedFile(FAILED .. REFUSED) }))

    local refused = text:find("## 2027-01-15 08:03:20 UTC: REFUSED", 1, true)
    local failed = text:find("## 2027-01-15 08:01:40 UTC: FAIL", 1, true)
    assert.is_true(refused < failed)
    assert.truthy(text:find("- Refused: in combat\n", 1, true))
    assert.truthy(text:find("- UI scale not restored: blocked\n", 1, true))
    assert.truthy(text:find("| loop | enUS | fail | Run.lua:3: a \\| b second line |\n", 1, true))
  end)

  it("does not pass a run whose UI scale was not restored or that ran no case", function()
    local runs = report.Runs({
      savedFile([[
{ startedAt = 1800000000, finished = true, restoreError = "blocked",
  cases = { { name = "loop", locale = "enUS", result = "pass" } } },
{ startedAt = 1800000100, finished = true, cases = {} },
{ startedAt = 1800000200 },]]),
    })

    local _, fails = report.Markdown(runs):gsub(": FAIL\n", "")
    assert.equal(3, fails)
  end)
end)

local PHOTOGRAPHED = [[
{
  startedAt = 1800000300, build = "abc1234", finished = true,
  cases = {
    { name = "picker: screenshot", locale = "enUS", result = "pass" },
    { name = "picker: borders", locale = "enUS", result = "skipped", detail = "no <scale>" },
  },
  shots = {
    { surface = "picker", locale = "enUS", taken = "011527_080000", saved = "011527_080001" },
    { surface = "picker", locale = "esES", taken = "011527_080005" },
  },
},]]

describe("self-test report of a run with checks", function()
  it("passes with skipped checks, and counts them", function()
    local text = report.Markdown(report.Runs({ savedFile(PHOTOGRAPHED) }))

    assert.truthy(text:find(": PASS\n", 1, true))
    assert.truthy(text:find("- Skipped checks: 1\n", 1, true))
    assert.truthy(text:find("| picker: borders | enUS | skipped | no <scale> |\n", 1, true))
  end)

  it("fails a run with a failed check, or that was cut short", function()
    local runs = report.Runs({
      savedFile([[
{ startedAt = 1800000000, finished = true, cases = { { name = "a", locale = "enUS", result = "fail" } } },
{ startedAt = 1800000100, interrupted = "in combat", cases = { { name = "a", locale = "enUS", result = "pass" } } },
{ startedAt = 1800000200, cases = { { name = "a", locale = "enUS", result = "pass" } } },]]),
    })

    local text = report.Markdown(runs)

    local _, fails = text:gsub(": FAIL\n", "")
    assert.equal(3, fails)
    assert.truthy(text:find("- Stopped early: in combat\n", 1, true))
    assert.truthy(text:find("- Stopped early: the run never ended\n", 1, true))
  end)
end)

describe("self-test contact sheet", function()
  local runs = report.Runs({ savedFile(PHOTOGRAPHED .. REFUSED:gsub("1800000200", "1800000400")) })
  local files = { "WoWScrnShot_011527_080001.jpg", "WoWScrnShot_011527_090000.jpg", "notes.txt" }

  it("shows the newest run's screenshots by surface and locale beside the mockup", function()
    local html, used = report.ContactSheet(runs, files, "mockup.html")
    assert(html, "no page")

    assert.same({ "WoWScrnShot_011527_080001.jpg" }, used)
    assert.truthy(html:find('src="screenshots/WoWScrnShot_011527_080001.jpg"', 1, true))
    assert.truthy(html:find("<h2>picker</h2>", 1, true))
    assert.truthy(html:find("esES: screenshot not found", 1, true))
    assert.truthy(html:find('<iframe src="mockup.html"', 1, true))
    assert.truthy(html:find("no &lt;scale&gt;", 1, true))
    assert.is_nil(html:find("http", 1, true))
  end)

  it("matches the time of the request too, and works without a mockup", function()
    local html, used = report.ContactSheet(runs, { "WoWScrnShot_011527_080000.tga" })
    assert(html, "no page")

    assert.same({ "WoWScrnShot_011527_080000.tga" }, used)
    assert.is_nil(html:find("<iframe", 1, true))
  end)

  it("never links a file whose name the client would not write", function()
    local _, used =
      report.ContactSheet(runs, { 'WoWScrnShot_011527_080000.jpg"><x', "../WoWScrnShot_011527_080000.jpg" })

    assert.same({}, used)
  end)

  it("is nothing when no run took a screenshot", function()
    assert.is_nil(report.ContactSheet(report.Runs({ savedFile(REFUSED) }), files))
  end)
end)

---A SavedVariables file holding the given measurements and no run.
---@param measurements string Lua source of the entries.
---@return string
local function measuredFile(measurements)
  return ('KnownFoesSelfTestDB = { ["schema"] = 2, ["runs"] = {}, ["measurements"] = { %s } }'):format(measurements)
end

---@param cap string Fields that replace the capped sample's.
---@return string text The report of one whole measurement.
local function measuredReport(cap)
  local source = [[
{
  startedAt = 1800000000, build = "abc1234", client = "1.60.1 (71139)",
  empty = { encounters = 0, loadMs = 0.5, memoryKB = 150, recentMs = 0.003, profiling = true },
  cap = { encounters = 2000, loadMs = 24.75, memoryKB = 4800, recentMs = 0, profiling = true, %s },
},]]
  return report.Markdown({}, report.Measurements({ measuredFile(source:format(cap)) }))
end

local function has(text, line)
  assert(text:find(line .. "\n", 1, true), "no line: " .. line .. "\n" .. text)
end

describe("self-test report of a measurement", function()
  it("shows the capped history less the empty one against each budget", function()
    local text = measuredReport("")

    has(text, "## Performance, 2027-01-15 08:00:00 UTC: PASS")
    has(text, "- Build: abc1234")
    has(text, "- Client: 1.60.1 (71139)")
    has(text, "| Load, ms | 0.50 | 24.75 | 24.25 | 30 | pass |")
    has(text, "| Memory, KB | 150 | 4800 | 4650 | 7168 | pass |")
    has(text, "| Idle CPU, ms | 0.003 | 0 | - | 0 | pass |")
    assert.truthy(text:find("receives no client events", 1, true))
  end)

  it("passes a value at its budget and fails one above it", function()
    local text = measuredReport("loadMs = 30.5, memoryKB = 7318, recentMs = 0.001")

    has(text, "| Load, ms | 0.50 | 30.50 | 30.00 | 30 | pass |")
    has(text, "| Memory, KB | 150 | 7318 | 7168 | 7168 | pass |")
    has(text, "| Idle CPU, ms | 0.003 | 0.001 | - | 0 | fail |")
    has(text, "## Performance, 2027-01-15 08:00:00 UTC: FAIL")
    has(measuredReport("loadMs = 30.51"), "| Load, ms | 0.50 | 30.51 | 30.01 | 30 | fail |")
    has(measuredReport("memoryKB = 7319"), "| Memory, KB | 150 | 7319 | 7169 | 7168 | fail |")
  end)

  it("does not judge what was not read", function()
    local text = measuredReport("loadMs = false, profiling = false")

    has(text, "| Load, ms | 0.50 | - | - | 30 | not measured |")
    has(text, "| Idle CPU, ms | 0.003 | 0 | - | 0 | not measured |")
    has(text, "## Performance, 2027-01-15 08:00:00 UTC: INCOMPLETE")
  end)

  it("judges nothing when the capped login did not hold the whole history", function()
    local text = measuredReport("encounters = 12")

    has(text, "- Not judged: the capped login held 12 Encounters, not 2000")
    has(text, "| Memory, KB | 150 | 4800 | 4650 | 7168 | not measured |")
    has(text, "## Performance, 2027-01-15 08:00:00 UTC: INCOMPLETE")
  end)

  it("says why a measurement has no result, newest first", function()
    local measurements = report.Measurements({
      measuredFile('{ startedAt = 1800000000, build = "a", interrupted = "in combat" }'),
      measuredFile('{ startedAt = 1800000100, build = "b" }'),
    })

    local text = report.Markdown({}, measurements)

    has(text, "- Incomplete: waiting for a login")
    has(text, "- Incomplete: in combat")
    assert.is_true(text:find("08:01:40 UTC: INCOMPLETE", 1, true) < text:find("08:00:00 UTC: INCOMPLETE", 1, true))
    assert.is_nil(text:find("| Metric", 1, true))
  end)

  it("finds no measurement in a file without one", function()
    assert.same({}, report.Measurements({ savedFile(PASSED), "KnownFoesDB = nil" }))
    assert.is_nil(report.Markdown(report.Runs({ savedFile(PASSED) }), {}):find("Performance", 1, true))
  end)
end)
