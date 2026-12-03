-- Package manifest rules: the TOC decides which files ship, plus the licence and
-- `Bindings.xml`, which the client loads by itself and the TOC must not list. Used by
-- scripts/package.sh and scripts/install-dev.sh, and testable under busted.
--
-- Command line (all input passed as arguments, so no file I/O is needed):
--   lua scripts/manifest.lua files <toc-name> <toc-text>   prints one shippable path per line
--   lua scripts/manifest.lua version <toc-text>            prints the TOC's version
--   lua scripts/manifest.lua check <folder> <toc-name> <toc-text> <listing>
--     exits 1, printing one problem per line to stderr, unless <listing> (one archive entry per
--     line) holds exactly the shippable files under <folder>/.

local manifest = {}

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

---Returns the files a TOC lists, in load order, with `/` separators.
---Metadata (`##`), comments (`#`) and blank lines are skipped.
---@param toc string TOC contents.
---@return string[]
function manifest.Files(toc)
  local files = {}
  for _, line in ipairs(lines(toc)) do
    if line ~= "" and line:sub(1, 1) ~= "#" then
      files[#files + 1] = (line:gsub("\\", "/"))
    end
  end
  return files
end

---Returns the value of the TOC's `## Version:` line.
---@param toc string TOC contents.
---@return string|nil
function manifest.Version(toc)
  for _, line in ipairs(lines(toc)) do
    local version = line:match("^##%s*Version:%s*(.-)$")
    if version then
      return version
    end
  end
  return nil
end

---Returns every path that ships: the TOC itself, the licence, the key bindings,
---then the listed files. The client loads `Bindings.xml` from the addon folder
---without a TOC entry, and documents that it must not be listed.
---@param tocName string TOC file name, e.g. `KnownFoes_Forever.toc`.
---@param toc string TOC contents.
---@return string[]
function manifest.Shippable(tocName, toc)
  local paths = { tocName, "LICENSE", "Bindings.xml" }
  for _, file in ipairs(manifest.Files(toc)) do
    paths[#paths + 1] = file
  end
  return paths
end

---Compares an archive listing with the shippable files under `folder/`.
---Directory entries (ending in `/`) are ignored. An empty result means the
---package is valid.
---@param folder string Addon folder name inside the archive.
---@param tocName string TOC file name.
---@param toc string TOC contents.
---@param listing string Archive entries, one per line.
---@return string[] problems In listing order, then missing files, then TOC entries that
---leave the folder or are not Lua or XML.
function manifest.Check(folder, tocName, toc, listing)
  local problems = {}
  local shippable = manifest.Shippable(tocName, toc)
  local expected, seen = {}, {}
  for _, path in ipairs(shippable) do
    expected[path] = true
  end

  local prefix = folder .. "/"
  for _, entry in ipairs(lines(listing)) do
    if entry ~= "" and entry:sub(-1) ~= "/" then
      if entry:sub(1, #prefix) ~= prefix then
        problems[#problems + 1] = "outside " .. prefix .. ": " .. entry
      else
        local path = entry:sub(#prefix + 1)
        if expected[path] then
          seen[path] = true
        else
          problems[#problems + 1] = "extra file: " .. path
        end
      end
    end
  end

  for _, path in ipairs(shippable) do
    if not seen[path] then
      problems[#problems + 1] = "missing file: " .. path
    end
  end
  for _, file in ipairs(manifest.Files(toc)) do
    -- install-dev copies to <folder>/<file>, so a `..` segment or an absolute
    -- path would write outside the addon folder.
    if file:sub(1, 1) == "/" or ("/" .. file .. "/"):find("/%.%./") then
      problems[#problems + 1] = "outside the addon folder: " .. file
    elseif not (file:match("%.lua$") or file:match("%.xml$")) then
      problems[#problems + 1] = "not Lua or XML: " .. file
    end
  end
  return problems
end

local command = ...
if command == "files" then
  local _, tocName, toc = ...
  print(table.concat(manifest.Shippable(tocName, toc), "\n"))
elseif command == "version" then
  local _, toc = ...
  print(manifest.Version(toc) or "")
elseif command == "check" then
  local _, folder, tocName, toc, listing = ...
  local problems = manifest.Check(folder, tocName, toc, listing)
  if #problems > 0 then
    -- io and os are standard Lua 5.1 but absent from the client, so the WoW
    -- annotations do not declare them.
    ---@diagnostic disable-next-line: undefined-global
    io.stderr:write(table.concat(problems, "\n"), "\n")
    ---@diagnostic disable-next-line: undefined-global
    os.exit(1)
  end
end

return manifest
