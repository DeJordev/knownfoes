-- Adds one line to the client's tooltip for a unit that is a Known Enemy:
-- how many times they killed the Character, how many times the Character
-- killed them, and when the last Encounter was. Only the user's own
-- records are shown. It reads the unit's identifier only when it is not secret,
-- and does nothing in an instance or for a Muted Known Enemy.

local _, ns = ...

local Platform = ns.Platform
local FromEncounters = ns.Domain.KnownEnemies.FromEncounters
local Store = ns.Persistence.Store

ns.Recognition = ns.Recognition or {}
ns.Recognition.Tooltip = {}

---Hooks the client's unit tooltips. Call once, at `PLAYER_LOGIN`; the client
---cannot unhook, so the hook checks everything each time.
---@param db KnownFoesDB
---@param prefs KnownFoesCharDB? Read on each hover, so turning tooltips off takes effect at once.
function ns.Recognition.Tooltip.Start(db, prefs)
  -- Known Enemies by identifier, rebuilt on the first hover after the stored
  -- Encounters change.
  ---@type table<string, KnownFoesKnownEnemy>
  local byId = {}
  local indexedRevision = -1

  Platform.OnUnitTooltip(function(tooltip, id)
    if (prefs and not prefs.tooltip) or issecretvalue(id) or type(id) ~= "string" or not Platform.IsOpenWorld() then
      return
    end
    if Store.Revision() ~= indexedRevision then
      byId = {}
      for _, knownEnemy in ipairs(FromEncounters(db.encounters)) do
        byId[knownEnemy.id] = knownEnemy
      end
      indexedRevision = Store.Revision()
    end
    local knownEnemy = byId[id]
    if knownEnemy and not Store.IsMuted(db, id) then
      local ago = ns.UI.AgoText(Platform.Now() - knownEnemy.lastTime)
      local line
      if knownEnemy.kills == 0 then
        line = ns.L.TOOLTIP_UNIT_LINE:format(knownEnemy.deaths, ago)
      elseif knownEnemy.deaths == 0 then
        line = ns.L.TOOLTIP_UNIT_LINE_KILLS_ONLY:format(knownEnemy.kills, ago)
      else
        line = ns.L.TOOLTIP_UNIT_LINE_KILLS:format(knownEnemy.deaths, knownEnemy.kills, ago)
      end
      tooltip:AddLine(line)
      -- The client sized the tooltip before this callback; size it again to fit the line.
      tooltip:Show()
    end
  end)
end
