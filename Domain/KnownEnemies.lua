-- Known Enemy queries over the stored Encounters. Pure Lua.

local _, ns = ...

---One Known Enemy as the history window lists it. Derived from the
---Encounters each time; never stored.
---@class KnownFoesKnownEnemy
---@field id string The Enemy Player's identifier (`KnownFoesEnemy.id`).
---@field name string From the newest Encounter.
---@field surname string? From the newest Encounter; absent when unknown.
---@field class string? From the newest Encounter; absent when unknown.
---@field count integer Number of Encounters.
---@field lastTime number Time of the newest Encounter.
---@field last KnownFoesEncounter The newest Encounter, for where it happened.
---@field note string? The user's personal note, set by whoever builds the list from
---the stored notes; `FromEncounters` leaves it out.

---What the minimap tooltip says about the history.
---@class KnownFoesActivity
---@field knownEnemies integer Number of Known Enemies.
---@field today integer Deaths since the start of today.
---@field last KnownFoesEncounter? The newest Encounter; absent with no history.

---What the history window's Summary shows. Derived from the Encounters
---each time; never stored.
---@class KnownFoesSummary
---@field deaths integer Number of Encounters, across the account.
---@field knownEnemies integer Number of Known Enemies.
---@field nemesis KnownFoesKnownEnemy? The first of `top`; absent with no history.
---@field top KnownFoesKnownEnemy[] The Known Enemies with the most Encounters, Nemesis first.
---@field recent KnownFoesEncounter[] The newest Encounters, newest first.
---@field zones KnownFoesZoneDeaths[] The zones with the most deaths, most first.

---How many deaths happened in one zone. The subzone is not part of it:
---it is often missing and splits a zone into many one-death entries.
---@class KnownFoesZoneDeaths
---@field zone string
---@field count integer
---@field last number Time of the newest death there; it breaks a tie.

---Several deaths to one Known Enemy close together. Derived from the
---Encounters each time; never stored. It says nothing about why: the client
---does not show whether the killer waited at the corpse.
---@class KnownFoesStreak
---@field count integer Number of deaths, at least `STREAK_MIN`.
---@field first number Time of the oldest death.
---@field last number Time of the newest death.
---@field encounters KnownFoesEncounter[] The deaths, oldest first.

---@alias KnownFoesKnownEnemySort "last"|"count"|"name"

ns.Domain.KnownEnemies = {}

