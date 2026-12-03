-- Geometry of a point on a circle around a centre, used to keep the minimap
-- button on the minimap's edge. Pure Lua.

local _, ns = ...

ns.Domain.Ring = {}

---Returns the direction of an offset from the centre, in degrees
---counterclockwise from the right.
---@param x number Offset to the right.
---@param y number Offset upwards.
---@return number angle From 0 up to, not including, 360.
function ns.Domain.Ring.Angle(x, y)
  local angle = math.deg(math.atan2(y, x)) % 360
  -- A tiny negative angle rounds up to 360 itself.
  return angle < 360 and angle or 0
end

---Returns the offset from the centre of the point at an angle on a circle.
---@param angle number Degrees counterclockwise from the right.
---@param radius number
---@return number x Offset to the right.
---@return number y Offset upwards.
function ns.Domain.Ring.Offset(angle, radius)
  local radians = math.rad(angle)
  return math.cos(radians) * radius, math.sin(radians) * radius
end
