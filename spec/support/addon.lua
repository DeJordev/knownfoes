-- Test support: loads addon files the way the client does, with the addon name
-- and a shared namespace table as each chunk's varargs.

local support = {}

---Runs each file, in order, with the same namespace table, and returns it.
---@param... string Paths relative to the repository root.
---@return table ns
function support.load(...)
  local ns = {}
  for i = 1, select("#", ...) do
    -- loadfile is standard Lua 5.1 but absent from the client, so the WoW
    -- annotations do not declare it.
    ---@diagnostic disable-next-line: undefined-global
    local chunk = assert(loadfile((select(i, ...))))
    chunk("KnownFoes", ns)
  end
  return ns
end

---A stand-in for a client secret value, and a matching `issecretvalue`.
support.SECRET = setmetatable({}, {
  __tostring = function()
    return "<secret>"
  end,
})

---@param value any
---@return boolean
function support.isSecret(value)
  return value == support.SECRET
end

return support