---Groups Encounters by Enemy Player. Name, surname and class come from each
---enemy's newest Encounter, since names and classes can change over time.
---@param encounters KnownFoesEncounter[] In any order.
---@return KnownFoesKnownEnemy[] list In no particular order; use `Sort`.
function ns.Domain.KnownEnemies.FromEncounters(encounters)
  local list, byId = {}, {}
  for _, encounter in ipairs(encounters) do
    local enemy = encounter.enemy
    local known = byId[enemy.id]
    if not known then
      known = { id = enemy.id, count = 0 }
      byId[enemy.id] = known
      list[#list + 1] = known
    end
    known.count = known.count + 1
    if not known.lastTime or encounter.time > known.lastTime then
      known.lastTime, known.last = encounter.time, encounter
      known.name, known.surname, known.class = enemy.name, enemy.surname, enemy.class
    end
  end
  return list
end

---Returns an Enemy Player's name and surname as shown to the user.
---@param enemy KnownFoesKnownEnemy|KnownFoesEnemy|KnownFoesSeenEnemy
---@return string
function ns.Domain.KnownEnemies.FullName(enemy)
  if enemy.surname then
    return enemy.name .. " " .. enemy.surname
  end
  return enemy.name
end

local fullName = ns.Domain.KnownEnemies.FullName

---Returns a new list with the Known Enemies whose name or surname contains
---`text`, or whose note does, as plain text, ignoring case and surrounding spaces. Blank text keeps
---them all. Case folding is `string.lower`: ASCII letters only.
---@param list KnownFoesKnownEnemy[]
---@param text string
---@return KnownFoesKnownEnemy[]
function ns.Domain.KnownEnemies.Search(list, text)
  local needle = text:match("^%s*(.-)%s*$"):lower()
  local result = {}
  for _, knownEnemy in ipairs(list) do
    if
      needle == ""
      or fullName(knownEnemy):lower():find(needle, 1, true)
      or (knownEnemy.note and knownEnemy.note:lower():find(needle, 1, true))
    then
      result[#result + 1] = knownEnemy
    end
  end
  return result
end

---@param a KnownFoesKnownEnemy
---@param b KnownFoesKnownEnemy
---@return boolean
local function byName(a, b)
  local nameA, nameB = fullName(a):lower(), fullName(b):lower()
  if nameA ~= nameB then
    return nameA < nameB
  end
  return a.id < b.id
end

---@type table<KnownFoesKnownEnemySort, fun(a: KnownFoesKnownEnemy, b: KnownFoesKnownEnemy): boolean>
local comparators = {
  last = function(a, b)
    if a.lastTime ~= b.lastTime then
      return a.lastTime > b.lastTime
    end
    return byName(a, b)
  end,
  count = function(a, b)
    if a.count ~= b.count then
      return a.count > b.count
    end
    return byName(a, b)
  end,
  name = byName,
}

---Sorts in place: `"last"` newest first, `"count"` highest first, `"name"` A
---to Z ignoring case. Ties fall back to name, then identifier, so the order
---never depends on the input order.
---@param list KnownFoesKnownEnemy[]
---@param by KnownFoesKnownEnemySort
---@return KnownFoesKnownEnemy[] list The same table.
function ns.Domain.KnownEnemies.Sort(list, by)
  table.sort(list, comparators[by])
  return list
end

---Returns a new list with one Known Enemy's Encounters, newest first.
---Two of them never share a time: that would be the same death.
---@param encounters KnownFoesEncounter[] In any order; not changed.
---@param id string The Enemy Player's identifier.
---@return KnownFoesEncounter[]
function ns.Domain.KnownEnemies.EncountersOf(encounters, id)
  local result = {}
  for _, encounter in ipairs(encounters) do
    if encounter.enemy.id == id then
      result[#result + 1] = encounter
    end
  end
  table.sort(result, function(a, b)
    return a.time > b.time
  end)
  return result
end

---Counts Known Enemies and today's deaths and finds the last death, over the
---whole account.
---@param encounters KnownFoesEncounter[] In any order; not changed.
---@param todayStart number Epoch seconds at which today began for the user.
---@return KnownFoesActivity
function ns.Domain.KnownEnemies.Activity(encounters, todayStart)
  local seen = {}
  local activity = { knownEnemies = 0, today = 0 }
  for _, encounter in ipairs(encounters) do
    local id = encounter.enemy.id
    if not seen[id] then
      seen[id] = true
      activity.knownEnemies = activity.knownEnemies + 1
    end
    if encounter.time >= todayStart then
      activity.today = activity.today + 1
    end
    if not activity.last or encounter.time > activity.last.time then
      activity.last = encounter
    end
  end
  return activity
end

---Orders Known Enemies by Encounters, then by the newest Encounter. Muted ones
---count, so the order never depends on mutes. The first is the Nemesis.
---@param a KnownFoesKnownEnemy
---@param b KnownFoesKnownEnemy
---@return boolean
local function byRank(a, b)
  if a.count ~= b.count then
    return a.count > b.count
  end
  if a.lastTime ~= b.lastTime then
    return a.lastTime > b.lastTime
  end
  return a.id < b.id
end

---Finds the Nemesis: the Known Enemy with the most Encounters, ties going to
---the one with the newest Encounter.
---@param list KnownFoesKnownEnemy[] In any order; not changed.
---@return KnownFoesKnownEnemy? nemesis Absent when the list is empty.
function ns.Domain.KnownEnemies.Nemesis(list)
  local nemesis
  for _, knownEnemy in ipairs(list) do
    if not nemesis or byRank(knownEnemy, nemesis) then
      nemesis = knownEnemy
    end
  end
  return nemesis
end

---Builds the Summary over the whole account.
---@param encounters KnownFoesEncounter[] In any order; not changed.
---@param limit integer How many Known Enemies and deaths to keep.
---@return KnownFoesSummary
function ns.Domain.KnownEnemies.Summary(encounters, limit)
  local list = ns.Domain.KnownEnemies.FromEncounters(encounters)
  table.sort(list, byRank)
  local summary = { deaths = #encounters, knownEnemies = #list, nemesis = list[1], top = {}, recent = {} }
  for i = 1, math.min(limit, #list) do
    summary.top[i] = list[i]
  end
  local newest = {}
  for i, encounter in ipairs(encounters) do
    newest[i] = encounter
  end
  table.sort(newest, function(a, b)
    return a.time > b.time
  end)
  for i = 1, math.min(limit, #newest) do
    summary.recent[i] = newest[i]
  end
  summary.zones = ns.Domain.KnownEnemies.Zones(encounters, limit)
  return summary
end

---The zones with the most deaths. A death with no known zone is left out.
---@param encounters KnownFoesEncounter[] In any order; not changed.
---@param limit integer How many zones to keep.
---@return KnownFoesZoneDeaths[] zones Most deaths first; the newest death wins a tie, then the name.
function ns.Domain.KnownEnemies.Zones(encounters, limit)
  local byZone, zones = {}, {}
  for _, encounter in ipairs(encounters) do
    local zone = encounter.zone
    if zone and zone ~= "" then
      local entry = byZone[zone]
      if not entry then
        entry = { zone = zone, count = 0, last = encounter.time }
        byZone[zone] = entry
        zones[#zones + 1] = entry
      end
      entry.count = entry.count + 1
      entry.last = math.max(entry.last, encounter.time)
    end
  end
  table.sort(zones, function(a, b)
    if a.count ~= b.count then
      return a.count > b.count
    end
    if a.last ~= b.last then
      return a.last > b.last
    end
    return a.zone < b.zone
  end)
  for i = #zones, limit + 1, -1 do
    zones[i] = nil
  end
  return zones
end

-- A streak is at least this many deaths, each at most this many seconds after
-- the one before.
local STREAK_MIN, STREAK_GAP = 3, 5 * 60

---Finds the streaks among one Known Enemy's Encounters. Deaths to other
---killers in between do not matter, since only this Enemy Player's are given.
---@param encounters KnownFoesEncounter[] One Known Enemy's, in any order; not changed.
---@return KnownFoesStreak[] streaks Newest first; empty without a streak.
function ns.Domain.KnownEnemies.Streaks(encounters)
  local oldestFirst = {}
  for i, encounter in ipairs(encounters) do
    oldestFirst[i] = encounter
  end
  table.sort(oldestFirst, function(a, b)
    return a.time < b.time
  end)

  local streaks, run = {}, {}
  local function close()
    if #run >= STREAK_MIN then
      table.insert(streaks, 1, { count = #run, first = run[1].time, last = run[#run].time, encounters = run })
    end
    run = {}
  end
  for _, encounter in ipairs(oldestFirst) do
    if #run > 0 and encounter.time - run[#run].time > STREAK_GAP then
      close()
    end
    run[#run + 1] = encounter
  end
  close()
  return streaks
end

---Picks the streak with the most deaths, the newest on a tie.
---@param streaks KnownFoesStreak[] As `Streaks` returns them.
---@return KnownFoesStreak? longest Absent when there are none.
function ns.Domain.KnownEnemies.LongestStreak(streaks)
  local longest
  for _, streak in ipairs(streaks) do
    if not longest or streak.count > longest.count then
      longest = streak
    end
  end
  return longest
end
