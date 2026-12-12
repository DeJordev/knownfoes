-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local support = require("spec.support.addon")

local SECRET, isSecret = support.SECRET, support.isSecret

local function loadStore()
  local files = { "Domain/Secret.lua", "Domain/Encounter.lua", "Persistence/Schema.lua", "Persistence/Store.lua" }
  return support.load(unpack(files)).Persistence.Store
end

local function encounter(time)
  return {
    outcome = "death",
    time = time or 1795888175.88,
    zone = "Stranglethorn Vale",
    character = { name = "Ownname", surname = "Ownsurname", level = 40 },
    enemy = { id = "Player-1-0000000B", idKind = "guid", name = "Killername" },
    provenance = { time = "observed", zone = "observed", ["enemy.id"] = "observed" },
  }
end

describe("Persistence.Store.Open", function()
  it("creates schema v3 when there is no saved data", function()
    local db = assert(loadStore().Open(nil))
    assert.are.same({ schema = 3, encounters = {} }, db)
  end)

  it("keeps saved data of schema v3 as it is", function()
    local saved = { schema = 3, encounters = { encounter() } }
    assert.are.equal(saved, loadStore().Open(saved))
    assert.are.same({ schema = 3, encounters = { encounter() } }, saved)
  end)

  it("migrates saved data of schema v1 to v3, keeping every Encounter and mute", function()
    local saved = { schema = 1, encounters = { encounter() }, muted = { ["Player-1-0000000B"] = true } }
    local db = assert(loadStore().Open(saved))
    assert.are.same({
      schema = 3,
      encounters = { encounter() },
      muted = { ["Player-1-0000000B"] = true },
    }, db)
  end)

  it("migrates saved data of schema v2 to v3, keeping every Encounter, mute and note", function()
    local saved = {
      schema = 2,
      encounters = { encounter() },
      muted = { ["Player-1-0000000B"] = true },
      notes = { ["Player-1-0000000B"] = "Camps the flight master" },
    }
    local db = assert(loadStore().Open(saved))
    assert.are.same({
      schema = 3,
      encounters = { encounter() },
      muted = { ["Player-1-0000000B"] = true },
      notes = { ["Player-1-0000000B"] = "Camps the flight master" },
    }, db)
  end)

  it("keeps Death and Kill Encounters alike", function()
    local kill = encounter(1795888300)
    kill.outcome = "kill"
    local db = assert(loadStore().Open({ schema = 3, encounters = { encounter(), kill } }))
    assert.are.same({ "death", "kill" }, { db.encounters[1].outcome, db.encounters[2].outcome })
  end)

  it("refuses data it does not understand, without changing it", function()
    local Store = loadStore()
    for _, saved in ipairs({ "text", { schema = 4, encounters = {} }, { encounters = {} } }) do
      local db, reason = Store.Open(saved)
      assert.is_nil(db)
      assert.are.equal("unknown-data", reason)
    end
    local newer = { schema = 4, encounters = {} }
    Store.Open(newer)
    assert.are.same({ schema = 4, encounters = {} }, newer)
  end)
end)

