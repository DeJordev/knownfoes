-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local support = require("spec.support.addon")

local function loadRecap()
  return support.load("Domain/Secret.lua", "Domain/Recap.lua").Domain.Recap
end

describe("Domain.Recap.IdFromLink", function()
  it("reads the recap ID from a death recap link", function()
    assert.are.equal(2, loadRecap().IdFromLink("|cff71d5ff|Hdeath:2|h[Has muerto.]|h|r", support.isSecret))
  end)

  it("gives nil for a missing, malformed or secret link", function()
    local Recap = loadRecap()
    assert.is_nil(Recap.IdFromLink(nil, support.isSecret))
    assert.is_nil(Recap.IdFromLink("[Has muerto.]", support.isSecret))
    assert.is_nil(Recap.IdFromLink(support.SECRET, support.isSecret))
  end)
end)
