-- First file of the self-test addon. It collects the product's files, which the
-- generator wraps so they run only inside a test run, and protects the real
-- addon's saved data.
--
-- The self-test declares the product's SavedVariables names, so the client keeps
-- its copy's data in the self-test's own file. If the real addon is enabled too,
-- the client still assigns those globals when it loads this addon, and the real
-- addon would then save them over its history at logout. SavedVariables of this
-- addon are not loaded while this file runs, so any of those globals already set
-- is the real addon's, and is put back once the client has loaded them.

local addonName, host = ...

---The copy's files, in load order. Each takes the addon name and a namespace.
---@type (fun(addonName: string, ns: table))[]
host.files = {}

---@param chunk fun(addonName: string, ns: table)
function host.Add(chunk)
  host.files[#host.files + 1] = chunk
end

local real = { KnownFoesDB = KnownFoesDB, KnownFoesCharDB = KnownFoesCharDB }

-- Registered only beside the real addon. The self-test's other events belong to
-- a run (`Run.lua`) or a measurement (`Perf.lua`).
if next(real) then
  local frame = CreateFrame("Frame") --[[@as Frame]]
  frame:SetScript("OnEvent", function(self, _, loaded)
    if loaded == addonName then
      self:UnregisterEvent("ADDON_LOADED")
      for name, value in pairs(real) do
        _G[name] = value
      end
    end
  end)
  frame:RegisterEvent("ADDON_LOADED")
end
