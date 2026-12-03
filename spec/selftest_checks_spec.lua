-- The self-test's checks of what is on screen, on simulated widgets. Geometry
-- and truncation are set by hand: the simulator computes no layout.

-- `require` and `loadfile` are standard Lua 5.1 but absent from or restricted
-- in the client.
---@diagnostic disable-next-line: undefined-global
local widgets = require("spec.support.widgets")
---@diagnostic disable-next-line: undefined-global
local support = require("spec.support.addon")

local host = {}
---@diagnostic disable-next-line: undefined-global
assert(loadfile("devtools/SelfTest/Checks.lua"))("KnownFoesSelfTest", host)
local checks = host.Checks

local function frame(parent, kind)
  return widgets.new(kind or "Frame", parent)
end

---@param globals table<string, any> Client globals the checks see, over the real ones.
---@return table checks
local function loadChecks(globals)
  local env = setmetatable({}, { __index = _G })
  env._G = env
  for name, value in pairs(globals) do
    env[name] = value
  end
  local loaded = {}
  ---@diagnostic disable-next-line: undefined-global
  local chunk = assert(loadfile("devtools/SelfTest/Checks.lua"))
  ---@diagnostic disable-next-line: undefined-global
  setfenv(chunk, env)
  chunk("KnownFoesSelfTest", loaded)
  return loaded.Checks
end

local function text(parent, value, rect)
  local region = widgets.new("FontString", parent)
  region.text, region.rect = value, rect
  return region
end

describe("self-test truncated text check", function()
  it("passes when every visible text fits", function()
    local root = frame()
    text(root, "Fits")
    text(root, "Hidden").truncated = true
    root.children[2].shown = false

    assert.same({ "pass" }, { checks.Truncated({ root }) })
  end)

  it("fails naming each cut text, however deep", function()
    local root = frame()
    text(frame(frame(root)), "Far too long").truncated = true

    local result, detail = checks.Truncated({ root })

    assert.equal("fail", result)
    assert.truthy(detail:find('"Far too long"', 1, true))
  end)

  it("is skipped when there is no text to look at", function()
    assert.equal("skipped", (checks.Truncated({ frame() })))
  end)
end)

describe("self-test overlap check", function()
  it("fails naming two sibling texts or controls that share space", function()
    local root = frame()
    text(root, "Muted", { 0, 0, 100, 12 })
    local button = frame(root, "Button")
    button.rect = { 90, 0, 40, 22 }
    text(button, "Delete", { 95, 4, 30, 12 })

    local result, detail = checks.Overlaps({ root })

    assert.equal("fail", result)
    assert.truthy(detail:find('"Muted" and Button "Delete"', 1, true))
  end)

  it("passes siblings that only touch, and ignores backgrounds, containers and other parents", function()
    local root = frame()
    text(root, "Left", { 0, 0, 50, 12 })
    text(root, "Right", { 50, 0, 50, 12 })
    widgets.new("Texture", root).rect = { 0, 0, 200, 22 }
    frame(root).rect = { 0, 0, 200, 22 }
    text(frame(root), "Elsewhere", { 0, 0, 50, 12 })

    assert.same({ "pass" }, { checks.Overlaps({ root }) })
  end)

  it("is skipped, not passed, when a region has no geometry", function()
    local root = frame()
    text(root, "Placed", { 0, 0, 50, 12 })
    text(root, "Unplaced")

    local result, detail = checks.Overlaps({ root })

    assert.equal("skipped", result)
    assert.truthy(detail:find('"Unplaced"', 1, true))
  end)
end)

