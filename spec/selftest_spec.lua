-- The self-test addon, generated from the product and run against the simulated
-- client. This shows the harness works, not how the real client behaves.

-- Each spec replaces some of the harness's fake client calls.
---@diagnostic disable: duplicate-set-field

-- `require`, `loadfile` are standard Lua 5.1 but absent from or restricted in
-- the client.
---@diagnostic disable-next-line: undefined-global
local harness = require("spec.support.selftest")
---@diagnostic disable-next-line: undefined-global
local support = require("spec.support.addon")

local install, registrations = harness.install, harness.registrations

-- The picker's hint, a text the copy creates itself.
local HINT = {
  enUS = "Enemy players seen in the last minute. Pick your killer to record the death, or dismiss to record nothing.",
  esES = "Jugadores enemigos vistos en el último minuto. Elige a quien te mató para registrar la muerte, "
    .. "o descarta para no registrar nada.",
}

local SURFACES = {
  "history list",
  "history detail",
  "history detail, note",
  "history list, note",
  "history detail, muted",
  "history detail, confirming",
  "settings",
  "settings, confirming",
  "alert",
  "alert, Nemesis",
  "alert, group",
  "alert, group, Nemesis",
  "alert, kills",
  "alert, sample",
  "alert, unlocked",
  "picker",
}

---@return table<string, table> cases By "name [locale]".
local function byName(run)
  local cases = {}
  for _, case in ipairs(run.cases) do
    local key = ("%s [%s]"):format(case.name, case.locale)
    assert(not cases[key], "two cases named " .. key)
    cases[key] = case
  end
  return cases
end