describe("Persistence.Store.Add", function()
  it("appends an Encounter", function()
    local Store = loadStore()
    local db = Store.Open(nil)
    assert.is_true(Store.Add(db, encounter(), isSecret))
    assert.are.same({ encounter() }, db.encounters)
  end)

  it("never stores the same death twice", function()
    local Store = loadStore()
    local db = Store.Open(nil)
    Store.Add(db, encounter(), isSecret)
    local added, reason = Store.Add(db, encounter(), isSecret)
    assert.is_false(added)
    assert.are.equal("duplicate", reason)
    assert.are.equal(1, #db.encounters)
  end)

  it("stores a later death to the same killer", function()
    local Store = loadStore()
    local db = Store.Open(nil)
    Store.Add(db, encounter(1795888175.88), isSecret)
    assert.is_true(Store.Add(db, encounter(1795888205.88), isSecret))
    assert.are.equal(2, #db.encounters)
  end)

  it("stores a kill only once when the client reports it twice within two seconds", function()
    local Store = loadStore()
    local db = Store.Open(nil)
    local function kill(time)
      local result = encounter(time)
      result.outcome = "kill"
      return result
    end
    assert.is_true(Store.Add(db, kill(1795888300), isSecret))
    local added, reason = Store.Add(db, kill(1795888302), isSecret)
    assert.is_false(added)
    assert.are.equal("duplicate", reason)
    assert.is_true(Store.Add(db, kill(1795888303), isSecret))
    assert.are.equal(2, #db.encounters)
  end)

  it("stores a kill and a death at the same time as two Encounters", function()
    local Store = loadStore()
    local db = Store.Open(nil)
    local kill = encounter()
    kill.outcome = "kill"
    Store.Add(db, encounter(), isSecret)
    assert.is_true(Store.Add(db, kill, isSecret))
  end)

  it("refuses an Encounter holding a secret value", function()
    local Store = loadStore()
    local db = Store.Open(nil)
    local tainted = encounter()
    tainted.enemy.name = SECRET
    local added, reason = Store.Add(db, tainted, isSecret)
    assert.is_false(added)
    assert.are.equal("secret", reason)
    assert.are.same({}, db.encounters)
  end)
end)

local OTHER_ID = "Player-1-0000000C"

local function encounterOf(id, time)
  local result = encounter(time)
  result.enemy.id = id
  return result
end

describe("Persistence.Store muting", function()
  it("mutes and unmutes a Known Enemy", function()
    local Store = loadStore()
    local db = Store.Open(nil)
    Store.Add(db, encounter(), isSecret)
    local id = encounter().enemy.id
    assert.is_false(Store.IsMuted(db, id))
    assert.is_true(Store.SetMuted(db, id, true))
    assert.is_true(Store.IsMuted(db, id))
    assert.is_true(Store.SetMuted(db, id, false))
    assert.is_false(Store.IsMuted(db, id))
  end)

  it("keeps the mute in the saved data", function()
    local Store = loadStore()
    local saved = Store.Open(nil)
    Store.Add(saved, encounter(), isSecret)
    Store.SetMuted(saved, encounter().enemy.id, true)
    local reopened = assert(Store.Open(saved))
    assert.is_true(Store.IsMuted(reopened, encounter().enemy.id))
  end)

  it("never mutes a player with no Encounter", function()
    local Store = loadStore()
    local db = Store.Open(nil)
    Store.Add(db, encounter(), isSecret)
    assert.is_false(Store.SetMuted(db, OTHER_ID, true))
    assert.is_false(Store.IsMuted(db, OTHER_ID))
  end)

  it("opens saved v1 data that has no mutes", function()
    local Store = loadStore()
    local db = assert(Store.Open({ schema = 1, encounters = { encounter() } }))
    assert.is_false(Store.IsMuted(db, encounter().enemy.id))
  end)

  it("drops mutes that are not a table and keeps the history", function()
    local db = assert(loadStore().Open({ schema = 1, encounters = { encounter() }, muted = "text" }))
    assert.is_nil(db.muted)
    assert.are.same({ encounter() }, db.encounters)
  end)
end)

describe("Persistence.Store.Delete", function()
  it("removes every Encounter of a Known Enemy and keeps the rest in order", function()
    local Store = loadStore()
    local db = Store.Open(nil)
    local id = encounter().enemy.id
    Store.Add(db, encounterOf(id, 100), isSecret)
    Store.Add(db, encounterOf(OTHER_ID, 200), isSecret)
    Store.Add(db, encounterOf(id, 300), isSecret)
    Store.Add(db, encounterOf(OTHER_ID, 400), isSecret)
    assert.are.equal(2, Store.Delete(db, id))
    assert.are.same({ encounterOf(OTHER_ID, 200), encounterOf(OTHER_ID, 400) }, db.encounters)
  end)

  it("removes the mute too, so nothing about the player is kept", function()
    local Store = loadStore()
    local db = Store.Open(nil)
    local id = encounter().enemy.id
    Store.Add(db, encounter(), isSecret)
    Store.SetMuted(db, id, true)
    Store.Delete(db, id)
    assert.is_false(Store.IsMuted(db, id))
    assert.is_nil(db.muted and db.muted[id])
  end)

  it("removes nothing for an identifier with no Encounters", function()
    local Store = loadStore()
    local db = Store.Open(nil)
    Store.Add(db, encounter(), isSecret)
    assert.are.equal(0, Store.Delete(db, OTHER_ID))
    assert.are.equal(1, #db.encounters)
  end)
end)

describe("Persistence.Store.Reset", function()
  it("deletes every Encounter and every mute", function()
    local Store = loadStore()
    local db = Store.Open(nil)
    Store.Add(db, encounter(), isSecret)
    Store.SetMuted(db, "Player-1-0000000B", true)
    assert.are.equal(1, Store.Reset(db))
    assert.are.same({ schema = 3, encounters = {} }, db)
  end)

  it("changes the revision only when something was deleted", function()
    local Store = loadStore()
    local db = Store.Open(nil)
    Store.Reset(db)
    local before = Store.Revision()
    Store.Add(db, encounter(), isSecret)
    Store.Reset(db)
    assert.are_not.equal(before, Store.Revision())
    local after = Store.Revision()
    assert.are.equal(0, Store.Reset(db))
    assert.are.equal(after, Store.Revision())
  end)
end)

describe("Persistence.Store.Revision", function()
  it("changes when an Encounter is added or deleted, and only then", function()
    local Store = loadStore()
    local db = Store.Open(nil)
    local start = Store.Revision()
    Store.Add(db, encounter(), isSecret)
    local afterAdd = Store.Revision()
    assert.are_not.equal(start, afterAdd)
    Store.Add(db, encounter(), isSecret)
    Store.Delete(db, OTHER_ID)
    assert.are.equal(afterAdd, Store.Revision())
    Store.Delete(db, encounter().enemy.id)
    assert.are_not.equal(afterAdd, Store.Revision())
  end)
end)

---Returns `encounter()` with `change` applied to it.
---@param change fun(e: table)
local function changed(change)
  local result = encounter()
  change(result)
  return result
end

describe("Persistence.Store.Open with malformed data", function()
  it("drops each malformed Encounter and keeps the rest in order", function()
    local malformed = {
      "text",
      changed(function(e)
        e.outcome = "assist"
      end),
      changed(function(e)
        e.time = "yesterday"
      end),
      changed(function(e)
        e.zone = 3
      end),
      changed(function(e)
        e.subzone = {}
      end),
      changed(function(e)
        e.character = "Ownname"
      end),
      changed(function(e)
        e.character.name = nil
      end),
      changed(function(e)
        e.character.surname = 1
      end),
      changed(function(e)
        e.character.level = "40"
      end),
      changed(function(e)
        e.enemy = nil
      end),
      changed(function(e)
        e.enemy.id = ""
      end),
      changed(function(e)
        e.enemy.idKind = "name"
      end),
      changed(function(e)
        e.enemy.name = false
      end),
      changed(function(e)
        e.enemy.surname = 2
      end),
      changed(function(e)
        e.enemy.class = 7
      end),
      changed(function(e)
        e.enemy.race = true
      end),
      changed(function(e)
        e.enemy.level = "??"
      end),
      changed(function(e)
        e.provenance = nil
      end),
    }
    ---@type any[]
    local encounters = { encounter(100) }
    for _, entry in ipairs(malformed) do
      encounters[#encounters + 1] = entry
    end
    local full = changed(function(e)
      e.time = 200
      e.subzone = "Grom'gol"
      e.enemy.surname, e.enemy.class, e.enemy.race, e.enemy.level = "Killersurname", "ROGUE", "Orc", 42
    end)
    encounters[#encounters + 1] = full
    local db = assert(loadStore().Open({ schema = 1, encounters = encounters }))
    assert.are.same({ encounter(100), full }, db.encounters)
  end)

  it("keeps the Encounters after a gap in the list", function()
    local db = assert(loadStore().Open({ schema = 1, encounters = { encounter(100), [3] = encounter(300) } }))
    assert.are.same({ encounter(100), encounter(300) }, db.encounters)
  end)

  it("reads a list with a huge index in time proportional to its entries", function()
    local db = assert(loadStore().Open({ schema = 1, encounters = { encounter(100), [1e9] = encounter(300) } }))
    assert.are.same({ encounter(100), encounter(300) }, db.encounters)
  end)

  it("starts an empty history when the Encounters are missing or not a list", function()
    local Store = loadStore()
    for _, encounters in ipairs({ false, "text" }) do
      local db = assert(Store.Open({ schema = 2, encounters = encounters }))
      assert.are.same({ schema = 3, encounters = {} }, db)
    end
    assert.are.same({ schema = 3, encounters = {} }, Store.Open({ schema = 3 }))
  end)

  it("drops mutes that are not `true` or have no Encounter left", function()
    local id = encounter().enemy.id
    local saved = {
      schema = 1,
      encounters = { encounter(), changed(function(e)
        e.enemy.id, e.enemy.idKind = OTHER_ID, "name"
      end) },
      muted = { [id] = true, [OTHER_ID] = true, ["Player-1-0000000D"] = true, [1] = true, x = "yes" },
    }
    local db = assert(loadStore().Open(saved))
    assert.are.same({ [id] = true }, db.muted)
  end)
end)

local CAP = 2000

---@param count integer
---@return KnownFoesEncounter[] Oldest first, times 1 to `count`, one enemy each.
local function history(count)
  local encounters = {}
  for i = 1, count do
    encounters[i] = encounterOf("Player-1-" .. i, i)
  end
  return encounters
end

describe("Persistence.Store cap", function()
  it("keeps the newest 2,000 Encounters of a longer saved history", function()
    local db = assert(loadStore().Open({ schema = 1, encounters = history(CAP + 5) }))
    assert.are.equal(CAP, #db.encounters)
    assert.are.equal(6, db.encounters[1].time)
    assert.are.equal(CAP + 5, db.encounters[CAP].time)
  end)

  it("drops the oldest Encounter when an Add exceeds the cap", function()
    local Store = loadStore()
    local db = assert(Store.Open({ schema = 1, encounters = history(CAP) }))
    assert.is_true(Store.Add(db, encounterOf(OTHER_ID, CAP + 1), isSecret))
    assert.are.equal(CAP, #db.encounters)
    assert.are.equal(2, db.encounters[1].time)
    assert.are.equal(OTHER_ID, db.encounters[CAP].enemy.id)
  end)

  it("drops the mute of a Known Enemy whose last Encounter was dropped", function()
    local Store = loadStore()
    local db = assert(Store.Open({ schema = 1, encounters = history(CAP) }))
    Store.SetMuted(db, "Player-1-1", true)
    Store.SetMuted(db, "Player-1-2", true)
    Store.Add(db, encounterOf(OTHER_ID, CAP + 1), isSecret)
    assert.is_false(Store.IsMuted(db, "Player-1-1"))
    assert.is_true(Store.IsMuted(db, "Player-1-2"))
  end)

  it("keeps the mute of a Known Enemy who still has Encounters after one is dropped", function()
    local Store = loadStore()
    local encounters = history(CAP)
    encounters[2] = encounterOf("Player-1-1", 2)
    local db = assert(Store.Open({ schema = 2, encounters = encounters }))
    Store.SetMuted(db, "Player-1-1", true)
    Store.Add(db, encounterOf(OTHER_ID, CAP + 1), isSecret)
    assert.are.equal(2, db.encounters[1].time)
    assert.is_true(Store.IsMuted(db, "Player-1-1"))
  end)

  it("drops the mutes of Known Enemies left without Encounters by the cap on load", function()
    local muted = { ["Player-1-1"] = true, ["Player-1-2"] = true }
    local db = assert(loadStore().Open({ schema = 1, encounters = history(CAP + 1), muted = muted }))
    assert.are.same({ ["Player-1-2"] = true }, db.muted)
  end)
end)

describe("Persistence.Store.FillEnemyFacts", function()
  local ID = "Player-1-0000000B"

  local function seen(fields)
    fields = fields or {}
    return {
      id = fields.id or ID,
      name = "Killername",
      class = fields.class,
      race = fields.race,
      level = fields.level,
    }
  end

  it("fills class and race missing from every Encounter of the player, marked observed", function()
    local Store = loadStore()
    local db = Store.Open(nil)
    Store.Add(db, encounterOf(ID, 100), isSecret)
    Store.Add(db, encounterOf(ID, 200), isSecret)

    assert.is_true(Store.FillEnemyFacts(db, seen({ class = "ROGUE", race = "Orc" }), isSecret))

    for _, stored in ipairs(db.encounters) do
      assert.are.equal("ROGUE", stored.enemy.class)
      assert.are.equal("Orc", stored.enemy.race)
      assert.are.equal("observed", stored.provenance["enemy.class"])
      assert.are.equal("observed", stored.provenance["enemy.race"])
    end
  end)

  it("never fills the level: it is the level at the Encounter", function()
    local Store = loadStore()
    local db = Store.Open(nil)
    Store.Add(db, encounter(), isSecret)

    assert.is_false(Store.FillEnemyFacts(db, seen({ level = 42 }), isSecret))
    assert.are.same({ encounter() }, db.encounters)
  end)

  it("keeps the facts an Encounter already has", function()
    local Store = loadStore()
    local db = Store.Open(nil)
    local known = encounter()
    known.enemy.class, known.provenance["enemy.class"] = "MAGE", "observed"
    Store.Add(db, known, isSecret)

    assert.is_true(Store.FillEnemyFacts(db, seen({ class = "ROGUE", race = "Orc" }), isSecret))

    assert.are.equal("MAGE", db.encounters[1].enemy.class)
    assert.are.equal("Orc", db.encounters[1].enemy.race)
  end)

  it("leaves other players' Encounters alone", function()
    local Store = loadStore()
    local db = Store.Open(nil)
    Store.Add(db, encounterOf(OTHER_ID, 100), isSecret)

    assert.is_false(Store.FillEnemyFacts(db, seen({ class = "ROGUE", race = "Orc" }), isSecret))
    assert.are.same({ encounterOf(OTHER_ID, 100) }, db.encounters)
  end)

  it("fills nothing from a sighting holding a secret value", function()
    local Store = loadStore()
    local db = Store.Open(nil)
    Store.Add(db, encounter(), isSecret)

    for _, field in ipairs({ "id", "class", "race", "level" }) do
      ---@type table<string, any>
      local tainted = seen({ class = "ROGUE", race = "Orc" })
      tainted[field] = SECRET
      assert.are.equal(false, Store.FillEnemyFacts(db, tainted, isSecret), field)
    end
    assert.are.same({ encounter() }, db.encounters)
  end)

  it("fills saved Encounters that were recorded without class and race", function()
    local Store = loadStore()
    local db = assert(Store.Open({ schema = 1, encounters = { encounter() } }))

    Store.FillEnemyFacts(db, seen({ class = "ROGUE" }), isSecret)

    assert.are.equal("ROGUE", db.encounters[1].enemy.class)
    assert.is_nil(db.encounters[1].enemy.race)
    assert.is_nil(db.encounters[1].provenance["enemy.race"])
  end)

  it("changes the revision only when something was filled", function()
    local Store = loadStore()
    local db = Store.Open(nil)
    Store.Add(db, encounter(), isSecret)
    local before = Store.Revision()
    Store.FillEnemyFacts(db, seen({ class = "ROGUE" }), isSecret)
    local after = Store.Revision()
    assert.are_not.equal(before, after)
    Store.FillEnemyFacts(db, seen({ class = "ROGUE" }), isSecret)
    assert.are.equal(after, Store.Revision())
  end)
end)

describe("Persistence.Store notes", function()
  local ID = "Player-1-0000000B"

  local function open()
    local Store = loadStore()
    local db = Store.Open(nil)
    Store.Add(db, encounter(), isSecret)
    return Store, db
  end

  it("has no note until one is written", function()
    local Store, db = open()
    assert.is_nil(Store.GetNote(db, ID))
  end)

  it("writes and reads a note, and keeps it in the saved data", function()
    local Store, db = open()
    assert.is_true(Store.SetNote(db, ID, "Waits at the bridge"))
    assert.are.equal("Waits at the bridge", Store.GetNote(db, ID))
    assert.are.same({ [ID] = "Waits at the bridge" }, db.notes)
  end)

  it("removes the note when it is written empty or blank, leaving no empty table behind", function()
    local Store, db = open()
    Store.SetNote(db, ID, "x")
    Store.SetNote(db, ID, "   ")
    assert.is_nil(Store.GetNote(db, ID))
    assert.is_nil(db.notes)
  end)

  it("trims the note and turns line breaks into spaces", function()
    local Store, db = open()
    Store.SetNote(db, ID, "  one\ntwo\r\nthree  ")
    assert.are.equal("one two three", Store.GetNote(db, ID))
  end)

  it("drops the pipe, so a note cannot start a colour or link escape code", function()
    local Store, db = open()
    Store.SetNote(db, ID, "|cffff0000red|r |Hitem:1|hx|h")
    assert.are.equal("cffff0000redr Hitem:1hxh", Store.GetNote(db, ID))
  end)

  it("cuts a long note at 120 characters, never inside a multibyte one", function()
    local Store, db = open()
    Store.SetNote(db, ID, string.rep("é", 200))
    assert.are.equal(string.rep("é", 120), Store.GetNote(db, ID))
    Store.SetNote(db, ID, string.rep("a", 200))
    assert.are.equal(string.rep("a", 120), Store.GetNote(db, ID))
  end)

  it("never keeps a note for a player with no Encounter", function()
    local Store, db = open()
    assert.is_false(Store.SetNote(db, "Player-1-NOBODY", "hello"))
    assert.is_nil(db.notes)
  end)

  it("removes the note with the Known Enemy", function()
    local Store, db = open()
    Store.SetNote(db, ID, "hello")
    Store.Delete(db, ID)
    assert.is_nil(Store.GetNote(db, ID))
  end)

  it("removes every note on reset", function()
    local Store, db = open()
    Store.SetNote(db, ID, "hello")
    Store.Reset(db)
    assert.is_nil(db.notes)
  end)

  it("keeps the Encounters' revision when only a note changes", function()
    local Store, db = open()
    local before = Store.Revision()
    Store.SetNote(db, ID, "hello")
    assert.are.equal(before, Store.Revision())
  end)

  it("drops the note of a Known Enemy whose last Encounter the cap dropped", function()
    local Store = loadStore()
    local db = Store.Open(nil)
    Store.Add(db, encounter(1), isSecret)
    Store.SetNote(db, ID, "hello")
    for i = 1, 2000 do
      local other = encounter(i + 1)
      other.enemy = { id = "Player-1-" .. i, idKind = "guid", name = "Other" }
      Store.Add(db, other, isSecret)
    end
    assert.is_nil(Store.GetNote(db, ID))
  end)

  describe("read from saved data", function()
    local function opened(notes)
      local Store = loadStore()
      local saved = { schema = 2, encounters = { encounter() }, notes = notes }
      return Store, assert(Store.Open(saved))
    end

    it("keeps valid notes", function()
      local Store, db = opened({ [ID] = "hello" })
      assert.are.equal("hello", Store.GetNote(db, ID))
    end)

    it("drops notes that are not a table, and notes of players with no Encounter", function()
      local _, db = opened("text")
      assert.is_nil(db.notes)
      _, db = opened({ ["Player-1-NOBODY"] = "hello" })
      assert.is_nil(db.notes)
    end)

    it("drops notes that are not text and cleans the rest as a written note is", function()
      local Store, db = opened({ [ID] = 5 })
      assert.is_nil(Store.GetNote(db, ID))
      Store, db = opened({ [ID] = "  |cffff0000hi\nthere  " })
      assert.are.equal("cffff0000hi there", Store.GetNote(db, ID))
      Store, db = opened({ [ID] = string.rep("a", 500) })
      assert.are.equal(string.rep("a", 120), Store.GetNote(db, ID))
    end)
  end)
end)
