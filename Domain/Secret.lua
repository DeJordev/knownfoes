-- Secret value checks. Pure Lua: the client's `issecretvalue` is passed in.
--
-- The client marks some values as secret. Comparing, indexing or measuring one
-- raises an error, and SavedVariables may not hold one. Every value from
-- the client is checked here before any other use.

local _, ns = ...

ns.Domain = ns.Domain or {}

---Tells whether a value is secret; the client's `issecretvalue`.
---@alias KnownFoesIsSecret fun(value: any): boolean

ns.Domain.Secret = {}

---Tells whether `value`, or any key or value nested in it, is secret. Each
---value is tested before its type is looked at.
---@param value any
---@param isSecret KnownFoesIsSecret
---@return boolean
function ns.Domain.Secret.Contains(value, isSecret)
  if isSecret(value) then
    return true
  end
  if type(value) == "table" then
    for key, nested in pairs(value) do
      if isSecret(key) or ns.Domain.Secret.Contains(nested, isSecret) then
        return true
      end
    end
  end
  return false
end
