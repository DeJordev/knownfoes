-- Schema versions, migrations and per-entry validation of the saved history.
-- Pure Lua.

local _, ns = ...

---Turns saved data of schema `n` into data of schema `n + 1`. It may reuse
---or change its input; the runner stamps the new version.
---@alias KnownFoesMigration fun(saved: table): table

ns.Persistence = ns.Persistence or {}
ns.Persistence.Schema = {}

---The schema `KnownFoesDB` is written in.
ns.Persistence.Schema.VERSION = 3

---Migrations keyed by the schema they start from. v2 adds the optional
---`notes` table and v3 the `"kill"` outcome, so older histories need no
---change but their new version. The bump to v3 makes older addon versions
---refuse a history with kills instead of dropping them as malformed.
---@type table<integer, KnownFoesMigration>
ns.Persistence.Schema.MIGRATIONS = {
  [1] = function(saved)
    return saved
  end,
  [2] = function(saved)
    return saved
  end,
}

---Brings saved data up to `target`, one step per version. Refuses, with
---nothing run, data without a whole-number schema, with a newer schema, or
---with a missing step.
---@param saved table
---@param migrations table<integer, KnownFoesMigration>
---@param target integer
---@return table? migrated `saved` itself when no step ran.
function ns.Persistence.Schema.Migrate(saved, migrations, target)
  local from = saved.schema
  if type(from) ~= "number" or from % 1 ~= 0 or from > target then
    return nil
  end
  for version = from, target - 1 do
    if not migrations[version] then
      return nil
    end
  end
  for version = from, target - 1 do
    saved = migrations[version](saved)
    saved.schema = version + 1
  end
  return saved
end

---@param value any
---@return boolean
local function optionalString(value)
  return value == nil or type(value) == "string"
end

---@param value any
---@return boolean
local function optionalNumber(value)
  return value == nil or type(value) == "number"
end

---Tells whether a saved entry has the shape of a `KnownFoesEncounter`:
---every field the addon reads has the right type. Extra fields are not
---checked; nothing reads them.
---@param entry any
---@return boolean
function ns.Persistence.Schema.IsEncounter(entry)
  if type(entry) ~= "table" then
    return false
  end
  local character, enemy = entry.character, entry.enemy
  return (entry.outcome == "death" or entry.outcome == "kill")
    and type(entry.time) == "number"
    and optionalString(entry.zone)
    and optionalString(entry.subzone)
    and type(entry.provenance) == "table"
    and type(character) == "table"
    and type(character.name) == "string"
    and optionalString(character.surname)
    and type(character.level) == "number"
    and type(enemy) == "table"
    and type(enemy.id) == "string"
    and enemy.id ~= ""
    and enemy.idKind == "guid"
    and type(enemy.name) == "string"
    and optionalString(enemy.surname)
    and optionalString(enemy.class)
    and optionalString(enemy.race)
    and optionalNumber(enemy.level)
end
