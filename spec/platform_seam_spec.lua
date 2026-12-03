-- Client events must be subscribed to through `Platform`, so a scripted
-- platform can stand in for the client. Luacheck enforces the same for client
-- reads (see `.luacheckrc`), but it cannot see frame methods.

-- `require` and `io` are standard Lua 5.1 but absent from the client, so the
-- WoW annotations do not declare them.
---@diagnostic disable-next-line: undefined-global
local manifest = require("scripts.manifest")

local function read(path)
  ---@diagnostic disable-next-line: undefined-global
  local file = assert(io.open(path))
  local text = file:read("*a")
  file:close()
  return text
end

describe("Platform seam", function()
  it("is the only place that registers client events", function()
    local offenders = {}
    for _, path in ipairs(manifest.Files(read("KnownFoes_Forever.toc"))) do
      if not path:match("^Platform/") then
        local source = read(path)
        if source:find("Register%a*Events?%f[%A]") then
          offenders[#offenders + 1] = path
        end
      end
    end
    assert.same({}, offenders)
  end)
end)
