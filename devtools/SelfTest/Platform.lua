-- The scripted platform: stands in for `Platform/Client.lua` in the self-test's
-- copy of the addon. It reads nothing from the client and registers no client
-- event. A test sets what the game would report in `ns.Script` and fires the
-- events itself.

local _, ns = ...

---What the scripted game reports, and the copy's event subscriptions.
---@class SelfTestScript
---@field locale string Set before the copy's files run.
---@field now integer Seconds since the epoch; set before the copy's files run.
---@field inCombat boolean
---@field openWorld boolean
---@field units table<string, KnownFoesSighting> Visible units by token.
---@field death KnownFoesDeath? What the next death reads.
---@field kill { playerGUID: string, zone: string, subzone: string, character: KnownFoesCharacter }? What the next
---killing blow reads.
---@field unitTooltip fun(tooltip: GameTooltip, id: string?)? The copy's unit tooltip handler, for a test to call.
local Script = ns.Script
Script.inCombat, Script.openWorld, Script.units = false, true, {}

---Handlers by event, in subscription order.
---@type table<string, KnownFoesEventHandler[]>
local subscribers = {}

---@param event string
---@param handler KnownFoesEventHandler
---@return integer? index
local function indexOf(event, handler)
  for i, subscribed in ipairs(subscribers[event] or {}) do
    if subscribed == handler then
      return i
    end
  end
  return nil
end

---Calls every handler subscribed to `event`, as the client would.
---@param event FrameEvent
---@param... any The event's arguments.
function Script.Fire(event, ...)
  local handlers = { unpack(subscribers[event] or {}) }
  for _, handler in ipairs(handlers) do
    if indexOf(event, handler) then
      handler(event, ...)
    end
  end
end

---@diagnostic disable: duplicate-set-field
ns.Platform = {}

---@param event FrameEvent
---@param handler KnownFoesEventHandler
function ns.Platform.On(event, handler)
  if not indexOf(event, handler) then
    subscribers[event] = subscribers[event] or {}
    table.insert(subscribers[event], handler)
  end
end

---@param event FrameEvent
---@param handler KnownFoesEventHandler
function ns.Platform.Off(event, handler)
  local index = indexOf(event, handler)
  if index then
    table.remove(subscribers[event], index)
  end
end

---@return string
function ns.Platform.Locale()
  return Script.locale
end

---@return integer
function ns.Platform.Now()
  return Script.now
end

---@return boolean
function ns.Platform.InCombat()
  return Script.inCombat
end

---The scripted day begins at midnight UTC.
---@return integer
function ns.Platform.TodayStart()
  return Script.now - Script.now % 86400
end

---@return boolean
function ns.Platform.IsOpenWorld()
  return Script.openWorld
end

---@return KnownFoesDeath
function ns.Platform.ReadDeath()
  return assert(Script.death, "no death is scripted")
end

---@return { playerGUID: string, zone: string, subzone: string, character: KnownFoesCharacter }
function ns.Platform.ReadKill()
  return assert(Script.kill, "no kill is scripted")
end

---@param unit UnitToken
---@return KnownFoesSighting
function ns.Platform.ReadSighting(unit)
  return Script.units[unit] or { isPlayer = false, isEnemy = false }
end

---Keeps the handler in `Script.unitTooltip` for a test to call; the copy hooks no client tooltip.
---@param handler fun(tooltip: GameTooltip, id: string?)
function ns.Platform.OnUnitTooltip(handler)
  Script.unitTooltip = handler
end
