-- Writes a Markdown report and an HTML contact sheet from the self-test's saved
-- results: its runs and its performance measurements. Used by scripts/selftest-report.sh, and testable under busted.
--
-- Command line; both exit 1 when no file holds a run or a measurement:
--   lua scripts/selftest-report.lua <saved-variables-file>...   prints the report
--   lua scripts/selftest-report.lua sheet <page> <screenshot-list> <mockup-name|->
--     <saved-variables-file>...   writes the contact sheet, if any run took screenshots, and
--     prints the names of the screenshots it shows

-- `loadstring`, `setfenv`, `os` and `io` are standard Lua 5.1 but absent from or
-- restricted in the client, so the WoW annotations lack some.

local report = {}

-- Encounters the product keeps at most.
local CAP = 2000

-- The performance budgets with a history at the cap. `own` metrics are judged
-- on the capped login alone; the others on what it adds to the empty one.
local METRICS = {
  { name = "Load, ms", key = "loadMs", budget = 30, format = "%.2f" },
  { name = "Memory, KB", key = "memoryKB", budget = 7168, format = "%.0f" },
  { name = "Idle CPU, ms", key = "recentMs", budget = 0, format = "%g", own = true },
}

local MEASURED = "Load and memory are the capped login less the empty one, so they leave out what the addon "
  .. "uses with no history. Idle CPU is the capped login's own. The copy receives no client events, "
  .. "so it covers only the copy's timers and frame scripts."

---The entries one list holds in a SavedVariables file. The file is Lua, so it
---runs with no globals: it can only assign values.
---@param source string
---@param list "runs"|"measurements"
---@return table[] entries
local function entriesIn(source, list)
  assert(source:sub(1, 1) ~= "\27", "compiled code is not a SavedVariables file")
  ---@diagnostic disable-next-line: undefined-global
  local chunk = assert(loadstring(source, "saved variables"))
  local globals = {}
  ---@diagnostic disable-next-line: undefined-global
  setfenv(chunk, globals)
  chunk()
  local saved = globals.KnownFoesSelfTestDB
  return type(saved) == "table" and type(saved[list]) == "table" and saved[list] or {}
end

