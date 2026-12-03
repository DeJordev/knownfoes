-- `require` and `loadstring` are standard Lua 5.1 but absent from or restricted
-- in the client.
---@diagnostic disable-next-line: undefined-global
local selftest = require("scripts.selftest")

local TOC = table.concat({
  "## Interface: 16001",
  "## Title: Known Foes",
  "## Version: 0.1.0",
  "## SavedVariables: KnownFoesDB",
  "## SavedVariablesPerCharacter: KnownFoesCharDB",
  "## AddonCompartmentFunc: KnownFoes_OnAddonCompartmentClick",
  "",
  "Locales/Locale.lua",
  "Platform/Client.lua",
  "Core.lua",
}, "\n")

local SOURCES = {
  ["Locales/Locale.lua"] = "-- Locales.\nlocal _, ns = ...\nns.first = true",
  ["Core.lua"] = "local addonName, ns = ...\nns.name = addonName -- last line",
  ["devtools/SelfTest/Load.lua"] = "-- load",
  ["devtools/SelfTest/Platform.lua"] = "local _, ns = ...\nns.scripted = true",
  ["devtools/SelfTest/Loop.lua"] = "-- loop",
  ["devtools/SelfTest/Checks.lua"] = "-- checks",
  ["devtools/SelfTest/Surfaces.lua"] = "-- surfaces",
  ["devtools/SelfTest/Animation.lua"] = "-- animation",
  ["devtools/SelfTest/Probes.lua"] = "-- probes",
  ["devtools/SelfTest/Run.lua"] = "-- run",
  ["devtools/SelfTest/Synthetic.lua"] = "-- synthetic",
  ["devtools/SelfTest/Perf.lua"] = "-- perf",
}

local function read(path)
  return assert(SOURCES[path], "unexpected read of " .. path)
end

---@return table<string, string> files Generated contents by path.
---@return string[] paths In generation order.
local function generate(toc)
  local files, paths = {}, {}
  for _, file in ipairs(selftest.Generate(toc or TOC, read, "abc1234")) do
    files[file.path] = file.content
    paths[#paths + 1] = file.path
  end
  return files, paths
end

describe("self-test generator", function()
  it("lists the harness around the product files, with the scripted platform in place of the real one", function()
    local files = generate()

    local listed = {}
    for line in files["KnownFoesSelfTest_Forever.toc"]:gmatch("[^\n]+") do
      if line:sub(1, 1) ~= "#" then
        listed[#listed + 1] = line
      end
    end
    assert.same({
      "SelfTest/Load.lua",
      "SelfTest/Build.lua",
      "Locales/Locale.lua",
      "SelfTest/Platform.lua",
      "Core.lua",
      "SelfTest/Loop.lua",
      "SelfTest/Checks.lua",
      "SelfTest/Surfaces.lua",
      "SelfTest/Animation.lua",
      "SelfTest/Probes.lua",
      "SelfTest/Run.lua",
      "SelfTest/Synthetic.lua",
      "SelfTest/Perf.lua",
    }, listed)
    assert.is_nil(files["Platform/Client.lua"])
  end)

  it("declares the product's SavedVariables and its own, and no compartment entry", function()
    local toc = generate()["KnownFoesSelfTest_Forever.toc"]

    assert.truthy(toc:find("## Interface: 16001\n", 1, true))
    assert.truthy(toc:find("## Version: 0.1.0\n", 1, true))
    assert.truthy(toc:find("## SavedVariables: KnownFoesDB, KnownFoesSelfTestDB\n", 1, true))
    assert.truthy(toc:find("## SavedVariablesPerCharacter: KnownFoesCharDB\n", 1, true))
    assert.is_nil(toc:find("AddonCompartment", 1, true))
  end)

  it("generates every file its TOC lists", function()
    local files, paths = generate()

    for line in files["KnownFoesSelfTest_Forever.toc"]:gmatch("[^\n]+") do
      if line:sub(1, 1) ~= "#" then
        assert.is_string(files[line])
      end
    end
    assert.equal(14, #paths)
  end)

  it("defers each product file until the harness runs it, keeping its line numbers", function()
    local files = generate()
    local added = {}
    local host = {
      Add = function(chunk)
        added[#added + 1] = chunk
      end,
    }

    for _, path in ipairs({ "Locales/Locale.lua", "SelfTest/Platform.lua", "Core.lua" }) do
      ---@diagnostic disable-next-line: undefined-global
      assert(loadstring(files[path], path))("KnownFoesSelfTest", host)
    end

    assert.equal(3, #added)
    local ns = {}
    for _, chunk in ipairs(added) do
      chunk("KnownFoes", ns)
    end
    assert.same({ first = true, scripted = true, name = "KnownFoes" }, ns)
    assert.truthy(files["Core.lua"]:match("^[^\n]*local addonName, ns = %.%.%.\n"))
  end)

  it("records which build the copy was made from", function()
    local host = {}

    ---@diagnostic disable-next-line: undefined-global
    assert(loadstring(generate()["SelfTest/Build.lua"]))("KnownFoesSelfTest", host)

    assert.equal("abc1234", host.build)
  end)

  it("refuses a product whose platform it cannot replace", function()
    assert.has_error(function()
      generate((TOC:gsub("Platform/Client.lua\n", "")))
    end, "the TOC does not list Platform/Client.lua")
    assert.has_error(function()
      generate(TOC .. "\nPlatform/Extra.lua")
    end, "no scripted stand-in for Platform/Extra.lua")
  end)
end)
