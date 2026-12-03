-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local manifest = require("scripts.manifest")

local TOC = table.concat({
  "## Interface: 16001",
  "## Title: Known Foes",
  "## Version: 0.1.0",
  "",
  "# Locales first",
  "Locales/enUS.lua",
  "Core.lua",
}, "\n")

describe("manifest.Files", function()
  it("lists the TOC's files in order, skipping metadata, comments and blank lines", function()
    assert.same({ "Locales/enUS.lua", "Core.lua" }, manifest.Files(TOC))
  end)

  it("trims carriage returns and surrounding spaces", function()
    assert.same({ "Core.lua", "UI.xml" }, manifest.Files("  Core.lua \r\nUI.xml\r\n"))
  end)

  it("uses forward slashes for paths written with backslashes", function()
    assert.same({ "Locales/enUS.lua" }, manifest.Files("Locales\\enUS.lua"))
  end)
end)

describe("manifest.Version", function()
  it("returns the TOC's version", function()
    assert.equal("0.1.0", manifest.Version(TOC))
  end)

  it("returns nil when the TOC has no version", function()
    assert.is_nil(manifest.Version("## Title: Known Foes\nCore.lua"))
  end)
end)

describe("manifest.Shippable", function()
  it("ships the TOC, the licence, the key bindings and the listed files", function()
    assert.same(
      { "KnownFoes_Forever.toc", "LICENSE", "Bindings.xml", "Locales/enUS.lua", "Core.lua" },
      manifest.Shippable("KnownFoes_Forever.toc", TOC)
    )
  end)

  it("ships Bindings.xml beside the TOC, which must not list it: the client loads it by itself", function()
    -- `io` is standard Lua 5.1 but absent from the client, like `require`.
    ---@diagnostic disable-next-line: undefined-global
    local file = assert(io.open("KnownFoes_Forever.toc"))
    local toc = file:read("*a")
    file:close()
    for _, path in ipairs(manifest.Files(toc)) do
      assert.are_not.equal("Bindings.xml", path)
    end
  end)
end)

describe("manifest.Check", function()
  local function check(listing)
    return manifest.Check("KnownFoes", "KnownFoes_Forever.toc", TOC, table.concat(listing, "\n"))
  end

  local COMPLETE = {
    "KnownFoes/",
    "KnownFoes/KnownFoes_Forever.toc",
    "KnownFoes/LICENSE",
    "KnownFoes/Bindings.xml",
    "KnownFoes/Core.lua",
    "KnownFoes/Locales/",
    "KnownFoes/Locales/enUS.lua",
  }

  it("accepts a package with exactly the shippable files and their folders", function()
    assert.same({}, check(COMPLETE))
  end)

  it("reports a file the TOC does not ship", function()
    local listing = { "KnownFoes/spec/", "KnownFoes/spec/store_spec.lua", "KnownFoes/README.md" }
    for _, entry in ipairs(COMPLETE) do
      listing[#listing + 1] = entry
    end
    assert.same({ "extra file: spec/store_spec.lua", "extra file: README.md" }, check(listing))
  end)

  it("reports a shippable file that is missing", function()
    local listing = {}
    for _, entry in ipairs(COMPLETE) do
      if entry ~= "KnownFoes/Core.lua" then
        listing[#listing + 1] = entry
      end
    end
    assert.same({ "missing file: Core.lua" }, check(listing))
  end)

  it("reports an entry outside the addon folder", function()
    local listing = { "Core.lua" }
    for _, entry in ipairs(COMPLETE) do
      listing[#listing + 1] = entry
    end
    assert.same({ "outside KnownFoes/: Core.lua" }, check(listing))
  end)

  it("reports a TOC entry that leaves the addon folder", function()
    local toc = "Core.lua\n../Other/Evil.lua\nLib/../../Evil.lua\n/abs/Evil.lua"
    local listing = {
      "KnownFoes/KnownFoes_Forever.toc",
      "KnownFoes/LICENSE",
      "KnownFoes/Bindings.xml",
      "KnownFoes/Core.lua",
      "KnownFoes/../Other/Evil.lua",
      "KnownFoes/Lib/../../Evil.lua",
      "KnownFoes//abs/Evil.lua",
    }
    assert.same({
      "outside the addon folder: ../Other/Evil.lua",
      "outside the addon folder: Lib/../../Evil.lua",
      "outside the addon folder: /abs/Evil.lua",
    }, manifest.Check("KnownFoes", "KnownFoes_Forever.toc", toc, table.concat(listing, "\n")))
  end)

  it("accepts XML files listed in the TOC", function()
    local toc = "Core.lua\nUI/Frames.xml"
    local listing = {
      "KnownFoes/KnownFoes_Forever.toc",
      "KnownFoes/LICENSE",
      "KnownFoes/Bindings.xml",
      "KnownFoes/Core.lua",
      "KnownFoes/UI/Frames.xml",
    }
    assert.same({}, manifest.Check("KnownFoes", "KnownFoes_Forever.toc", toc, table.concat(listing, "\n")))
  end)

  it("reports a TOC entry that is not Lua or XML", function()
    local toc = "Core.lua\nnotes.txt"
    local listing = {
      "KnownFoes/KnownFoes_Forever.toc",
      "KnownFoes/LICENSE",
      "KnownFoes/Bindings.xml",
      "KnownFoes/Core.lua",
      "KnownFoes/notes.txt",
    }
    assert.same(
      { "not Lua or XML: notes.txt" },
      manifest.Check("KnownFoes", "KnownFoes_Forever.toc", toc, table.concat(listing, "\n"))
    )
  end)
end)