---@param sources string[]
---@param list "runs"|"measurements"
---@return table[] entries Those of every file, oldest first.
local function collect(sources, list)
  local entries = {}
  for _, source in ipairs(sources) do
    for _, entry in ipairs(entriesIn(source, list)) do
      entries[#entries + 1] = entry
    end
  end
  table.sort(entries, function(a, b)
    return a.startedAt < b.startedAt
  end)
  return entries
end

---The runs saved in every file, oldest first.
---@param sources string[] SavedVariables files' contents.
---@return SelfTestRun[]
function report.Runs(sources)
  return collect(sources, "runs")
end

---The performance measurements saved in every file, oldest first.
---@param sources string[] SavedVariables files' contents.
---@return SelfTestMeasurement[]
function report.Measurements(sources)
  return collect(sources, "measurements")
end

---@param value any
---@return string line The value on one line, safe inside a table cell.
local function line(value)
  return (tostring(value or ""):gsub("[\r\n]+", " "):gsub("|", "\\|"))
end

---@param run SelfTestRun
---@return string? reason Why the run did not reach its last step.
local function stoppedEarly(run)
  if run.refused or run.finished then
    return nil
  end
  return run.interrupted or "the run never ended"
end

---A skipped check does not fail a run: it is counted and listed.
---@param run SelfTestRun
---@return "PASS"|"FAIL"|"REFUSED"
local function verdict(run)
  if run.refused then
    return "REFUSED"
  end
  local cases = run.cases or {}
  if stoppedEarly(run) or run.restoreError or #cases == 0 then
    return "FAIL"
  end
  for _, case in ipairs(cases) do
    if case.result ~= "pass" and case.result ~= "skipped" then
      return "FAIL"
    end
  end
  return "PASS"
end

---@param startedAt integer
---@return string
local function timestamp(startedAt)
  ---@diagnostic disable-next-line: undefined-global
  return os.date("!%Y-%m-%d %H:%M:%S UTC", startedAt) --[[@as string]]
end

---@param run SelfTestRun
---@return string
local function heading(run)
  return ("%s: %s"):format(timestamp(run.startedAt), verdict(run))
end

---@param metric table One of `METRICS`.
---@param value any
---@return string
local function number(metric, value)
  return type(value) == "number" and metric.format:format(value) or "-"
end

---@param measurement SelfTestMeasurement With both samples.
---@param metric table One of `METRICS`.
---@return string row
---@return "pass"|"fail"|"not measured" result
local function judge(measurement, metric)
  local empty, cap = measurement.empty[metric.key], measurement.cap[metric.key]
  local judged, added = cap, nil
  if not metric.own then
    added = type(empty) == "number" and type(cap) == "number" and cap - empty or nil
    judged = added
  end
  local result = "not measured"
  -- With the profiler off, its zero means nothing.
  local read = type(judged) == "number" and (not metric.own or measurement.cap.profiling == true)
  if read and measurement.cap.encounters == CAP then
    result = judged <= metric.budget and "pass" or "fail"
  end
  local cells = { metric.name, number(metric, empty), number(metric, cap), number(metric, added) }
  return ("| %s | %d | %s |"):format(table.concat(cells, " | "), metric.budget, result), result
end

---A failed metric fails the measurement; one not judged leaves it incomplete.
---@param measurement SelfTestMeasurement
---@return string[] lines
local function measurementSection(measurement)
  local body, verdicts = {}, {}
  if measurement.interrupted or not (measurement.empty and measurement.cap) then
    verdicts["not measured"] = true
    body[#body + 1] = "- Incomplete: " .. line(measurement.interrupted or "waiting for a login")
    body[#body + 1] = ""
  else
    if measurement.cap.encounters ~= CAP then
      local held = line(measurement.cap.encounters)
      body[#body + 1] = ("- Not judged: the capped login held %s Encounters, not %d"):format(held, CAP)
    end
    body[#body + 1] = ""
    body[#body + 1] = "| Metric | Empty history | Capped history | Difference | Budget | Result |"
    body[#body + 1] = "| --- | --- | --- | --- | --- | --- |"
    for _, metric in ipairs(METRICS) do
      local row, result = judge(measurement, metric)
      body[#body + 1] = row
      verdicts[result] = true
    end
    body[#body + 1] = ""
    body[#body + 1] = MEASURED
    body[#body + 1] = ""
  end
  local overall = verdicts.fail and "FAIL" or verdicts["not measured"] and "INCOMPLETE" or "PASS"
  local lines = {
    ("## Performance, %s: %s"):format(timestamp(measurement.startedAt), overall),
    "",
    "- Build: " .. line(measurement.build),
    "- Client: " .. line(measurement.client or "unknown"),
  }
  for _, text in ipairs(body) do
    lines[#lines + 1] = text
  end
  return lines
end

---@param runs SelfTestRun[] Oldest first.
---@param measurements SelfTestMeasurement[]? Oldest first.
---@return string markdown Measurements, then runs, each newest first.
function report.Markdown(runs, measurements)
  local out = { "# Self-test report", "" }
  local function add(text)
    out[#out + 1] = text
  end
  for i = #(measurements or {}), 1, -1 do
    for _, text in
      ipairs(measurementSection((measurements --[[@as SelfTestMeasurement[] ]])[i]))
    do
      add(text)
    end
  end
  for i = #runs, 1, -1 do
    local run = runs[i]
    add("## " .. heading(run))
    add("")
    add("- Build: " .. line(run.build))
    add(("- Client: %s, %s"):format(line(run.client or "unknown"), line(run.clientLocale or "unknown")))
    if run.refused then
      add("- Refused: " .. line(run.refused))
    end
    if stoppedEarly(run) then
      add("- Stopped early: " .. line(stoppedEarly(run)))
    end
    if run.restoreError then
      add("- UI scale not restored: " .. line(run.restoreError))
    end
    local skipped = 0
    for _, case in ipairs(run.cases or {}) do
      skipped = skipped + (case.result == "skipped" and 1 or 0)
    end
    if skipped > 0 then
      add("- Skipped checks: " .. skipped)
    end
    add("")
    if run.cases and #run.cases > 0 then
      add("| Case | Locale | Result | Detail |")
      add("| --- | --- | --- | --- |")
      for _, case in ipairs(run.cases) do
        add(("| %s | %s | %s | %s |"):format(line(case.name), line(case.locale), line(case.result), line(case.detail)))
      end
      add("")
    end
  end
  return table.concat(out, "\n")
end

---@param value any
---@return string html The value as text or inside a quoted attribute.
local function escape(value)
  local entities = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;" }
  return (tostring(value or ""):gsub('[&<>"]', entities))
end

---The screenshot taken for a shot. The client names each file after the local
---time at which it writes it.
---@param shot SelfTestShot
---@param files table<string, string> File names by that time.
---@return string?
local function fileOf(shot, files)
  return files[shot.saved or ""] or files[shot.taken or ""]
end

---A page showing the screenshots of the newest run that took any, by surface and
---locale, with that run's failed and skipped checks and, if given, a mockup to
---compare against. It refers only to files beside it: `screenshots/` and the
---mockup.
---@param runs SelfTestRun[] Oldest first.
---@param names string[] The files in the client's screenshot folder.
---@param mockup string? The mockup's file name.
---@return string? html Nil when no run took a screenshot.
---@return string[]? used The screenshots the page shows.
function report.ContactSheet(runs, names, mockup)
  local run
  for _, candidate in ipairs(runs) do
    if candidate.shots and #candidate.shots > 0 then
      run = candidate
    end
  end
  if not run then
    return nil
  end
  local files = {}
  for _, name in ipairs(names) do
    local stamp = name:match("^WoWScrnShot_(%d+_%d+)%.%a+$")
    if stamp then
      files[stamp] = name
    end
  end

  local surfaces, shots = {}, {}
  for _, shot in ipairs(run.shots) do
    local surface = tostring(shot.surface)
    if not shots[surface] then
      shots[surface] = {}
      surfaces[#surfaces + 1] = surface
    end
    table.insert(shots[surface], shot)
  end

  local out, used = {}, {}
  local function add(text)
    out[#out + 1] = text
  end
  add('<!doctype html>\n<html lang="en">\n<head>\n<meta charset="utf-8">\n<title>Self-test contact sheet</title>')
  add("<style>body{font:14px/1.5 system-ui,sans-serif;margin:16px;background:#1b1e23;color:#ecedef}")
  add("figure{display:inline-block;margin:0 12px 12px 0;vertical-align:top;max-width:48%}img{max-width:100%}")
  add("iframe{width:100%;height:80vh;border:1px solid #4a525d}</style>\n</head>\n<body>")
  add("<h1>" .. escape(heading(run)) .. "</h1>")
  add(("<p>Build %s, client %s.</p>\n<ul>"):format(escape(run.build), escape(run.client or "unknown")))
  for _, case in ipairs(run.cases or {}) do
    if case.result ~= "pass" then
      local text = ("%s [%s]: %s, %s"):format(
        tostring(case.name),
        tostring(case.locale),
        tostring(case.result),
        tostring(case.detail or "")
      )
      add("<li>" .. escape(text) .. "</li>")
    end
  end
  add("</ul>")
  for _, surface in ipairs(surfaces) do
    add("<h2>" .. escape(surface) .. "</h2>")
    for _, shot in ipairs(shots[surface]) do
      local locale, name = escape(shot.locale), fileOf(shot, files)
      if name then
        used[#used + 1] = name
        local source = "screenshots/" .. name
        add(
          ('<figure><a href="%s"><img src="%s" alt="%s, %s"></a><figcaption>%s</figcaption></figure>'):format(
            source,
            source,
            escape(surface),
            locale,
            locale
          )
        )
      else
        add(("<p>%s: screenshot not found</p>"):format(locale))
      end
    end
  end
  if mockup then
    add(('<h2>Approved mockup</h2>\n<iframe src="%s" title="Approved mockup"></iframe>'):format(escape(mockup)))
  end
  add("</body>\n</html>")
  return table.concat(out, "\n"), used
end

---@param path string
---@return string
local function readFile(path)
  ---@diagnostic disable-next-line: undefined-global
  local file = assert(io.open(path, "rb"))
  local text = file:read("*a")
  file:close()
  return text
end

local first = ...
-- Required as a module, the only argument is the module's name.
if first and first ~= "scripts.selftest-report" then
  local arguments = { ... }
  -- `sheet <page> <screenshot-list> <mockup-name|-> <saved-variables-file>...`
  local sheet = first == "sheet"
  local sources = {}
  for i = sheet and 5 or 1, #arguments do
    sources[#sources + 1] = readFile(arguments[i])
  end
  local runs, measurements = report.Runs(sources), report.Measurements(sources)
  if #runs == 0 and #measurements == 0 then
    ---@diagnostic disable-next-line: undefined-global
    io.stderr:write("no self-test result found: run /kfselftest, then /reload or log out\n")
    ---@diagnostic disable-next-line: undefined-global
    os.exit(1)
  end
  if sheet then
    local names = {}
    for name in readFile(arguments[3]):gmatch("[^\n]+") do
      names[#names + 1] = name
    end
    local html, used = report.ContactSheet(runs, names, arguments[4] ~= "-" and arguments[4] or nil)
    if html then
      ---@diagnostic disable-next-line: undefined-global
      local file = assert(io.open(arguments[2], "wb"))
      file:write(html)
      file:close()
      for _, name in
        ipairs(used --[[@as string[] ]])
      do
        print(name)
      end
    end
  else
    print(report.Markdown(runs, measurements))
  end
end

return report
