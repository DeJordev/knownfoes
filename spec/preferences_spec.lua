-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local support = require("spec.support.addon")

local function loadPreferences()
  return support.load("Persistence/Schema.lua", "Persistence/Preferences.lua").Persistence.Preferences
end

local DEFAULTS = {
  schema = 1,
  alerts = true,
  sound = false,
  locked = true,
  minimapButton = true,
  flash = false,
  tooltip = true,
  soundChoice = "RAID_WARNING",
  alertCooldown = 300,
  alertDuration = 8,
}

describe("Persistence.Preferences.Open", function()
  it("creates the defaults when nothing is saved: alerts on, sound off, alert locked", function()
    assert.are.same(DEFAULTS, loadPreferences().Open(nil))
  end)

  it("keeps saved preferences of schema v1, position included", function()
    local position = { point = "TOPLEFT", relativePoint = "TOPLEFT", x = 120, y = -80.5 }
    local saved = {
      schema = 1,
      alerts = false,
      sound = true,
      locked = false,
      minimapButton = false,
      flash = true,
      tooltip = false,
      soundChoice = "READY_CHECK",
      alertCooldown = 600,
      alertDuration = 12,
      minimapAngle = 12.5,
      position = position,
    }
    local prefs = loadPreferences().Open(saved)
    assert.are.equal(saved, prefs)
    assert.are.same({
      schema = 1,
      alerts = false,
      sound = true,
      locked = false,
      minimapButton = false,
      flash = true,
      tooltip = false,
      soundChoice = "READY_CHECK",
      alertCooldown = 600,
      alertDuration = 12,
      minimapAngle = 12.5,
      position = { point = "TOPLEFT", relativePoint = "TOPLEFT", x = 120, y = -80.5 },
    }, prefs)
  end)

  it("replaces each malformed preference with its default, keeping the rest", function()
    local saved = {
      schema = 1,
      alerts = false,
      sound = "yes",
      locked = 0,
      minimapButton = "no",
      flash = 1,
      tooltip = "on",
      alertCooldown = 999,
      alertDuration = -1,
    }
    local expected = {
      schema = 1,
      alerts = false,
      sound = false,
      locked = true,
      minimapButton = true,
      flash = false,
      tooltip = true,
      soundChoice = "RAID_WARNING",
      alertCooldown = 300,
      alertDuration = 8,
    }
    assert.are.same(expected, loadPreferences().Open(saved))
  end)

  it("falls back to the current alert sound for a choice it does not list", function()
    local Preferences = loadPreferences()
    for _, choice in ipairs({ "NOT_A_SOUND", 8959, true, {} }) do
      local prefs = Preferences.Open({ schema = 1, soundChoice = choice })
      assert.equal("RAID_WARNING", prefs.soundChoice)
    end
  end)

  it("cycles through the listed alert sounds and wraps around", function()
    local Preferences = loadPreferences()
    local seen, key = {}, "RAID_WARNING"
    for i = 1, #Preferences.SOUNDS do
      seen[i], key = key, Preferences.NextSound(key)
    end
    assert.same(Preferences.SOUNDS, seen)
    assert.equal("RAID_WARNING", key)
    assert.equal("RAID_WARNING", Preferences.NextSound("unknown"))
  end)

  it("cycles through alert cooldowns and durations and wraps around", function()
    local Preferences = loadPreferences()
    assert.equal(600, Preferences.NextCooldown(300))
    assert.equal(60, Preferences.NextCooldown(1800))
    assert.equal(300, Preferences.NextCooldown(999))

    assert.equal(12, Preferences.NextDuration(8))
    assert.equal(4, Preferences.NextDuration(15))
    assert.equal(8, Preferences.NextDuration(999))
  end)

  it("drops a malformed alert position, so the alert goes back to its default place", function()
    local Preferences = loadPreferences()
    for _, position in ipairs({
      "TOP",
      { point = "MIDDLE", relativePoint = "TOP", x = 0, y = 0 },
      { point = "TOP", relativePoint = "TOP", x = "0", y = 0 },
      { point = "TOP", relativePoint = "TOP", x = 0 },
      { point = "TOP", x = 0, y = 0 },
    }) do
      local prefs = Preferences.Open({ schema = 1, alerts = true, sound = false, locked = true, position = position })
      assert.are.same(DEFAULTS, prefs)
    end
  end)

  it("drops a malformed minimap angle, so the button goes back to its default place", function()
    local Preferences = loadPreferences()
    for _, angle in ipairs({ "90", -1, 360, 1 / 0, -1 / 0, 0 / 0, {} }) do
      local saved = { schema = 1, alerts = true, sound = false, locked = true, minimapAngle = angle }
      assert.are.same(DEFAULTS, Preferences.Open(saved))
    end
  end)

  it("uses the defaults for data it does not understand, without changing it", function()
    local Preferences = loadPreferences()
    for _, saved in ipairs({ "text", { alerts = false }, { schema = 2, alerts = false } }) do
      local prefs, reason = Preferences.Open(saved)
      assert.are.same(DEFAULTS, prefs)
      assert.are_not.equal(saved, prefs)
      assert.are.equal("unknown-data", reason)
    end
    local newer = { schema = 2, alerts = false }
    Preferences.Open(newer)
    assert.are.same({ schema = 2, alerts = false }, newer)
  end)
end)
