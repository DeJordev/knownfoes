-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local support = require("spec.support.addon")

local function loadSchema()
  return support.load("Persistence/Schema.lua").Persistence.Schema
end

-- A made-up schema v0 that kept deaths under another key, to exercise the
-- runner; the addon never shipped it.
local function synthetic()
  return {
    [0] = function(old)
      return { schema = 1, encounters = old.deaths }
    end,
  }
end

describe("Persistence.Schema.Migrate", function()
  it("returns data already at the target schema unchanged", function()
    local saved = { schema = 1, encounters = {} }
    assert.are.equal(saved, loadSchema().Migrate(saved, synthetic(), 1))
    assert.are.same({ schema = 1, encounters = {} }, saved)
  end)

  it("migrates an older schema step by step", function()
    local migrated = loadSchema().Migrate({ schema = 0, deaths = { "a" } }, synthetic(), 1)
    assert.are.same({ schema = 1, encounters = { "a" } }, migrated)
  end)

  it("runs every step in order and stamps each version", function()
    local seen = {}
    local migrations = {
      [1] = function(old)
        seen[#seen + 1] = old.schema
        return { schema = "ignored", from = old.schema }
      end,
      [2] = function(old)
        seen[#seen + 1] = old.schema
        return { from = old.from }
      end,
    }
    local migrated = loadSchema().Migrate({ schema = 1 }, migrations, 3)
    assert.are.same({ 1, 2 }, seen)
    assert.are.same({ schema = 3, from = 1 }, migrated)
  end)

  it("refuses a newer schema, one with no path to the target, or no schema, without changing it", function()
    local Schema = loadSchema()
    local ran = false
    local migrations = {
      [0] = function(old)
        ran = true
        old.touched = true
        return old
      end,
    }
    for _, saved in ipairs({ { schema = 2 }, { schema = -1 }, { schema = 0.5 }, { schema = "1" }, {} }) do
      assert.is_nil(Schema.Migrate(saved, migrations, 1))
    end
    -- v0 has a step but v1 does not: nothing runs.
    local partial = { schema = 0 }
    assert.is_nil(Schema.Migrate(partial, migrations, 2))
    assert.is_false(ran)
    assert.are.same({ schema = 0 }, partial)
  end)
end)
