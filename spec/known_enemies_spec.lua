-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local support = require("spec.support.addon")

local function loadKnownEnemies()
  return support.load("Domain/Secret.lua", "Domain/KnownEnemies.lua").Domain.KnownEnemies
end

local function encounter(id, time, enemy)
  enemy = enemy or {}
  return {
    outcome = "death",
    time = time,
    character = { name = "Ownname", level = 40 },
    enemy = {
      id = id,
      idKind = "guid",
      name = enemy.name or "Killer",
      surname = enemy.surname,
      class = enemy.class,
    },
    provenance = {},
  }
end

local function ids(knownEnemies)
  local result = {}
  for i, knownEnemy in ipairs(knownEnemies) do
    result[i] = knownEnemy.id
  end
  return result
end

describe("Domain.KnownEnemies.FromEncounters", function()
  it("gives one Known Enemy per enemy, with its Encounter count and last time", function()
    local list = loadKnownEnemies().FromEncounters({
      encounter("Player-1-A", 100),
      encounter("Player-1-B", 200),
      encounter("Player-1-A", 300),
    })

    table.sort(list, function(a, b)
      return a.id < b.id
    end)
    assert.are.equal(2, #list)
    assert.are.equal("Player-1-A", list[1].id)
    assert.are.equal(2, list[1].count)
    assert.are.equal(300, list[1].lastTime)
    assert.are.equal(1, list[2].count)
    assert.are.equal(200, list[2].lastTime)
  end)

  it("takes name, surname and class from the newest Encounter", function()
    local list = loadKnownEnemies().FromEncounters({
      encounter("Player-1-A", 300, { name = "Newname", surname = "Newsurname", class = "MAGE" }),
      encounter("Player-1-A", 100, { name = "Oldname", surname = "Oldsurname", class = "ROGUE" }),
    })

    assert.are.equal("Newname", list[1].name)
    assert.are.equal("Newsurname", list[1].surname)
    assert.are.equal("MAGE", list[1].class)
  end)

  it("keeps the newest Encounter, for where it happened", function()
    local newest = encounter("Player-1-A", 300)
    local list = loadKnownEnemies().FromEncounters({ newest, encounter("Player-1-A", 100) })

    assert.are.equal(newest, list[1].last)
  end)

  it("keeps an unknown class and surname unknown", function()
    local list = loadKnownEnemies().FromEncounters({ encounter("Player-1-A", 100) })

    assert.is_nil(list[1].class)
    assert.is_nil(list[1].surname)
  end)

  it("gives an empty list for an empty history", function()
    assert.are.same({}, loadKnownEnemies().FromEncounters({}))
  end)
end)

describe("Domain.KnownEnemies.Search with notes", function()
  it("also matches the note, ignoring case", function()
    local KnownEnemies = loadKnownEnemies()
    local list = {
      { id = "A", name = "Grimtusk", note = "Waits at the BRIDGE" },
      { id = "B", name = "Velin" },
    }
    assert.are.same({ "A" }, ids(KnownEnemies.Search(list, "bridge")))
    assert.are.same({ "B" }, ids(KnownEnemies.Search(list, "velin")))
  end)
end)

describe("Domain.KnownEnemies.Search", function()
  local function list()
    return loadKnownEnemies().FromEncounters({
      encounter("Player-1-A", 100, { name = "Grimtusk", surname = "Bloodaxe" }),
      encounter("Player-1-B", 200, { name = "Velinde" }),
    })
  end

  it("keeps the Known Enemies whose name contains the text, ignoring case", function()
    assert.are.same({ "Player-1-A" }, ids(loadKnownEnemies().Search(list(), "TUSK")))
  end)

  it("matches the surname too", function()
    assert.are.same({ "Player-1-A" }, ids(loadKnownEnemies().Search(list(), "bloodaxe")))
  end)

  it("treats the text literally, not as a pattern", function()
    assert.are.same({}, ids(loadKnownEnemies().Search(list(), "G.im")))
    assert.are.same({}, ids(loadKnownEnemies().Search(list(), "%a")))
  end)

  it("keeps everything for empty or blank text", function()
    local KnownEnemies = loadKnownEnemies()
    assert.are.equal(2, #KnownEnemies.Search(list(), ""))
    assert.are.equal(2, #KnownEnemies.Search(list(), "   "))
  end)

  it("ignores spaces around the text", function()
    assert.are.same({ "Player-1-B" }, ids(loadKnownEnemies().Search(list(), " velin ")))
  end)

  it("does not change the list it is given", function()
    local original = list()
    loadKnownEnemies().Search(original, "velin")
    assert.are.equal(2, #original)
  end)
end)

describe("Domain.KnownEnemies.Sort", function()
  local function list()
    return loadKnownEnemies().FromEncounters({
      encounter("Player-1-A", 100, { name = "Bravo" }),
      encounter("Player-1-A", 150, { name = "Bravo" }),
      encounter("Player-1-B", 300, { name = "alpha" }),
      encounter("Player-1-C", 200, { name = "Charlie" }),
      encounter("Player-1-C", 250, { name = "Charlie" }),
      encounter("Player-1-C", 260, { name = "Charlie" }),
    })
  end

  it("sorts by last Encounter, newest first", function()
    local KnownEnemies = loadKnownEnemies()
    assert.are.same({ "Player-1-B", "Player-1-C", "Player-1-A" }, ids(KnownEnemies.Sort(list(), "last")))
  end)

  it("sorts by Encounter count, highest first", function()
    local KnownEnemies = loadKnownEnemies()
    assert.are.same({ "Player-1-C", "Player-1-A", "Player-1-B" }, ids(KnownEnemies.Sort(list(), "count")))
  end)

  it("sorts by name, A to Z, ignoring case", function()
    local KnownEnemies = loadKnownEnemies()
    assert.are.same({ "Player-1-B", "Player-1-A", "Player-1-C" }, ids(KnownEnemies.Sort(list(), "name")))
  end)

  it("breaks ties by name, so the order is stable", function()
    local KnownEnemies = loadKnownEnemies()
    local tied = KnownEnemies.FromEncounters({
      encounter("Player-1-Z", 100, { name = "Zed" }),
      encounter("Player-1-Y", 100, { name = "Yan" }),
      encounter("Player-1-X", 100, { name = "Xia" }),
    })
    assert.are.same({ "Player-1-X", "Player-1-Y", "Player-1-Z" }, ids(KnownEnemies.Sort(tied, "count")))
    assert.are.same({ "Player-1-X", "Player-1-Y", "Player-1-Z" }, ids(KnownEnemies.Sort(tied, "last")))
  end)

  it("returns the list it sorts", function()
    local original = list()
    assert.are.equal(original, loadKnownEnemies().Sort(original, "name"))
  end)
end)

describe("Domain.KnownEnemies.EncountersOf", function()
  it("returns one Known Enemy's Encounters, newest first", function()
    local encounters = {
      encounter("A", 300),
      encounter("B", 400),
      encounter("A", 100),
      encounter("A", 200),
    }
    local result = loadKnownEnemies().EncountersOf(encounters, "A")
    assert.are.same({ 300, 200, 100 }, {
      result[1].time,
      result[2].time,
      result[3].time,
    })
    assert.are.equal(3, #result)
    assert.are.equal(encounters[1], result[1])
  end)

  it("returns an empty list for an identifier with no Encounters", function()
    assert.are.same({}, loadKnownEnemies().EncountersOf({ encounter("A", 1) }, "B"))
  end)

  it("leaves the stored order untouched", function()
    local encounters = { encounter("A", 100), encounter("A", 200) }
    loadKnownEnemies().EncountersOf(encounters, "A")
    assert.are.same({ 100, 200 }, { encounters[1].time, encounters[2].time })
  end)
end)

describe("Domain.KnownEnemies.Activity", function()
  local function death(id, time)
    return { outcome = "death", time = time, enemy = { id = id, name = id } }
  end

  local function activity(encounters, todayStart)
    return loadKnownEnemies().Activity(encounters, todayStart)
  end

  it("is empty without Encounters", function()
    assert.are.same({ knownEnemies = 0, today = 0 }, activity({}, 1000))
  end)

  it("counts each Known Enemy once and the deaths since the start of today", function()
    local result = activity({
      death("a", 999.9),
      death("a", 1000),
      death("b", 1500),
    }, 1000)
    assert.are.equal(2, result.knownEnemies)
    assert.are.equal(2, result.today)
  end)

  it("returns the newest Encounter as the last death, whatever the list order", function()
    local newest = death("b", 300)
    local result = activity({ death("a", 100), newest, death("c", 200) }, 1000)
    assert.are.equal(newest, result.last)
    assert.are.equal(0, result.today)
  end)
end)

describe("Domain.KnownEnemies.Summary and Nemesis", function()
  local function summary(encounters, limit)
    return loadKnownEnemies().Summary(encounters, limit)
  end

  it("is empty without Encounters", function()
    local result = summary({}, 3)
    assert.are.same({ deaths = 0, kills = 0, knownEnemies = 0, top = {}, recent = {}, zones = {} }, result)
  end)

  it("counts every death and Known Enemy over the account", function()
    local result = summary({ encounter("a", 100), encounter("b", 200), encounter("a", 300) }, 3)
    assert.are.equal(3, result.deaths)
    assert.are.equal(2, result.knownEnemies)
  end)

  it("makes the Known Enemy with the most Encounters the Nemesis, first of the top", function()
    local result = summary({ encounter("a", 100), encounter("b", 200), encounter("b", 300) }, 3)
    assert.are.equal("b", result.nemesis.id)
    assert.are.same({ "b", "a" }, ids(result.top))
  end)

  it("breaks a tie in favour of the newest Encounter, whatever the input order", function()
    local encounters = { encounter("a", 100), encounter("b", 300), encounter("a", 200), encounter("b", 50) }
    assert.are.equal("b", summary(encounters, 3).nemesis.id)
    local reversed = { encounters[4], encounters[3], encounters[2], encounters[1] }
    assert.are.equal("b", summary(reversed, 3).nemesis.id)
  end)

  it("keeps at most the requested number of Known Enemies and deaths, newest first", function()
    local encounters = {}
    for i = 1, 5 do
      encounters[i] = encounter("e" .. i, i * 100)
    end
    local result = summary(encounters, 3)
    assert.are.same({ "e5", "e4", "e3" }, ids(result.top))
    assert.are.same({ 500, 400, 300 }, { result.recent[1].time, result.recent[2].time, result.recent[3].time })
    assert.are.equal(5, result.deaths)
  end)

  it("does not change the Encounters it is given", function()
    local encounters = { encounter("a", 300), encounter("b", 100) }
    summary(encounters, 3)
    assert.are.same({ 300, 100 }, { encounters[1].time, encounters[2].time })
  end)

  describe("zones", function()
    ---An Encounter in `zone` (and a subzone), at `time`.
    local function died(zone, time, subzone)
      local result = encounter("a", time)
      result.zone, result.subzone = zone, subzone
      return result
    end

    local function names(zones)
      local result = {}
      for i, entry in ipairs(zones) do
        result[i] = entry.zone .. ":" .. entry.count
      end
      return result
    end

    it("counts the deaths per zone, most first, whatever the subzone", function()
      local result = summary({
        died("Tanaris", 100, "Gadgetzan"),
        died("Feralas", 200),
        died("Tanaris", 300, "Steamwheedle Port"),
      }, 3)
      assert.are.same({ "Tanaris:2", "Feralas:1" }, names(result.zones))
    end)

    it("keeps at most the requested number of zones", function()
      local encounters = {}
      for i, zone in ipairs({ "A", "B", "C", "D" }) do
        encounters[i] = died(zone, i * 100)
      end
      assert.are.equal(3, #summary(encounters, 3).zones)
      assert.are.equal(1, #summary(encounters, 1).zones)
    end)

    it("breaks a tie in favour of the zone with the newest death, whatever the input order", function()
      local encounters = { died("Old", 100), died("New", 300), died("Old", 200), died("New", 50) }
      assert.are.same({ "New:2", "Old:2" }, names(summary(encounters, 3).zones))
      local reversed = { encounters[4], encounters[3], encounters[2], encounters[1] }
      assert.are.same({ "New:2", "Old:2" }, names(summary(reversed, 3).zones))
    end)

    it("leaves out deaths whose zone is unknown, and still counts them as deaths", function()
      local result = summary({ died(nil, 100, "Somewhere"), died("", 200), died("Tanaris", 300) }, 3)
      assert.are.same({ "Tanaris:1" }, names(result.zones))
      assert.are.equal(3, result.deaths)
    end)
  end)

  it("finds the same Nemesis in a Known Enemy list as the Summary does", function()
    local KnownEnemies = loadKnownEnemies()
    local encounters = { encounter("a", 100), encounter("b", 200), encounter("b", 300), encounter("c", 400) }
    local list = KnownEnemies.FromEncounters(encounters)
    assert.are.equal("b", KnownEnemies.Nemesis(list).id)
    assert.is_nil(KnownEnemies.Nemesis({}))
  end)
end)

describe("Domain.KnownEnemies.Streaks", function()
  local MINUTE = 60

  ---One killer's deaths at the given times, in the order given.
  local function deaths(...)
    local result = {}
    for i, time in ipairs({ ... }) do
      result[i] = encounter("Player-1-A", time)
    end
    return result
  end

  local function counts(streaks)
    local result = {}
    for i, streak in ipairs(streaks) do
      result[i] = streak.count
    end
    return result
  end

  it("finds no streak below three deaths", function()
    assert.same({}, loadKnownEnemies().Streaks(deaths(0, MINUTE)))
  end)

  it("groups deaths whose gaps are at most five minutes, the gap itself included", function()
    local streaks = loadKnownEnemies().Streaks(deaths(0, 5 * MINUTE, 10 * MINUTE))

    assert.same({ 3 }, counts(streaks))
    assert.are.equal(0, streaks[1].first)
    assert.are.equal(10 * MINUTE, streaks[1].last)
  end)

  it("breaks a streak at a gap over five minutes", function()
    assert.same({}, loadKnownEnemies().Streaks(deaths(0, 5 * MINUTE + 1, 10 * MINUTE + 2)))
  end)

  it("keeps the streaks apart and lists the newest first, whatever the input order", function()
    local streaks = loadKnownEnemies().Streaks(deaths(2000, 0, 2060, 60, 2120, 120, 1000, 4))

    assert.same({ 3, 4 }, counts(streaks))
    assert.are.equal(2000, streaks[1].first)
    assert.are.equal(0, streaks[2].first)
    assert.are.equal(4, #streaks[2].encounters)
  end)

  it("takes the deaths of the Known Enemy given, so other killers in between never break it", function()
    local others = { encounter("Player-1-B", 30), encounter("Player-1-B", 90) }
    local all =
      { encounter("Player-1-A", 0), others[1], encounter("Player-1-A", 60), others[2], encounter("Player-1-A", 120) }
    local KnownEnemies = loadKnownEnemies()

    assert.same({ 3 }, counts(KnownEnemies.Streaks(KnownEnemies.EncountersOf(all, "Player-1-A"))))
  end)
end)

describe("Domain.KnownEnemies.LongestStreak", function()
  local function deaths(id, ...)
    local result = {}
    for i, time in ipairs({ ... }) do
      result[i] = encounter(id, time)
    end
    return result
  end

  it("is absent without a streak", function()
    local KnownEnemies = loadKnownEnemies()

    assert.is_nil(KnownEnemies.LongestStreak(KnownEnemies.Streaks(deaths("Player-1-A", 0))))
  end)

  it("is the streak with the most deaths, the newest on a tie", function()
    local KnownEnemies = loadKnownEnemies()
    local streaks = KnownEnemies.Streaks(deaths("Player-1-A", 0, 60, 120, 1000, 1060, 1120, 5000, 5060, 5120, 5180))
    local tied = KnownEnemies.Streaks(deaths("Player-1-A", 0, 60, 120, 1000, 1060, 1120))

    assert.are.equal(4, KnownEnemies.LongestStreak(streaks).count)
    assert.are.equal(1000, KnownEnemies.LongestStreak(tied).first)
  end)
end)

describe("Domain.KnownEnemies with kills", function()
  ---A kill of the Known Enemy `id` at `time`.
  local function kill(id, time, zone)
    local result = encounter(id, time)
    result.outcome, result.zone = "kill", zone
    return result
  end

  it("counts deaths and kills apart, and both in the Encounter count", function()
    local list = loadKnownEnemies().FromEncounters({
      encounter("a", 100),
      kill("a", 200),
      kill("a", 300),
    })
    assert.same(
      { 1, 2, 3, 100, 300 },
      { list[1].deaths, list[1].kills, list[1].count, list[1].lastDeathTime, list[1].lastTime }
    )
    assert.equal("kill", list[1].last.outcome)
  end)

  it("leaves the last death time out for a Known Enemy with only kills", function()
    local list = loadKnownEnemies().FromEncounters({ kill("a", 200) })
    assert.same({ 0, 1 }, { list[1].deaths, list[1].kills })
    assert.is_nil(list[1].lastDeathTime)
  end)

  it("sorts by deaths, highest first, ignoring kills", function()
    local KnownEnemies = loadKnownEnemies()
    local list = KnownEnemies.FromEncounters({
      encounter("a", 100),
      kill("a", 110),
      kill("a", 120),
      encounter("b", 200),
      encounter("b", 210),
    })
    assert.same({ "b", "a" }, ids(KnownEnemies.Sort(list, "deaths")))
  end)

  it("ranks the Nemesis and the top by deaths, and leaves out Known Enemies without deaths", function()
    local KnownEnemies = loadKnownEnemies()
    local encounters = {
      encounter("a", 100),
      kill("a", 110),
      kill("a", 120),
      encounter("b", 200),
      encounter("b", 210),
      kill("c", 300),
    }
    local result = KnownEnemies.Summary(encounters, 3)
    assert.equal("b", result.nemesis.id)
    assert.same({ "b", "a" }, ids(result.top))
    assert.equal("b", KnownEnemies.Nemesis(KnownEnemies.FromEncounters(encounters)).id)
    assert.is_nil(KnownEnemies.Nemesis(KnownEnemies.FromEncounters({ kill("c", 300) })))
  end)

  it("breaks a Nemesis tie by the newest death, not the newest kill", function()
    local encounters = { encounter("a", 100), kill("a", 900), encounter("b", 200) }
    assert.equal("b", loadKnownEnemies().Summary(encounters, 3).nemesis.id)
  end)

  it("counts kills apart in the Summary and keeps them out of deaths, recent deaths and zones", function()
    local died = encounter("a", 100)
    died.zone = "Tanaris"
    local result = loadKnownEnemies().Summary({ died, kill("a", 200, "Feralas"), kill("a", 300, "Feralas") }, 3)
    assert.same({ 1, 2, 1 }, { result.deaths, result.kills, result.knownEnemies })
    assert.same({ died }, result.recent)
    assert.same({ { zone = "Tanaris", count = 1, last = 100 } }, result.zones)
  end)

  it("keeps kills out of today's deaths and the last death, not out of the Known Enemies", function()
    local died = encounter("a", 1100)
    local result = loadKnownEnemies().Activity({ died, kill("a", 1200), kill("b", 1300) }, 1000)
    assert.same({ 2, 1 }, { result.knownEnemies, result.today })
    assert.equal(died, result.last)
  end)

  it("finds streaks among deaths only, with kills in between", function()
    local KnownEnemies = loadKnownEnemies()
    local streaks = KnownEnemies.Streaks({
      encounter("a", 0),
      kill("a", 60),
      encounter("a", 120),
      kill("a", 180),
      kill("a", 240),
    })
    assert.same({}, streaks)
    local mixed = { encounter("a", 0), kill("a", 60), encounter("a", 120), encounter("a", 240) }
    local found = KnownEnemies.Streaks(mixed)
    assert.equal(1, #found)
    assert.same({ 3, 0, 240 }, { found[1].count, found[1].first, found[1].last })
  end)

  it("orders a death before a kill at the same time in EncountersOf, whatever the input order", function()
    local KnownEnemies = loadKnownEnemies()
    local died, killed = encounter("a", 100), kill("a", 100)
    for _, input in ipairs({ { died, killed }, { killed, died } }) do
      local ordered = KnownEnemies.EncountersOf(input, "a")
      assert.same({ "death", "kill" }, { ordered[1].outcome, ordered[2].outcome })
    end
  end)
end)
