-- Recognition Alert rules. Pure Lua: the caller reads the client and
-- passes plain values, the current time and the combat state in.

local _, ns = ...

local Secret = ns.Domain.Secret

-- at most one alert per Known Enemy in this many seconds.
local THROTTLE = 300
-- a sighting held during combat is dropped when combat ends later than
-- this many seconds after it, as it is probably no longer relevant.
local HOLD_LIMIT = 60
-- Known Enemies alerted within this many seconds of the first one share
-- one alert.
local GROUP_WINDOW = 2

---What the client says about a visible unit. Values may be secret.
---@class KnownFoesSighting
---@field id string? The unit's GUID; nil when there is no unit.
---@field isPlayer boolean
---@field isEnemy boolean Hostile to the Character.
---@field class string? Class file token, such as `"MAGE"`.
---@field name string? Name; read for the recent sightings.
---@field surname string?
---@field race string? Race file token, such as `"Orc"`.
---@field level integer? Below 1 when the client does not show it (`??`).

---A Recognition Alert to show now.
---@class KnownFoesAlert
---@field knownEnemy KnownFoesKnownEnemy
---@field class string? From the unit, else the stored one; nil when unknown.
---@field since number Seconds since the Known Enemy's last Encounter.

---The alerts shown as one: the first Known Enemy to be alerted and those
---alerted within `GROUP_WINDOW` seconds after it, in that order.
---@class KnownFoesAlertGroup
---@field alerts KnownFoesAlert[]
---@field at number When the first one was alerted.
---@field extended boolean This call added to a group already on screen, so the sound has played.

---@class KnownFoesRecognitionOptions
---@field lookup fun(id: string): KnownFoesKnownEnemy? The Known Enemy with this identifier, if any.
---@field isMuted fun(id: string): boolean
---@field isSecret KnownFoesIsSecret
---@field cooldown (fun(): number)? Minimum seconds between alerts for the same Known Enemy; defaults to 300.

---Decides when a sighting becomes a Recognition Alert. State lives in memory
---for the session: throttle times, the sightings held in combat and the
---group being shown.
---Its fields are internal; use the methods.
---@class KnownFoesRecognizer
---@field options KnownFoesRecognitionOptions
---@field alertedAt table<string, number> Time of the last alert per Known Enemy.
---@field held { knownEnemy: KnownFoesKnownEnemy, class: string?, at: number }[] In sighting order, one per Known Enemy.
---@field group KnownFoesAlertGroup? The latest group, whether or not it is still open.
local Recognizer = {}
Recognizer.__index = Recognizer

ns.Domain.Recognition = {}

---@param options KnownFoesRecognitionOptions
---@return KnownFoesRecognizer
function ns.Domain.Recognition.New(options)
  return setmetatable({ options = options, alertedAt = {}, held = {} }, Recognizer)
end

---@param self KnownFoesRecognizer
---@return number
local function cooldownSeconds(self)
  return self.options.cooldown and self.options.cooldown() or THROTTLE
end

---@param self KnownFoesRecognizer
---@param id string
---@param now number
---@return boolean
local function isThrottled(self, id, now)
  local last = self.alertedAt[id]
  return last ~= nil and now - last < cooldownSeconds(self)
end

---@param self KnownFoesRecognizer
---@param knownEnemy KnownFoesKnownEnemy
---@param class string?
---@param now number
---@return KnownFoesAlert
local function alert(self, knownEnemy, class, now)
  local throttle = cooldownSeconds(self)
  for otherId, at in pairs(self.alertedAt) do
    if now - at >= throttle then
      self.alertedAt[otherId] = nil
    end
  end
  self.alertedAt[knownEnemy.id] = now
  return { knownEnemy = knownEnemy, class = class or knownEnemy.class, since = now - knownEnemy.lastTime }
end

---Adds an alert to the open group, or starts a new one.
---@param self KnownFoesRecognizer
---@param first KnownFoesAlert
---@param now number
---@return KnownFoesAlertGroup
local function join(self, first, now)
  local group = self.group
  if group and now - group.at < GROUP_WINDOW then
    group.alerts[#group.alerts + 1] = first
    group.extended = true
  else
    group = { alerts = { first }, at = now, extended = false }
    self.group = group
  end
  return group
end

---Handles a unit that became visible (nameplate, target or mouseover). In
---combat a relevant sighting is held with the others and nothing is returned.
---@param sighting KnownFoesSighting
---@param now number Seconds since the epoch, the clock Encounter times use.
---@param inCombat boolean
---@return KnownFoesAlert? alert To show now.
---@return KnownFoesAlertGroup? group The alerts to show as one, this one last.
function Recognizer:Sighted(sighting, now, inCombat)
  local options = self.options
  if Secret.Contains(sighting, options.isSecret) then
    return nil
  end
  local id = sighting.id
  if type(id) ~= "string" or not (sighting.isPlayer and sighting.isEnemy) then
    return nil
  end
  local knownEnemy = options.lookup(id)
  if not knownEnemy or options.isMuted(id) or isThrottled(self, id, now) then
    return nil
  end
  if inCombat then
    for _, held in ipairs(self.held) do
      if held.knownEnemy.id == id then
        held.class, held.at = sighting.class, now
        return nil
      end
    end
    self.held[#self.held + 1] = { knownEnemy = knownEnemy, class = sighting.class, at = now }
    return nil
  end
  local shown = alert(self, knownEnemy, sighting.class, now)
  return shown, join(self, shown, now)
end

---Handles the end of combat: returns the held sightings that are recent
---enough and whose Known Enemy is still not Muted, as one group. Either way
---nothing stays held.
---@param now number
---@return KnownFoesAlert? alert The first of the group.
---@return KnownFoesAlertGroup? group To show now.
function Recognizer:CombatEnded(now)
  local held = self.held
  self.held = {}
  local alerts = {}
  for _, entry in ipairs(held) do
    if now - entry.at <= HOLD_LIMIT and not self.options.isMuted(entry.knownEnemy.id) then
      alerts[#alerts + 1] = alert(self, entry.knownEnemy, entry.class, now)
    end
  end
  if #alerts == 0 then
    return nil
  end
  self.group = { alerts = alerts, at = now, extended = false }
  return alerts[1], self.group
end

---Chooses the alerts of a group to name: the Nemesis first, then the others
---in the order they were alerted, at most `limit` in all.
---@param alerts KnownFoesAlert[] Not changed.
---@param nemesisId string? Identifier of the Nemesis, if it is among them.
---@param limit integer
---@return KnownFoesAlert[] shown
---@return integer more How many were left out.
function ns.Domain.Recognition.Order(alerts, nemesisId, limit)
  local shown = {}
  for _, each in ipairs(alerts) do
    if each.knownEnemy.id == nemesisId then
      shown[1] = each
    end
  end
  for _, each in ipairs(alerts) do
    if #shown < limit and each ~= shown[1] then
      shown[#shown + 1] = each
    end
  end
  return shown, #alerts - #shown
end

---@alias KnownFoesAgoUnit "now"|"minutes"|"hours"|"days"

---Splits an elapsed time into the largest whole unit, rounded down. Under a
---minute, or negative (clock change), is `"now"`.
---@param seconds number
---@return KnownFoesAgoUnit unit
---@return integer? amount Absent for `"now"`.
function ns.Domain.Recognition.Ago(seconds)
  if seconds < 60 then
    return "now"
  elseif seconds < 3600 then
    return "minutes", math.floor(seconds / 60)
  elseif seconds < 86400 then
    return "hours", math.floor(seconds / 3600)
  end
  return "days", math.floor(seconds / 86400)
end
