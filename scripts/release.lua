-- Release metadata helpers: validates release tags, reads CurseForge project
-- ID and interface versions from the TOC, and extracts release notes from
-- CHANGELOG.md. Used by the release workflow, and testable under busted.
--
-- Command line (all exit 1 with an error on stderr when invalid):
--   lua scripts/release.lua tag <tag>
--   lua scripts/release.lua project-id <toc-file>
--   lua scripts/release.lua interfaces <toc-file>
--   lua scripts/release.lua changelog <changelog-file> <version>

local release = {}

local function trim(text)
  return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function lines(text)
  local result = {}
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    result[#result + 1] = trim(line)
  end
  return result
end

local function rawLines(text)
  local result = {}
  for line in (text:gsub("\r\n", "\n"):gsub("\r", "\n") .. "\n"):gmatch("([^\n]*)\n") do
    result[#result + 1] = line
  end
  return result
end

local function escapePattern(text)
  return (text:gsub("[%(%)%.%%%+%-%*%?%[%]%^%$]", "%%%1"))
end

---Validates a strict stable semver release tag (`vX.Y.Z`).
---@param tag string|nil
---@return string|nil version
---@return string|nil err
function release.ValidateTag(tag)
  if type(tag) ~= "string" then
    return nil, "tag must be a string"
  end
  local version = tag:match("^v(%d+%.%d+%.%d+)$")
  if not version then
    return nil, "tag must match vX.Y.Z: " .. tag
  end
  return version, nil
end

---Extracts the numeric `## X-Curse-Project-ID:` value from a TOC string.
---@param toc string
---@return string|nil projectId
---@return string|nil err
function release.ProjectId(toc)
  for _, line in ipairs(lines(toc)) do
    local value = line:match("^##%s*X%-Curse%-Project%-ID:%s*(.-)$")
    if value ~= nil then
      value = trim(value)
      if value:match("^%d+$") then
        return value, nil
      end
      return nil, "invalid ## X-Curse-Project-ID in KnownFoes_Forever.toc: " .. value
    end
  end
  return nil, "missing ## X-Curse-Project-ID in KnownFoes_Forever.toc"
end

---Converts `## Interface:` entries in a TOC string into CurseForge patch strings.
---@param toc string
---@return string[]|nil versions
---@return string|nil err
function release.Interfaces(toc)
  local result = {}
  local seen = {}
  local foundHeader = false

  for _, line in ipairs(lines(toc)) do
    local raw = line:match("^##%s*Interface:%s*(.-)$")
    if raw ~= nil then
      foundHeader = true
      for token in (raw .. ","):gmatch("([^,]*),") do
        local entry = trim(token)
        if entry == "" or not entry:match("^%d+$") then
          return nil, "invalid ## Interface entry: " .. entry
        end
        local num = tonumber(entry)
        if not num or num < 10000 then
          return nil, "invalid ## Interface number: " .. entry
        end
        local major = math.floor(num / 10000)
        local minor = math.floor((num % 10000) / 100)
        local patch = num % 100
        local version = string.format("%d.%d.%d", major, minor, patch)
        if not seen[version] then
          seen[version] = true
          result[#result + 1] = version
        end
      end
    end
  end

  if not foundHeader or #result == 0 then
    return nil, "missing ## Interface in KnownFoes_Forever.toc"
  end
  return result, nil
end

---Extracts the Keep-a-Changelog section body for `version`.
---@param markdown string
---@param version string
---@return string|nil notes
---@return string|nil err
function release.Changelog(markdown, version)
  if type(version) ~= "string" or version == "" then
    return nil, "version must not be empty"
  end

  local headingPattern = "^##%s*%[" .. escapePattern(version) .. "%](.*)$"
  local capturing = false
  local body = {}

  for _, line in ipairs(rawLines(markdown)) do
    if not capturing then
      local suffix = line:match(headingPattern)
      if suffix ~= nil then
        local trimmedSuffix = trim(suffix)
        if trimmedSuffix == "" or trimmedSuffix:sub(1, 1) == "-" then
          capturing = true
        end
      end
    else
      if line:match("^##%s+") or line:match("^%[[^%]]+%]:%s+") then
        break
      end
      body[#body + 1] = line
    end
  end

  if not capturing then
    return nil, "missing changelog section for version " .. version
  end

  local first, last = 1, #body
  while first <= last and trim(body[first]) == "" do
    first = first + 1
  end
  while last >= first and trim(body[last]) == "" do
    last = last - 1
  end

  if first > last then
    return nil, "empty changelog section for version " .. version
  end

  local sliced = {}
  for i = first, last do
    sliced[#sliced + 1] = body[i]
  end
  return table.concat(sliced, "\n"), nil
end

local function fail(message)
  -- `io` and `os` are standard Lua 5.1 but absent from the client, so the WoW
  -- annotations do not declare them.
  ---@diagnostic disable-next-line: undefined-global
  io.stderr:write("release: ", message, "\n")
  ---@diagnostic disable-next-line: undefined-global
  os.exit(1)
end

local function readFile(path)
  ---@diagnostic disable-next-line: undefined-global
  local file, err = io.open(path, "rb")
  if not file then
    fail(err or ("could not open " .. tostring(path)))
    return ""
  end
  local content = file:read("*a")
  file:close()
  return content
end

local command = ...
if command == "tag" then
  local _, tag = ...
  local version, err = release.ValidateTag(tag)
  if not version then
    fail(err)
  else
    print(version)
  end
elseif command == "project-id" then
  local _, tocFile = ...
  if not tocFile then
    fail("usage: release.lua project-id <toc-file>")
  else
    local projectId, err = release.ProjectId(readFile(tocFile))
    if not projectId then
      fail(err)
    else
      print(projectId)
    end
  end
elseif command == "interfaces" then
  local _, tocFile = ...
  if not tocFile then
    fail("usage: release.lua interfaces <toc-file>")
  else
    local versions, err = release.Interfaces(readFile(tocFile))
    if not versions then
      fail(err)
    else
      print(table.concat(versions, ","))
    end
  end
elseif command == "changelog" then
  local _, changelogFile, version = ...
  if not changelogFile or not version then
    fail("usage: release.lua changelog <changelog-file> <version>")
  else
    local notes, err = release.Changelog(readFile(changelogFile), version)
    if not notes then
      fail(err)
    else
      print(notes)
    end
  end
end

return release