---@return string[] names Cases with the result, as "name [locale]", sorted.
local function withResult(run, result)
  local names = {}
  for key, case in pairs(byName(run)) do
    if case.result == result then
      names[#names + 1] = key
    end
  end
  table.sort(names)
  return names
end

---Makes every font string showing `text` report that it is cut.
local function cut(session, text)
  local create = session.env.CreateFrame
  session.env.CreateFrame = function(...)
    local frame = create(...)
    local fontString = frame.CreateFontString
    frame.CreateFontString = function(...)
      local region = fontString(...)
      region.IsTruncated = function(self)
        return self.text == text
      end
      return region
    end
    return frame
  end
end

describe("self-test run", function()
  it("plays sighting, death, Encounter and alert in enUS and esES", function()
    local session = install()

    local run = session.run()

    local cases = byName(run)
    for _, locale in ipairs({ "enUS", "esES" }) do
      assert.equal("pass", cases["sighting, death, Encounter and alert [" .. locale .. "]"].result)
    end
    assert.is_nil(run.refused)
    assert.is_true(run.finished)
    assert.equal("abc1234", run.build)
    assert.equal("1.60.1 (71139)", run.client)
    assert.equal("enUS", run.clientLocale)
  end)

  it("looks at every surface in both locales and photographs each", function()
    local session = install()

    local run = session.run()

    assert.same({}, withResult(run, "fail"))
    local cases = byName(run)
    for _, locale in ipairs({ "enUS", "esES" }) do
      for _, surface in ipairs(SURFACES) do
        for _, check in ipairs({ "on screen", "truncated text", "other locale", "screenshot", "Lua errors" }) do
          local name = ("%s: %s [%s]"):format(surface, check, locale)
          assert.equal("pass", cases[name] and cases[name].result, name)
        end
        -- The simulator computes no layout.
        assert.truthy(cases[("%s: overlapping regions [%s]"):format(surface, locale)])
      end
    end
    -- And one more of the history list at the smallest UI scale.
    assert.equal(2 * #SURFACES + 1, session.shots)
    assert.equal(session.shots, #run.shots)
    assert.truthy(run.shots[1].taken:match("^%d%d%d%d%d%d_%d%d%d%d%d%d$"))
    assert.truthy(run.shots[1].saved)
  end)

  it("photographs the history list at the smallest UI scale and restores it", function()
    local session = install()
    local seen = {}
    local screenshot = session.env.Screenshot
    session.env.Screenshot = function()
      seen[session.cvars.uiScale] = true
      screenshot()
    end

    local run = session.run()

    assert.equal("pass", byName(run)["history list: screenshot at minimum UI scale [enUS]"].result)
    assert.same({ ["0.9"] = true, ["0.64"] = true }, seen)
    assert.equal("0.9", session.cvars.uiScale)
    assert.is_nil(session.cvars.useUiScale)
  end)

  it("skips that screenshot when the client does not apply the smallest scale", function()
    local session = install()
    session.env.UIParent.GetScale = function()
      return 0.9
    end

    local run = session.run()

    assert.equal("skipped", byName(run)["history list: screenshot at minimum UI scale [enUS]"].result)
  end)

  it("checks Escape and the row tooltip of the windows, and that no atlas fell back", function()
    local session = install()

    local run = session.run()

    local cases = byName(run)
    for _, locale in ipairs({ "enUS", "esES" }) do
      for _, surface in ipairs({ "history list", "picker" }) do
        for _, check in ipairs({ "closes with Escape", "row tooltip" }) do
          local name = ("%s: %s [%s]"):format(surface, check, locale)
          assert.equal("pass", cases[name] and cases[name].result, name)
        end
      end
      assert.equal("pass", cases["atlases: none fell back [" .. locale .. "]"].result)
    end
  end)

  it("gives each copy its own window globals when CreateFrame keeps an existing global", function()
    local session = install()
    local create = session.env.CreateFrame
    session.env.CreateFrame = function(kind, name, parent, template)
      local existing = name and rawget(session.env, name) or nil
      local frame = create(kind, name, parent, template)
      if existing then
        session.env[name] = existing
      end
      return frame
    end

    local run = session.run()

    local cases = byName(run)
    assert.equal("pass", cases["history list: closes with Escape [esES]"].result)
    assert.equal("pass", cases["picker: closes with Escape [esES]"].result)
  end)

  it("fails an atlas the client lacks", function()
    local session = install()
    session.client.missingAtlases["Options_List_Hover"] = true

    local run = session.run()

    local cases = byName(run)
    assert.same(
      { "atlases: none fell back [enUS]", "atlases: none fell back [esES]", "capabilities: atlases [-]" },
      withResult(run, "fail")
    )
    assert.equal("missing: Options_List_Hover", cases["atlases: none fell back [enUS]"].detail)
  end)

  it("fails a NineSlice layout the client lacks", function()
    local session = install()
    session.client.missingAtlases["TooltipDefaultDarkLayout"] = true

    local run = session.run()

    assert.equal("missing: TooltipDefaultDarkLayout", byName(run)["atlases: none fell back [enUS]"].detail)
  end)

  it("fails on a text cut on one surface", function()
    local session = install()
    cut(session, HINT.enUS)

    local run = session.run()

    assert.same({ "picker: truncated text [enUS]" }, withResult(run, "fail"))
  end)

  it("fails on an English text in esES", function()
    local session = install()
    local create = session.env.CreateFrame
    session.env.CreateFrame = function(...)
      local frame = create(...)
      local fontString = frame.CreateFontString
      frame.CreateFontString = function(...)
        local region = fontString(...)
        region.GetText = function(self)
          return self.text == HINT.esES and HINT.enUS or self.text
        end
        return region
      end
      return frame
    end

    local run = session.run()

    assert.same({ "picker: other locale [esES]" }, withResult(run, "fail"))
  end)

  it("records the Lua errors the client reports during a surface", function()
    local session = install()
    local screenshot = session.env.Screenshot
    session.env.Screenshot = function()
      if session.shots == 0 then
        session.env.geterrorhandler()("UI/Widgets.lua:1: boom")
      end
      screenshot()
    end
    local before = session.env.geterrorhandler()

    local run = session.run()

    local case = byName(run)["history list: Lua errors [enUS]"]
    assert.equal("fail", case.result)
    assert.truthy(case.detail:find("boom", 1, true))
    assert.equal("UI/Widgets.lua:1: boom", session.unhandled)
    assert.equal(before, session.env.geterrorhandler())
  end)

  it("skips the Lua errors when the error handler cannot be replaced", function()
    local session = install()
    session.env.seterrorhandler = function() end

    local run = session.run()

    assert.equal("skipped", byName(run)["picker: Lua errors [esES]"].result)
  end)

  it("does not call a surface checked when it never appeared", function()
    local session = install()
    session.env.Settings.OpenToCategory = function() end

    local run = session.run()

    local cases = byName(run)
    assert.equal("fail", cases["settings: on screen [enUS]"].result)
    assert.is_nil(cases["settings: truncated text [enUS]"])
    assert.equal("pass", cases["picker: on screen [enUS]"].result)
  end)

  it("reports a screenshot the client could not take", function()
    local session = install()
    session.env.Screenshot = function()
      session.env.C_Timer.After(0, function()
        session.client:fire("SCREENSHOT_FAILED")
      end)
    end

    local run = session.run()

    assert.equal("fail", byName(run)["picker: screenshot [enUS]"].result)
  end)

  it("follows the alert's animation from start to end", function()
    local session = install()

    local run = session.run()

    local cases = byName(run)
    assert.equal("pass", cases["alert: animation runs in order [enUS]"].result)
    -- The simulator moves nothing, as a client that hides animated positions would.
    assert.equal("skipped", cases["alert: animation without a jump [enUS]"].result)
  end)

  it("fails an animation that does not return the alert to its place", function()
    local session = install()
    local create = session.env.CreateFrame
    session.env.CreateFrame = function(...)
      local frame = create(...)
      local group = frame.CreateAnimationGroup
      frame.CreateAnimationGroup = function(...)
        local made = group(...)
        local animation = made.CreateAnimation
        made.CreateAnimation = function(self, kind)
          local one = animation(self, kind)
          if kind == "Translation" then
            one.SetOffset = function(target)
              target.offsetX, target.offsetY = 0, 8
            end
          end
          return one
        end
        return made
      end
      return frame
    end

    local run = session.run()

    assert.equal("fail", byName(run)["alert: animation without a jump [enUS]"].result)
  end)

  it("fails an animation that ends before its time", function()
    local session = install()
    local create = session.env.CreateFrame
    session.env.CreateFrame = function(...)
      local frame = create(...)
      local group = frame.CreateAnimationGroup
      frame.CreateAnimationGroup = function(...)
        local made = group(...)
        made.Play = function(self)
          self.onPlay(self)
          self.endsAt = session.client.now + 1
        end
        return made
      end
      return frame
    end

    local run = session.run()

    local case = byName(run)["alert: animation runs in order [enUS]"]
    assert.equal("fail", case.result)
    assert.truthy(case.detail:find("ended after", 1, true))
  end)

  it("stops and restores everything when combat starts", function()
    local session = install()
    session.load()
    local handler = session.env.geterrorhandler()
    session.client:slash("/kfselftest")
    session.wait(function()
      return session.cvars.uiScale == "0.64"
    end)
    assert.equal("0.64", session.cvars.uiScale)

    session.client:fire("PLAYER_REGEN_DISABLED")

    local run = session.env.KnownFoesSelfTestDB.runs[1]
    assert.equal("in combat", run.interrupted)
    assert.equal("0.9", session.cvars.uiScale)
    assert.equal(handler, session.env.geterrorhandler())
    assert.equal(0, registrations(session))
    assert.same({}, session.client:visibleTexts())
    local cases = #run.cases
    session.wait()
    assert.equal(cases, #run.cases)
  end)

  it("restores the UI scale before a logout or reload", function()
    local session = install()
    session.client:slash("/kfselftest")
    session.wait(function()
      return session.cvars.uiScale == "0.64"
    end)

    session.client:fire("PLAYER_LOGOUT")

    assert.equal("0.9", session.cvars.uiScale)
    assert.truthy(session.env.KnownFoesSelfTestDB.runs[1].interrupted)
  end)

  it("stops when a loading screen takes it into an instance", function()
    local session = install()
    session.client:slash("/kfselftest")
    session.client.inInstance = true

    session.client:fire("PLAYER_ENTERING_WORLD")

    assert.equal("in an instance", session.env.KnownFoesSelfTestDB.runs[1].interrupted)
  end)

  it("keeps one run at a time", function()
    local session = install()
    session.client:slash("/kfselftest")

    session.client:slash("/kfselftest")

    assert.equal(1, #session.env.KnownFoesSelfTestDB.runs)
    assert.truthy(session.client.printed[#session.client.printed]:find("already running", 1, true))
  end)

  it("neither checks nor hides a frame it did not create", function()
    local session = install()
    local other
    session.client:slash("/kfselftest")
    other = session.env.CreateFrame("Frame", nil, session.env.UIParent)
    local text = other:CreateFontString()
    text:SetText("Someone else's")
    text.IsTruncated = function()
      return true
    end

    session.wait()

    assert.same({}, withResult(session.env.KnownFoesSelfTestDB.runs[1], "fail"))
    assert.is_true(other:IsShown())
  end)

  it("leaves nothing of the copy on screen", function()
    local session = install()

    session.run()

    assert.same({}, session.client:visibleTexts())
  end)

  it("creates each locale's own alert", function()
    local session = install()

    session.run()

    local texts = {}
    local function collect(widget)
      texts[widget.text] = true
      for _, child in ipairs(widget.children) do
        collect(child)
      end
    end
    for _, frame in ipairs(session.client.frames) do
      collect(frame)
    end
    local locales = support.load("Locales/Locale.lua", "Locales/enUS.lua", "Locales/esES.lua").locales
    for _, locale in ipairs({ "enUS", "esES" }) do
      assert.is_true(texts[locales[locale].ALERT_TITLE])
    end
  end)

  it("registers no client event, before or after a run", function()
    local session = install()
    session.load()
    assert.equal(0, registrations(session))

    session.run()

    assert.equal(0, registrations(session))
  end)

  it("records a failed step with its reason and still runs the other locale", function()
    local session = install()
    local create = session.env.CreateFrame
    local failures = 1
    session.env.CreateFrame = function(...)
      if failures > 0 then
        failures = failures - 1
        error("boom")
      end
      return create(...)
    end

    local run = session.run()

    local cases = byName(run)
    local failed = cases["sighting, death, Encounter and alert [enUS]"]
    assert.equal("fail", failed.result)
    assert.truthy(failed.detail:find("boom", 1, true))
    assert.equal("pass", cases["sighting, death, Encounter and alert [esES]"].result)
    assert.truthy(session.client.printed[#session.client.printed]:find("1 failed", 1, true))
  end)

  it("fails the case when the alert is filled in but never shown", function()
    local session = install()
    local create = session.env.CreateFrame
    session.env.CreateFrame = function(...)
      local frame = create(...)
      frame.Show = function() end
      return frame
    end

    local run = session.run()

    local cases = byName(run)
    for _, locale in ipairs({ "enUS", "esES" }) do
      local case = cases["sighting, death, Encounter and alert [" .. locale .. "]"]
      assert.equal("fail", case.result)
      assert.truthy(case.detail:find("alert: none on screen", 1, true))
    end
  end)

  it("restores the UI scale it found, also after an error", function()
    local session = install()
    session.env.CreateFrame = function()
      session.cvars.uiScale = "0.64"
      error("boom")
    end

    session.run()

    assert.equal("0.9", session.cvars.uiScale)
  end)

  it("reports a UI scale it could not restore", function()
    local session = install()
    session.env.CreateFrame = function()
      session.cvars.uiScale = "0.64"
      error("boom")
    end
    session.env.C_CVar.SetCVar = function()
      error("blocked")
    end

    local run = session.run()

    assert.truthy(run.restoreError:find("blocked", 1, true))
  end)

  it("keeps the last ten runs", function()
    local session = install()
    for _ = 1, 12 do
      session.client.now = session.client.now + 1
      session.client.inCombat = true
      session.run()
    end

    local runs = session.env.KnownFoesSelfTestDB.runs
    assert.equal(10, #runs)
    assert.equal(session.client.now, runs[10].startedAt)
  end)

  it("starts over when its saved results are not understood", function()
    local session = install()
    session.env.KnownFoesSelfTestDB = "junk"

    local run = session.run()

    assert.same({ run }, session.env.KnownFoesSelfTestDB["runs"])
  end)
end)

describe("self-test guards", function()
  ---@param prepare fun(session: table)
  ---@param reason string
  local function refuses(prepare, reason)
    local session = install()
    prepare(session)
    local history = { "untouched" }
    session.env.KnownFoesDB = history
    local frames = #session.client.frames

    local run = session.run()

    assert.equal(reason, run.refused)
    assert.is_nil(run.cases)
    assert.equal(history, session.env.KnownFoesDB)
    assert.equal(frames, #session.client.frames)
    assert.truthy(session.client.printed[#session.client.printed]:find(reason, 1, true))
  end

  it("refuse while the real addon is loaded", function()
    refuses(function(session)
      session.realLoaded = true
    end, "Known Foes is loaded: disable it and /reload")
  end)

  it("refuse in combat", function()
    refuses(function(session)
      session.client.inCombat = true
    end, "in combat")
  end)

  it("refuse in an instance", function()
    refuses(function(session)
      session.client.inInstance = true
    end, "in an instance")
  end)

  it("refuse when the client keeps an answer secret", function()
    refuses(function(session)
      session.client:makeSecret("InCombatLockdown")
    end, "cannot tell whether the Character is in combat")
  end)

  it("refuse when a check fails", function()
    refuses(function(session)
      session.env.C_AddOns = {}
    end, "cannot tell whether Known Foes is loaded")
  end)

  it("refuse when the UI scale cannot be read", function()
    refuses(function(session)
      session.env.C_CVar = {}
    end, "cannot read the UI scale")
  end)
end)

describe("self-test beside the real addon", function()
  it("gives the real addon's saved data back after the client loads its own", function()
    local history, prefs = { "real history" }, { "real preferences" }
    local session = install({ KnownFoesDB = history, KnownFoesCharDB = prefs })
    session.env.KnownFoesDB, session.env.KnownFoesCharDB = { "test history" }, { "test preferences" }

    session.client:fire("ADDON_LOADED", "SomethingElse")
    assert.same({ "test history" }, session.env.KnownFoesDB)
    session.client:fire("ADDON_LOADED", "KnownFoesSelfTest")

    assert.equal(history, session.env.KnownFoesDB)
    assert.equal(prefs, session.env.KnownFoesCharDB)
    assert.equal(0, registrations(session))
  end)

  it("keeps its own saved data when no other addon set the globals", function()
    local session = install()
    session.env.KnownFoesDB = { "test history" }

    session.client:fire("ADDON_LOADED", "KnownFoesSelfTest")

    assert.same({ "test history" }, session.env.KnownFoesDB)
  end)
end)

describe("scripted platform", function()
  ---@return string[] names The functions the file puts on `ns.Platform`.
  local function interface(path)
    local ns = { Script = {} }
    for _, file in ipairs({ "Domain/Secret.lua", "Domain/Recap.lua", path }) do
      ---@diagnostic disable-next-line: undefined-global
      assert(loadfile(file))("KnownFoes", ns)
    end
    local names = {}
    for name in pairs(ns.Platform) do
      names[#names + 1] = name
    end
    table.sort(names)
    return names
  end

  it("offers everything the real platform does", function()
    assert.same(interface("Platform/Client.lua"), interface("devtools/SelfTest/Platform.lua"))
  end)
end)
