-- The `/knownfoes` subcommands: help, stats, mute and unmute. Output goes
-- only to the Character's own chat frame through `print`, never to a channel.
-- None of them opens a window, so mute and unmute work in combat.

local _, ns = ...

local KnownEnemies, Store = ns.Domain.KnownEnemies, ns.Persistence.Store

---Makes typed text safe to print: the chat frame reads a `|` as the start of
---an escape code, such as a colour or a link.
---@param text string
---@return string
local function plain(text)
  return (text:gsub("|", "||"))
end

---Known Enemies of `list` the user means by `text`: those whose full name
---equals it or, failing that, whose name does, ignoring case (`string.lower`:
---ASCII letters only).
---@param list KnownFoesKnownEnemy[]
---@param text string
---@return KnownFoesKnownEnemy[] matches Sorted by full name.
local function find(list, text)
  text = text:lower()
  local byFullName, byName = {}, {}
  for _, knownEnemy in ipairs(list) do
    if KnownEnemies.FullName(knownEnemy):lower() == text then
      byFullName[#byFullName + 1] = knownEnemy
    elseif knownEnemy.name:lower() == text then
      byName[#byName + 1] = knownEnemy
    end
  end
  local matches = #byFullName > 0 and byFullName or byName
  table.sort(matches, function(a, b)
    return KnownEnemies.FullName(a) < KnownEnemies.FullName(b)
  end)
  return matches
end

---Mutes or unmutes the one Known Enemy named `text`. Says why when there is
---none, or several, and then changes nothing.
---@param db KnownFoesDB
---@param muted boolean
---@param text string
local function setMuted(db, muted, text)
  local L = ns.L
  if text == "" then
    print(L.CMD_NAME_NEEDED:format(muted and "mute" or "unmute"))
    return
  end
  local matches = find(KnownEnemies.FromEncounters(db.encounters), text)
  if #matches == 0 then
    print(L.CMD_NO_MATCH:format(plain(text)))
  elseif #matches > 1 then
    local names = {}
    for i, knownEnemy in ipairs(matches) do
      names[i] = KnownEnemies.FullName(knownEnemy)
    end
    print(L.CMD_AMBIGUOUS:format(plain(text), table.concat(names, ", ")))
  else
    Store.SetMuted(db, matches[1].id, muted)
    print((muted and L.CMD_MUTED or L.CMD_UNMUTED):format(KnownEnemies.FullName(matches[1])))
  end
end

---Prints the deaths, the kills, the Known Enemies and the Nemesis's deaths.
---@param db KnownFoesDB
local function stats(db)
  local summary = KnownEnemies.Summary(db.encounters, 0)
  if summary.deaths == 0 and summary.kills == 0 then
    print(ns.L.CMD_STATS_EMPTY)
    return
  end
  print(ns.L.CMD_STATS:format(summary.deaths, summary.kills, summary.knownEnemies))
  local nemesis = summary.nemesis
  if nemesis then
    print(ns.L.CMD_STATS_NEMESIS:format(KnownEnemies.FullName(nemesis), nemesis.deaths))
  end
end

ns.Commands = {}

---Runs `/knownfoes` with `argument`, the rest of the line: nothing toggles the
---history window.
---@param db KnownFoesDB? Nil when the saved data is not understood.
---@param argument string
function ns.Commands.Run(db, argument)
  local L = ns.L
  local word, rest = argument:match("^%s*(%S*)%s*(.-)%s*$")
  word = word:lower()
  if word == "help" then
    print(L.CMD_HELP)
  elseif not db then
    print(L.DATA_UNREADABLE)
  elseif word == "" then
    ns.History.Toggle(db)
  elseif word == "stats" then
    stats(db)
  elseif word == "mute" or word == "unmute" then
    setMuted(db, word == "mute", rest)
  else
    print(L.CMD_UNKNOWN:format(plain(word)))
  end
end
