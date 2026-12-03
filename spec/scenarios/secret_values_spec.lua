-- The client may keep any value secret. Neither recording nor recognition may
-- fail on one, store it, or act on a unit it cannot read in full.

-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local simulator = require("spec.support.client")

local UNIT_READS = {
  "UnitClass",
  "UnitGUID",
  "UnitIsEnemy",
  "UnitIsPlayer",
  "UnitLevel",
  "UnitName",
  "UnitRace",
}

describe("With secret values", function()
  local client, enemy

  before_each(function()
    client = simulator.start()
    enemy = simulator.enemy()
  end)

  describe("recording a death", function()
    -- Without any of these there is no Encounter to build.
    local needed = { "GetRealZoneText", "GetSubZoneText", "IsInInstance", "UnitGUID", "UnitLevel", "UnitName" }
    for _, read in ipairs(needed) do
      it("stores nothing when " .. read .. " is secret", function()
        client:see(enemy)
        client:makeSecret(read)
        client:die({ recap = enemy })

        assert.equal(0, #client:encounters())
        client:reload()
      end)
    end

    for _, read in ipairs({ "C_DeathRecap.GetRecapEvents", "C_DeathRecap.GetRecapLink" }) do
      it("asks for the killer when " .. read .. " is secret", function()
        client:see(enemy)
        client:makeSecret(read)
        client:die({ recap = enemy })

        assert.equal(0, #client:encounters())
        assert.is_true(client:shows("Who killed you?"))
      end)
    end

    for _, read in ipairs({ "UnitClass", "UnitIsEnemy", "UnitIsPlayer", "UnitRace" }) do
      it("takes no facts from a sighting when " .. read .. " is secret", function()
        client:makeSecret(read)
        client:see(enemy)
        client:die({ recap = enemy })

        local stored = client:encounters()[1].enemy
        assert.same({}, { stored.class, stored.race, stored.level })
        client:reload()
      end)
    end

    it("records nothing picked while the zone is secret", function()
      client:see(enemy)
      client:makeSecret("GetRealZoneText")
      client:die()
      client:click(enemy.name)

      assert.equal(0, #client:encounters())
    end)
  end)

  describe("recognising a Known Enemy", function()
    for _, read in ipairs(UNIT_READS) do
      it("ignores a unit when " .. read .. " is secret", function()
        client:die({ recap = enemy })
        client:makeSecret(read)
        client:see(enemy)

        assert.is_false(client:shows("Known Enemy"))
        assert.is_nil(client:encounters()[1].enemy.class)
        client:die()
        assert.is_false(client:shows("Who killed you?"))
      end)
    end

    it("listens for nobody while the instance state is secret", function()
      client:die({ recap = enemy })
      client:makeSecret("IsInInstance")
      client:leaveInstance()
      client:see(enemy)

      assert.is_false(client:shows("Known Enemy"))
    end)
  end)
end)
