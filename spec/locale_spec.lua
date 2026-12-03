-- Loads an addon file the way the client does: with the addon name and the
-- shared namespace table as the chunk's varargs.
local function loadAddonFile(path, ns)
  -- loadfile is standard Lua 5.1 but absent from the client, so the WoW
  -- annotations do not declare it.
  ---@diagnostic disable-next-line: undefined-global
  local chunk = assert(loadfile(path))
  chunk("KnownFoes", ns)
end

local SHIPPED = { "enUS", "esES", "esMX", "deDE", "frFR", "itIT", "ptBR", "ruRU", "koKR", "zhCN", "zhTW" }

local function loadLocales()
  local ns = {}
  loadAddonFile("Locales/Locale.lua", ns)
  for _, code in ipairs(SHIPPED) do
    loadAddonFile("Locales/" .. code .. ".lua", ns)
  end
  return ns
end

describe("Locale.Resolve", function()
  local locales = {
    enUS = { GREETING = "Hello", FAREWELL = "Goodbye" },
    esES = { GREETING = "Hola" },
  }

  it("uses the client locale when it has a translation", function()
    local L = loadLocales().Locale.Resolve(locales, "esES")
    assert.are.equal("Hola", L.GREETING)
  end)

  it("falls back to enUS for a key the client locale lacks", function()
    local L = loadLocales().Locale.Resolve(locales, "esES")
    assert.are.equal("Goodbye", L.FAREWELL)
  end)

  it("uses enUS for a locale without a table", function()
    local L = loadLocales().Locale.Resolve(locales, "deDE")
    assert.are.equal("Hello", L.GREETING)
    assert.are.equal("Goodbye", L.FAREWELL)
  end)

  it("does not change the source tables", function()
    loadLocales().Locale.Resolve(locales, "esES")
    assert.is_nil(locales.esES.FAREWELL)
    assert.are.equal("Hello", locales.enUS.GREETING)
  end)
end)

local function sortedKeys(strings)
  local keys = {}
  for key in pairs(strings) do
    keys[#keys + 1] = key
  end
  table.sort(keys)
  return keys
end

describe("shipped locales", function()
  it("every shipped locale has exactly the enUS keys", function()
    local locales = loadLocales().locales
    local expected = sortedKeys(locales.enUS)
    for _, code in ipairs(SHIPPED) do
      assert.are.same(expected, sortedKeys(locales[code]), code)
    end
  end)

  it("are non-empty strings", function()
    for code, strings in pairs(loadLocales().locales) do
      for key, text in pairs(strings) do
        assert.are.equal("string", type(text), code .. "." .. key)
        assert.is_true(#text > 0)
      end
    end
  end)

  it("preserve format specifiers from enUS", function()
    local function specifiers(text)
      local found = {}
      for spec in text:gmatch("%%[sd]") do
        found[#found + 1] = spec
      end
      return found
    end
    local locales = loadLocales().locales
    for code, strings in pairs(locales) do
      if code ~= "enUS" then
        for key, text in pairs(locales.enUS) do
          if key ~= "DATE_FORMAT" then
            assert.are.same(specifiers(text), specifiers(strings[key]), code .. "." .. key)
          end
        end
      end
    end
  end)
end)
