-- Locale resolution. Pure Lua: the client locale is passed in, so this file
-- calls no client API. Loaded before the locale tables.

local _, ns = ...

---A set of user-facing strings, keyed by string ID.
---@alias KnownFoesStrings table<string, string>

ns.Locale = {}

---Builds the string table for a client locale: every enUS string, replaced by
---the client locale's translation where it has one. A locale with no table
---gets enUS. The source tables are not modified.
---@param locales table<string, KnownFoesStrings> Tables by locale code; must contain `enUS`.
---@param clientLocale string Locale code from the client, such as `"esES"`.
---@return KnownFoesStrings
function ns.Locale.Resolve(locales, clientLocale)
  local strings = {}
  for key, text in pairs(locales.enUS) do
    strings[key] = text
  end
  local translation = locales[clientLocale]
  if translation and clientLocale ~= "enUS" then
    for key, text in pairs(translation) do
      strings[key] = text
    end
  end
  return strings
end
