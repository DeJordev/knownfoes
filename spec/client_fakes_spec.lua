-- The simulated client must fake every client global the addon is allowed to
-- use, as listed in `.luacheckrc`, and nothing else.

-- `require`, `loadfile` and `setfenv` are standard Lua 5.1 but absent from or
-- restricted in the client.
---@diagnostic disable-next-line: undefined-global
local simulator = require("spec.support.client")

---@return table config `.luacheckrc` as luacheck sees it.
local function luacheckConfig()
  local config = {
    files = setmetatable({}, {
      __index = function(files, path)
        files[path] = {}
        return files[path]
      end,
    }),
  }
  ---@diagnostic disable-next-line: undefined-global
  local chunk = assert(loadfile(".luacheckrc"))
  setfenv(chunk, config)
  chunk()
  return config
end

---@return table<string, true> names Every global in the config's `read_globals` lists
---for the addon; the development tools' lists are not the addon's.
local function allowedReads()
  local config = luacheckConfig()
  local names = {}
  local lists = { config.read_globals }
  for path, options in pairs(config.files) do
    if path ~= "devtools/" then
      lists[#lists + 1] = options.read_globals
    end
  end
  for _, list in ipairs(lists) do
    for key, value in pairs(list) do
      names[type(key) == "number" and value or key] = true
    end
  end
  -- Written to as well as read, so listed with the writable globals.
  names.SlashCmdList = true
  return names
end

---@param set table<string, any>
---@param other table<string, any>
---@return string[]
local function missingFrom(set, other)
  local missing = {}
  for name in pairs(set) do
    if other[name] == nil then
      missing[#missing + 1] = name
    end
  end
  table.sort(missing)
  return missing
end

describe("Simulated client fakes", function()
  local faked = simulator.fakedGlobals()

  it("cover every client global the addon may read", function()
    assert.same({}, missingFrom(allowedReads(), faked))
  end)

  it("let a scenario make every read of client state secret", function()
    local client = simulator.start()
    local refused = {}
    -- These only register a callback; whether the identifier they pass on is
    -- secret is up to the scenario (`hoverUnit`).
    local hooks = { Enum = true, TooltipDataProcessor = true }
    for _, name in ipairs(luacheckConfig().files["Platform/"].read_globals) do
      local read = not hooks[name] and client:global(name) or {}
      local reads = {}
      if type(read) == "table" then
        for member in pairs(read) do
          reads[#reads + 1] = name .. "." .. member
        end
      else
        reads[1] = name
      end
      for _, full in ipairs(reads) do
        if not pcall(client.makeSecret, client, full) then
          refused[#refused + 1] = full
        end
      end
    end
    table.sort(refused)

    assert.same({}, refused)
  end)

  it("include nothing the addon may not read, apart from print", function()
    local allowed = allowedReads()
    allowed.print = true

    assert.same({}, missingFrom(faked, allowed))
  end)
end)
