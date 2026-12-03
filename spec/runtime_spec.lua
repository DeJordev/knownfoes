-- The WoW client embeds PUC Lua 5.1 (not LuaJIT), so the tests run on the same.
describe("test runtime", function()
  it("is PUC Lua 5.1", function()
    assert.are.equal("Lua 5.1", _VERSION)
    assert.is_nil(rawget(_G, "jit"))
  end)
end)
