-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local release = require("scripts.release")
---@diagnostic disable-next-line: undefined-global
local manifest = require("scripts.manifest")

local function readWorkingFile(path)
  -- `io` is standard Lua 5.1 but absent from the client, like `require`.
  ---@diagnostic disable-next-line: undefined-global
  local file = assert(io.open(path, "rb"))
  local content = file:read("*a")
  file:close()
  return content
end

describe("release.ValidateTag", function()
  it("accepts stable semver tags prefixed with v", function()
    assert.equal("0.1.0", release.ValidateTag("v0.1.0"))
    assert.equal("12.34.56", release.ValidateTag("v12.34.56"))
  end)

  it("rejects tags without v, pre-releases, incomplete versions and branches", function()
    for _, bad in ipairs({ "0.1.0", "v0.1.0-beta.1", "v0.1", "main", "", nil }) do
      local version, err = release.ValidateTag(bad)
      assert.is_nil(version)
      assert.is_string(err)
    end
  end)
end)

describe("release.ProjectId", function()
  it("extracts the numeric CurseForge project ID", function()
    local toc = "## Title: Known Foes\n## X-Curse-Project-ID: 1853915\nCore.lua"
    assert.equal("1853915", release.ProjectId(toc))
  end)

  it("trims CRLF and surrounding whitespace", function()
    local toc = "## X-Curse-Project-ID:   1853915  \r\nCore.lua\r\n"
    assert.equal("1853915", release.ProjectId(toc))
  end)

  it("rejects missing or non-numeric project IDs", function()
    local missing, missingErr = release.ProjectId("## Title: Known Foes\nCore.lua")
    assert.is_nil(missing)
    assert.is_string(missingErr)

    local invalid, invalidErr = release.ProjectId("## X-Curse-Project-ID: abc123\nCore.lua")
    assert.is_nil(invalid)
    assert.is_string(invalidErr)
  end)
end)

describe("release.Interfaces", function()
  it("converts a single interface number to a patch version", function()
    local versions, err = release.Interfaces("## Interface: 16001\nCore.lua")
    assert.is_nil(err)
    assert.same({ "1.60.1" }, versions)
  end)

  it("supports comma-separated interfaces, deduplicates and trims CRLF", function()
    local versions, err = release.Interfaces("## Interface: 16001, 16002 , 16001 \r\nCore.lua\r\n")
    assert.is_nil(err)
    assert.same({ "1.60.1", "1.60.2" }, versions)
  end)

  it("rejects missing, non-numeric or malformed interface numbers", function()
    for _, toc in ipairs({
      "## Title: Known Foes\nCore.lua",
      "## Interface: \nCore.lua",
      "## Interface: 16001, forever\nCore.lua",
      "## Interface: 999\nCore.lua",
    }) do
      local versions, err = release.Interfaces(toc)
      assert.is_nil(versions)
      assert.is_string(err)
    end
  end)
end)

describe("release.Changelog", function()
  local SAMPLE = table.concat({
    "# Changelog",
    "",
    "## [Unreleased]",
    "",
    "## [0.2.0] - 2026-12-15",
    "",
    "### Added",
    "",
    "- Feature A; keeps semicolons intact.",
    "",
    "## [0.1.0]",
    "",
    "First release.",
    "",
    "### Added",
    "",
    "- Initial release.",
    "",
    "[0.2.0]: https://example.com/0.2.0",
    "[0.1.0]: https://example.com/0.1.0",
  }, "\n")

  it("extracts a dated section up to the next heading and trims outer blank lines", function()
    local notes, err = release.Changelog(SAMPLE, "0.2.0")
    assert.is_nil(err)
    assert.equal("### Added\n\n- Feature A; keeps semicolons intact.", notes)
  end)

  it("extracts the last section before link definitions or EOF", function()
    local notes, err = release.Changelog(SAMPLE, "0.1.0")
    assert.is_nil(err)
    assert.equal("First release.\n\n### Added\n\n- Initial release.", notes)

    local atEof = release.Changelog("## [0.1.0]\r\n\r\nOnly line.\r\n", "0.1.0")
    assert.equal("Only line.", atEof)
  end)

  it("rejects missing or empty sections", function()
    local missing, missingErr = release.Changelog(SAMPLE, "9.9.9")
    assert.is_nil(missing)
    assert.is_string(missingErr)

    local empty, emptyErr = release.Changelog(SAMPLE, "Unreleased")
    assert.is_nil(empty)
    assert.is_string(emptyErr)
  end)
end)

describe("working tree release metadata", function()
  it("has valid CurseForge project ID, Forever interface and changelog notes for the TOC version", function()
    local toc = readWorkingFile("KnownFoes_Forever.toc")
    local changelog = readWorkingFile("CHANGELOG.md")

    local projectId, idErr = release.ProjectId(toc)
    assert.is_nil(idErr)
    assert.equal("1853915", projectId)

    local interfaces, ifErr = release.Interfaces(toc)
    assert.is_nil(ifErr)
    assert.same({ "1.60.1" }, interfaces)

    local version = assert(manifest.Version(toc))
    local notes, notesErr = release.Changelog(changelog, version)
    assert.is_nil(notesErr)
    assert.is_true(#notes > 0)
  end)
end)
