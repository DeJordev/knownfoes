-- Revenge kills: a killing blow the Character lands on a Known Enemy in the
-- open world is recorded as a Kill Encounter, silently. Nobody else's kill,
-- and no kill of anyone who is not already a Known Enemy, is recorded.

-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local simulator = require("spec.support.client")

describe("Revenge kills", function()
  local client, enemy

  before_each(function()
    client = simulator.start()
    enemy = simulator.enemy({ class = "ROGUE", race = "Orc", level = 22 })
    client:die({ recap = enemy })
    client:advance(600)
  end)

  ---@return KnownFoesEncounter[]
  local function kills()
    local result = {}
    for _, encounter in ipairs(client:encounters()) do
      if encounter.outcome == "kill" then
        result[#result + 1] = encounter
      end
    end
    return result
  end

  it("records a killing blow on a Known Enemy, with its time and place, and keeps it after a reload", function()
    client:travel("Duskwood", "Raven Hill")
    client:see(enemy)
    client:advance(5)
    client:kill(enemy)
    client:reload()

    local recorded = kills()
    assert.equal(1, #recorded)
    local kill = recorded[1]
    assert.same(
      { client.now, "Duskwood", "Raven Hill", client.character.name, client.character.level },
      { kill.time, kill.zone, kill.subzone, kill.character.name, kill.character.level }
    )
    assert.same({ enemy.guid, enemy.name, enemy.surname, "ROGUE", "Orc", 22 }, {
      kill.enemy.id,
      kill.enemy.name,
      kill.enemy.surname,
      kill.enemy.class,
      kill.enemy.race,
      kill.enemy.level,
    })
    for _, path in ipairs({ "enemy.id", "time", "zone", "subzone", "character.name", "character.level" }) do
      assert.equal("observed", kill.provenance[path], path)
    end
    assert.equal(3, client:global("KnownFoesDB").schema)
  end)

  it("records it silently: no alert, no sound and nothing in chat", function()
    local sounds = client:soundCount()
    client:kill(enemy)

    assert.equal(1, #kills())
    assert.is_false(client:shows("Known Enemy"))
    assert.equal(sounds, client:soundCount())
    assert.same({}, client.printed)
  end)

  it(
    "takes the enemy's facts from the stored Encounter when the victim was not seen, leaving the level unknown",
    function()
      client:kill(enemy)

      local kill = kills()[1]
      assert.same({ enemy.name, "inferred" }, { kill.enemy.name, kill.provenance["enemy.name"] })
      assert.is_nil(kill.enemy.level)
    end
  )

  it("records nothing for the kill of a player who is not a Known Enemy, or of an NPC", function()
    client:kill(simulator.enemy())
    client:kill(simulator.enemy({ guid = "Creature-0-1-0-1-1562-0000000001", isPlayer = false }))

    assert.same({}, kills())
    assert.equal(1, #client:encounters())
  end)

  it("records nothing when someone else lands the killing blow", function()
    client:kill(enemy, { by = simulator.character() })

    assert.same({}, kills())
  end)

  it("records nothing in an instance, and records again outside", function()
    client:enterInstance()
    client:kill(enemy)
    assert.same({}, kills())

    client:leaveInstance()
    client:kill(enemy)
    assert.equal(1, #kills())
  end)

  it("records nothing when the event's identifiers are secret", function()
    client:kill(enemy, { secret = true })

    assert.same({}, kills())
  end)

  for _, read in ipairs({ "UnitGUID", "UnitName", "UnitLevel", "GetRealZoneText", "GetSubZoneText", "IsInInstance" }) do
    it("records nothing when " .. read .. " is secret", function()
      client:makeSecret(read)
      client:kill(enemy)

      assert.same({}, kills())
      client:reload()
    end)
  end

  it("records a kill reported twice within two seconds once", function()
    client:kill(enemy)
    client:advance(2)
    client:kill(enemy)
    assert.equal(1, #kills())

    client:advance(1)
    client:kill(enemy)
    assert.equal(2, #kills())
  end)

  it("keeps a Known Enemy whose deaths fell out of the capped history, with its kills, mute and note", function()
    client:kill(enemy)
    local saved = client:global("KnownFoesDB")
    saved.muted = { [enemy.guid] = true }
    saved.notes = { [enemy.guid] = "Ganks at the docks" }
    for i = 1, 1998 do
      client:advance(1)
      client:die({ recap = simulator.enemy({ name = "Filler" .. i }) })
    end
    assert.equal(2000, #client:encounters())

    client:advance(1)
    client:die({ recap = simulator.enemy({ name = "Last" }) })
    client:reload()

    assert.equal(1, #kills())
    assert.equal("kill", client:encounters()[1].outcome)
    local db = client:global("KnownFoesDB")
    assert.is_true(db.muted[enemy.guid])
    assert.equal("Ganks at the docks", db.notes[enemy.guid])

    client:advance(1)
    client:kill(enemy)
    local encounters = client:encounters()
    assert.same({ "kill", enemy.guid }, { encounters[#encounters].outcome, encounters[#encounters].enemy.id })
  end)
end)

describe("Seeing revenge kills", function()
  local client, vexa, morg

  before_each(function()
    client = simulator.start()
    vexa = simulator.enemy({ name = "Vexa", surname = "Thorn", class = "ROGUE" })
    morg = simulator.enemy({ name = "Morg", surname = "Stone" })
    -- Vexa: two deaths and two kills. Morg: three deaths, the newest Encounter.
    for _, killer in ipairs({ vexa, vexa, morg, morg }) do
      client:advance(60)
      client:die({ recap = killer })
    end
    client:advance(60)
    client:kill(vexa)
    client:advance(60)
    client:kill(vexa)
    client:advance(60)
    client:die({ recap = morg })
  end)

  ---@return string[] names The listed Known Enemies, top first.
  local function listed()
    local names = {}
    for i, row in ipairs(client:rows()) do
      names[i] = row[1]
    end
    return names
  end

  ---@param texts string[]
  ---@param text string
  local function contains(texts, text)
    for _, each in ipairs(texts) do
      if each == text then
        return true
      end
    end
    return false
  end

  it("lists the deaths and the kills of each Known Enemy in their own columns", function()
    client:slash("/knownfoes")

    -- The class is unknown: neither enemy was seen before the deaths.
    assert.same({
      { "Morg Stone", "Unknown", "3", "0", "01/15/27 08:07" },
      { "Vexa Thorn", "Unknown", "2", "2", "01/15/27 08:06" },
    }, client:rows())
  end)

  it("sorts by deaths, not by deaths and kills together", function()
    client:advance(60)
    client:kill(vexa)
    client:slash("/knownfoes")
    assert.same({ "Vexa Thorn", "Morg Stone" }, listed())

    client:click("Deaths")

    assert.same({ "Morg Stone", "Vexa Thorn" }, listed())
  end)

  it("sorts by the newest Encounter of either outcome", function()
    client:advance(60)
    client:kill(vexa)
    client:slash("/knownfoes")
    client:click("Name")
    client:click("Last encounter")

    assert.same({ "Vexa Thorn", "Morg Stone" }, listed())
  end)

  it("shows both totals in the Summary, and only deaths in who killed you most", function()
    client:slash("/knownfoes")

    assert.is_true(client:shows("Deaths: 5 · Kills: 2"))
    assert.is_true(client:shows("Morg Stone · 3"))
    assert.is_true(client:shows("Vexa Thorn · 2"))
  end)

  it("says the outcome of each Encounter in words, with no streak on a kill", function()
    for _ = 1, 3 do
      client:advance(60)
      client:die({ recap = vexa })
    end
    client:slash("/knownfoes")
    client:click("Vexa Thorn")

    local rows = client:rows()
    assert.equal(7, #rows)
    assert.same({ "01/15/27 08:10", "Death" }, { rows[1][1], rows[1][2] })
    assert.is_true(contains(rows[1], "×3"))
    assert.same({ "01/15/27 08:06", "Kill" }, { rows[4][1], rows[4][2] })
    assert.is_false(contains(rows[4], "×3"))
  end)

  it("counts every Encounter, kills included, when asking to delete a Known Enemy", function()
    client:slash("/knownfoes")
    client:click("Vexa Thorn")
    client:click("Delete")

    assert.is_true(client:shows("Delete Vexa Thorn and all their Encounters (4)?"))
  end)

  it("alerts with the deaths alone while the Character has no kill of the Known Enemy", function()
    client:advance(600)
    client:see(morg)

    assert.is_true(client:shows(" · Deaths: 3 · Last: 10 min ago"))
  end)

  it("alerts with deaths and kills, even when the kills match the deaths", function()
    client:advance(600)
    client:see(vexa)

    assert.is_true(client:shows("Rogue · Deaths: 2, Kills: 2 · 11 min ago"))
  end)

  it("speaks the client's language", function()
    client = simulator.start({ locale = "esES" })
    client:die({ recap = vexa })
    client:advance(60)
    client:kill(vexa)
    client:advance(600)
    client:see(vexa)
    assert.is_true(client:shows("Pícaro · Muertes: 1, Bajas: 1 · hace 10 min"))

    client:slash("/knownfoes")
    assert.is_true(client:shows("Muertes: 1 · Bajas: 1"))
    local row = client:rows()[1]
    assert.same({ "Vexa Thorn", "Pícaro", "1", "1" }, { row[1], row[2], row[3], row[4] })
    client:click("Vexa Thorn")
    assert.same({ "Baja", "Muerte" }, { client:rows()[1][2], client:rows()[2][2] })
  end)
end)
