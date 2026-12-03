-- Builds the self-test addon from the product's TOC: a copy of the product whose
-- files run only when the harness asks, with the scripted platform in place of
-- `Platform/Client.lua`. Used by scripts/install-selftest.sh, and testable under
-- busted. Run from the repository root.
--
-- Command line:
--   lua scripts/selftest.lua paths <toc-text> <build>         prints one generated path per line
--   lua scripts/selftest.lua content <toc-text> <build> <path> prints that file's contents

-- `require` and `io` are standard Lua 5.1 but absent from the client, so the
-- WoW annotations do not declare them.
---@diagnostic disable-next-line: undefined-global
local manifest = require("scripts.manifest")

local selftest = {}

local TOC_NAME = "KnownFoesSelfTest_Forever.toc"
local SOURCE = "devtools/SelfTest/"
local PLATFORM = "Platform/Client.lua"

---@class SelfTestFile
---@field path string Relative to the addon's folder.
---@field content string

---Makes a file register itself with the harness instead of running at load. The
---opening goes on the first line, so errors keep the source's line numbers.
---@param source string
---@return string
local function deferred(source)
  return "local _, host =...; host.Add(function(...) " .. source .. "\nend)\n"
end

---@param toc string The product TOC.
---@param key string
---@return string
local function metadata(toc, key)
  return (assert(toc:match("## " .. key .. ":%s*([^\r\n]*)"), "the TOC has no " .. key))
end

---Returns the self-test addon's files, the TOC first and then in load order.
---Only the product's Interface, Version and SavedVariables carry over: the copy
---declares the same SavedVariables names, which the client keeps in the
---self-test's own file.
---@param toc string The product TOC.
---@param read fun(path: string): string Reads a file of the repository.
---@param build string Identifies the source the copy is made from.
---@return SelfTestFile[]
function selftest.Generate(toc, read, build)
  local files, listed = {}, {}
  local function add(path, content)
    files[#files + 1] = { path = path, content = content }
    listed[#listed + 1] = path
  end
  local function harness(name, content)
    add("SelfTest/" .. name, content or read(SOURCE .. name))
  end

  harness("Load.lua")
  harness("Build.lua", ("local _, host =...\nhost.build = %q\n"):format(build))
  local replaced = false
  for _, path in ipairs(manifest.Files(toc)) do
    if path == PLATFORM then
      harness("Platform.lua", deferred(read(SOURCE .. "Platform.lua")))
      replaced = true
    else
      assert(not path:match("^Platform/"), "no scripted stand-in for " .. path)
      add(path, deferred(read(path)))
    end
  end
  assert(replaced, "the TOC does not list " .. PLATFORM)
  harness("Loop.lua")
  harness("Checks.lua")
  harness("Surfaces.lua")
  harness("Animation.lua")
  harness("Probes.lua")
  harness("Run.lua")
  harness("Synthetic.lua")
  -- Last: the load time it measures starts when it has run.
  harness("Perf.lua")

  local header = {
    "## Interface: " .. metadata(toc, "Interface"),
    "## Title: Known Foes Self-Test",
    "## Notes: Development tool. Runs a copy of Known Foes against invented players.",
    "## Version: " .. metadata(toc, "Version"),
    "## SavedVariables: " .. metadata(toc, "SavedVariables") .. ", KnownFoesSelfTestDB",
    "## SavedVariablesPerCharacter: " .. metadata(toc, "SavedVariablesPerCharacter"),
    "",
  }
  for _, path in ipairs(listed) do
    header[#header + 1] = path
  end
  table.insert(files, 1, { path = TOC_NAME, content = table.concat(header, "\n") .. "\n" })
  return files
end

local command = ...
if command == "paths" or command == "content" then
  local _, toc, build, wanted = ...
  local function read(path)
    ---@diagnostic disable-next-line: undefined-global
    local file = assert(io.open(path, "rb"))
    local text = file:read("*a")
    file:close()
    return text
  end
  for _, file in ipairs(selftest.Generate(toc, read, build)) do
    if command == "paths" then
      print(file.path)
    elseif file.path == wanted then
      ---@diagnostic disable-next-line: undefined-global
      io.write(file.content)
    end
  end
end

return selftest
