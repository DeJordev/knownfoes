-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local support = require("spec.support.addon")

local SECRET = support.SECRET

local function newBuffer()
  return support.load("Domain/Secret.lua", "Domain/Sightings.lua").Domain.Sightings.New(support.isSecret)
end

local function sighting(fields)
  fields = fields or {}
  return {
    id = fields.id or "Player-1-A",
    name = fields.name or "Grimtusk",
    surname = fields.surname,
    isPlayer = fields.isPlayer ~= false,
    isEnemy = fields.isEnemy ~= false,
    class = fields.class,
    race = fields.race,
    level = fields.level,
  }
end

local function ids(list)
  local result = {}
  for i, seen in ipairs(list) do
    result[i] = seen.id
  end
  return result
end

describe("Domain.Sightings", function()
  it("keeps the facts of a hostile player seen in the last 60 s", function()
    local buffer = newBuffer()
    buffer:Add(sighting({ surname = "Bloodaxe", class = "WARRIOR", race = "Orc", level = 42 }), 100)

    assert.same({
      { id = "Player-1-A", name = "Grimtusk", surname = "Bloodaxe", class = "WARRIOR", race = "Orc", level = 42 },
    }, buffer:Recent(130))
  end)

  it("lists the most recently seen first", function()
    local buffer = newBuffer()
    buffer:Add(sighting({ id = "Player-1-A" }), 100)
    buffer:Add(sighting({ id = "Player-1-B" }), 105)
    buffer:Add(sighting({ id = "Player-1-C" }), 110)

    assert.same({ "Player-1-C", "Player-1-B", "Player-1-A" }, ids(buffer:Recent(120)))
  end)

  it("keeps one entry per player, with the facts of the latest sighting", function()
    local buffer = newBuffer()
    buffer:Add(sighting({ id = "Player-1-A", level = 40 }), 100)
    buffer:Add(sighting({ id = "Player-1-B" }), 105)
    buffer:Add(sighting({ id = "Player-1-A", level = 41 }), 110)

    local recent = buffer:Recent(120)
    assert.same({ "Player-1-A", "Player-1-B" }, ids(recent))
    assert.are.equal(41, recent[1].level)
  end)

  it("forgets players not seen for more than 60 s", function()
    local buffer = newBuffer()
    buffer:Add(sighting({ id = "Player-1-A" }), 100)
    buffer:Add(sighting({ id = "Player-1-B" }), 101)

    assert.same({ "Player-1-B", "Player-1-A" }, ids(buffer:Recent(160)))
    assert.same({ "Player-1-B" }, ids(buffer:Recent(161)))
  end)

  it("holds at most 10 players, dropping the one seen longest ago", function()
    local buffer = newBuffer()
    for i = 1, 11 do
      buffer:Add(sighting({ id = "Player-1-" .. i }), 100 + i)
    end

    local recent = ids(buffer:Recent(115))
    assert.are.equal(10, #recent)
    assert.are.equal("Player-1-11", recent[1])
    assert.are.equal("Player-1-2", recent[10])
  end)

  it("ignores units that are not hostile players", function()
    local buffer = newBuffer()
    buffer:Add(sighting({ isPlayer = false }), 100)
    buffer:Add(sighting({ isEnemy = false }), 100)

    assert.same({}, buffer:Recent(100))
  end)

  it("ignores a sighting without an identifier or a name", function()
    local buffer = newBuffer()
    local noId = sighting()
    noId.id = nil
    buffer:Add(noId, 100)
    buffer:Add(sighting({ name = "" }), 100)

    assert.same({}, buffer:Recent(100))
  end)

  it("ignores a sighting with any secret value", function()
    local buffer = newBuffer()
    buffer:Add(sighting({ id = SECRET }), 100)
    buffer:Add(sighting({ level = SECRET }), 100)

    assert.same({}, buffer:Recent(100))
  end)

  it("treats an empty surname and a level below 1 as unknown", function()
    local buffer = newBuffer()
    buffer:Add(sighting({ surname = "", level = -1 }), 100)

    local seen = buffer:Recent(100)[1]
    assert.is_nil(seen.surname)
    assert.is_nil(seen.level)
  end)

  it("returns the Enemy Player it remembered", function()
    local seen = newBuffer():Add(sighting({ class = "ROGUE", level = -1 }), 100)

    assert.same({ id = "Player-1-A", name = "Grimtusk", class = "ROGUE" }, seen)
  end)

  it("returns nothing for a unit it ignores", function()
    local buffer = newBuffer()

    assert.is_nil(buffer:Add(sighting({ isEnemy = false }), 100))
    assert.is_nil(buffer:Add(sighting({ class = SECRET }), 100))
  end)
end)
