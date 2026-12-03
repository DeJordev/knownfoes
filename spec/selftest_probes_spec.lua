-- Capability probes in the self-test addon (`/kfselftest` and `/kfselftest probe`).

-- `require` is standard Lua 5.1 but absent from the client.
---@diagnostic disable-next-line: undefined-global
local harness = require("spec.support.selftest")
---@diagnostic disable-next-line: undefined-global
local report = require("scripts.selftest-report")

local install = harness.install

---@return table<string, table> cases By case name.
local function byName(run)
  local cases = {}
  for _, case in ipairs(run.cases) do
    cases[case.name] = case
  end
  return cases
end

describe("self-test capability probes", function()
  it("run inside /kfselftest and pass when every capability exists", function()
    local session = install()

    local run = session.run()

    local cases = byName(run)
    for _, name in ipairs({
      "capabilities: globals",
      "capabilities: soundkits",
      "capabilities: templates",
      "capabilities: atlases",
    }) do
      assert.equal("pass", cases[name] and cases[name].result, name)
      assert.equal("-", cases[name].locale)
    end
  end)

  it("run standalone via /kfselftest probe without screenshots or UI scale changes", function()
    local session = install()

    session.client:slash("/kfselftest probe")

    local run = session.env.KnownFoesSelfTestDB.runs[1]
    assert.is_true(run.finished)
    assert.equal(4, #run.cases)
    assert.equal(0, session.shots)
    assert.equal("0.9", session.cvars.uiScale)
    assert.same({}, session.client:visibleTexts())
    local md = report.Markdown(session.env.KnownFoesSelfTestDB.runs)
    assert.truthy(md:find("PASS", 1, true))
    assert.truthy(md:find("capabilities: soundkits", 1, true))
  end)

  it("fail capabilities: globals when a required global is missing", function()
    local session = install()
    session.env.FlashClientIcon = nil

    session.client:slash("/kfselftest probe")

    local case = byName(session.env.KnownFoesSelfTestDB.runs[1])["capabilities: globals"]
    assert.equal("fail", case.result)
    assert.equal("missing: FlashClientIcon", case.detail)
  end)

  it("fail capabilities: soundkits when a configured SOUNDKIT entry is missing", function()
    local session = install()
    session.env.SOUNDKIT.ALARM_CLOCK_WARNING_3 = nil

    session.client:slash("/kfselftest probe")

    local case = byName(session.env.KnownFoesSelfTestDB.runs[1])["capabilities: soundkits"]
    assert.equal("fail", case.result)
    assert.equal("missing: ALARM_CLOCK_WARNING_3", case.detail)
  end)

  it("fail capabilities: templates when CreateFrame rejects a template", function()
    local session = install()
    local create = session.env.CreateFrame
    session.env.CreateFrame = function(kind, name, parent, template)
      if template == "InputBoxTemplate" then
        error("unknown template")
      end
      return create(kind, name, parent, template)
    end

    session.client:slash("/kfselftest probe")

    local case = byName(session.env.KnownFoesSelfTestDB.runs[1])["capabilities: templates"]
    assert.equal("fail", case.result)
    assert.equal("missing: InputBoxTemplate", case.detail)
  end)

  it("fail capabilities: atlases when C_Texture.GetAtlasInfo returns nil", function()
    local session = install()
    session.client.missingAtlases["Options_HorizontalDivider"] = true

    session.client:slash("/kfselftest probe")

    local case = byName(session.env.KnownFoesSelfTestDB.runs[1])["capabilities: atlases"]
    assert.equal("fail", case.result)
    assert.equal("missing: Options_HorizontalDivider", case.detail)
  end)

  it("respect the same guards as /kfselftest", function()
    local session = install()
    session.client.inCombat = true

    session.client:slash("/kfselftest probe")

    local run = session.env.KnownFoesSelfTestDB.runs[1]
    assert.equal("in combat", run.refused)
    assert.is_nil(run.cases)
  end)
end)
