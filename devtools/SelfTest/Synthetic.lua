-- A synthetic history for measuring the copy at its largest. Each Encounter has
-- the shape of a manually attributed death, the one with the most stored facts,
-- and a different enemy player, so no name is shared: the worst case for memory.
-- Zones repeat, as they do in play.

local _, host = ...

local CLASSES = { "WARRIOR", "ROGUE", "MAGE", "PRIEST", "HUNTER", "WARLOCK", "DRUID", "SHAMAN", "PALADIN" }
local RACES = { "Orc", "Scourge", "Tauren", "Troll", "BloodElf" }
local ZONES = { "Stranglethorn Vale", "Hillsbrad Foothills", "Arathi Highlands", "Tanaris", "Feralas" }

---@param index integer
---@return KnownFoesEncounter encounter Deterministic in `index`.
local function encounter(index)
  return {
    outcome = "death",
    time = 1790000000 + index * 60 + 0.25,
    zone = ZONES[index % #ZONES + 1],
    subzone = "Subzone " .. index % 50,
    character = { name = "Characterone", surname = "Surnameone", level = 30 + index % 30 },
    enemy = {
      id = ("Player-0000-%08X"):format(index),
      idKind = "guid",
      name = "Enemyplayer" .. index,
      surname = "Surname" .. index,
      class = CLASSES[index % #CLASSES + 1],
      race = RACES[index % #RACES + 1],
      level = 40 + index % 21,
    },
    provenance = {
      time = "observed",
      zone = "observed",
      subzone = "observed",
      ["character.name"] = "observed",
      ["character.surname"] = "observed",
      ["character.level"] = "observed",
      ["enemy.id"] = "user",
      ["enemy.name"] = "user",
      ["enemy.surname"] = "user",
      ["enemy.class"] = "observed",
      ["enemy.race"] = "observed",
      ["enemy.level"] = "observed",
    },
  }
end

---@param count integer
---@return KnownFoesDB history With `count` Encounters, oldest first.
function host.SyntheticHistory(count)
  local encounters = {}
  for index = 1, count do
    encounters[index] = encounter(index)
  end
  return { schema = 1, encounters = encounters }
end