describe("self-test locale check", function()
  local locales = support.load("Locales/Locale.lua", "Locales/enUS.lua", "Locales/esES.lua").locales

  local function shown(value, locale)
    local root = frame()
    text(root, value)
    return checks.WrongLocale({ root }, locales, locale)
  end

  it("passes the locale's own strings, data and strings both locales share", function()
    for _, value in ipairs({
      "Enemigo conocido",
      "Mago · Encuentros: 2 · Último: hace 5 min",
      "Light's Hope Chapel, Eastern Plaguelands",
      "Known Foes",
      "2027-01-15 08:00",
      "??",
    }) do
      assert.same({ "pass" }, { shown(value, "esES") }, value)
    end
  end)

  it("fails an English string in esES, whole, formatted or nested in another", function()
    for _, value in ipairs({
      "Known Enemy",
      "Mage · Encounters: 2 · Last: 5 min ago",
      "Mago · Encuentros: 2 · Último: 5 min ago",
      "Mago · Encuentros: 2 · Último: just now",
      "Aldara Vale · Mago · Level 20",
    }) do
      local result, detail = shown(value, "esES")
      assert.equal("fail", result, value)
      assert.truthy(detail:find(value, 1, true))
    end
  end)

  it("fails a Spanish string in enUS", function()
    assert.equal("fail", (shown("Silenciar", "enUS")))
  end)

  it("fails the English fallback of a string esES lacks, but not a text both share", function()
    local function without(key, value)
      local esES = {}
      for name, template in pairs(locales.esES) do
        esES[name] = template
      end
      esES[key] = value
      return { enUS = locales.enUS, esES = esES }
    end
    local root = frame()
    text(root, locales.enUS.PICKER_DISMISS)

    assert.equal("fail", (checks.WrongLocale({ root }, without("PICKER_DISMISS", nil), "esES")))
    local shared = without("PICKER_DISMISS", locales.enUS.PICKER_DISMISS)
    assert.equal("pass", (checks.WrongLocale({ root }, shared, "esES")))
  end)
end)

describe("self-test Escape check", function()
  ---@return table checks Loaded with `special` as the client's `UISpecialFrames`.
  local function withSpecial(special, globals)
    globals.UISpecialFrames = special
    return loadChecks(globals)
  end

  local function named(name)
    local window = frame()
    window.name = name
    return window
  end

  it("passes a window listed in UISpecialFrames under its own name", function()
    local window = named("KnownFoesHistoryWindow")
    local loaded = withSpecial({ "KnownFoesHistoryWindow" }, { KnownFoesHistoryWindow = window })

    assert.equal("pass", (loaded.Escape(window)))
  end)

  it("fails a window missing from UISpecialFrames, or whose name leads elsewhere", function()
    local window = named("KnownFoesHistoryWindow")

    assert.equal("fail", (withSpecial({}, { KnownFoesHistoryWindow = window }).Escape(window)))
    local other = withSpecial({ "KnownFoesHistoryWindow" }, { KnownFoesHistoryWindow = frame() })
    assert.equal("fail", (other.Escape(window)))
    assert.equal("fail", (other.Escape(frame())))
  end)
end)

describe("self-test tooltip check", function()
  local tooltip, loaded

  before_each(function()
    tooltip = { shown = false }
    function tooltip:IsShown()
      return self.shown
    end
    function tooltip:GetOwner()
      return self.owner
    end
    loaded = loadChecks({ GameTooltip = tooltip })
  end)

  ---@param kind string
  ---@return table row With scripts that show the tooltip on enter and hide it on leave.
  local function row(kind)
    local region = frame(nil, kind)
    region.isRow = true
    region:SetScript("OnEnter", function(self)
      tooltip.owner, tooltip.shown = self, true
    end)
    region:SetScript("OnLeave", function()
      tooltip.shown = false
    end)
    return region
  end

  local function isRow(region)
    return region.isRow == true
  end

  it("passes a row that takes the mouse and shows its tooltip until the mouse leaves", function()
    assert.equal("pass", (loaded.Tooltip({ row("Button") }, isRow)))
  end)

  it("fails a row that does not take the mouse, whatever its scripts do", function()
    local result, detail = loaded.Tooltip({ row("Frame") }, isRow)

    assert.equal("fail", result)
    assert.equal("the row does not take the mouse", detail)
  end)
end)

describe("self-test atlas check", function()
  it("passes when no atlas fell back", function()
    assert.equal("pass", (checks.Atlases({})))
  end)

  it("names every atlas that fell back", function()
    local result, detail = checks.Atlases({ ["Options_List_Hover"] = true, ["auctionhouse-ui-sortarrow"] = true })

    assert.equal("fail", result)
    assert.equal("missing: Options_List_Hover, auctionhouse-ui-sortarrow", detail)
  end)
end)
