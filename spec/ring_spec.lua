-- `require` is standard Lua 5.1 but absent from the client, like `loadfile`.
---@diagnostic disable-next-line: undefined-global
local support = require("spec.support.addon")

local function loadRing()
  return support.load("Domain/Secret.lua", "Domain/Ring.lua").Domain.Ring
end

local function near(expected, actual)
  assert.is_true(math.abs(expected - actual) < 1e-9)
end

describe("Domain.Ring.Angle", function()
  it("measures degrees counterclockwise from the right, from 0 up to 360", function()
    local Ring = loadRing()
    near(0, Ring.Angle(10, 0))
    near(90, Ring.Angle(0, 10))
    near(180, Ring.Angle(-10, 0))
    near(270, Ring.Angle(0, -10))
    near(315, Ring.Angle(10, -10))
  end)

  it("never returns 360 for a direction a rounding step below the right", function()
    assert.are.equal(0, loadRing().Angle(1, -1e-20))
  end)
end)

describe("Domain.Ring.Offset", function()
  it("places a point on the circle at the given angle", function()
    local Ring = loadRing()
    local x, y = Ring.Offset(90, 75)
    near(0, x)
    near(75, y)
    x, y = Ring.Offset(180, 75)
    near(-75, x)
    near(0, y)
  end)

  it("is the inverse of Angle", function()
    local Ring = loadRing()
    for _, angle in ipairs({ 0, 33, 145, 225, 359 }) do
      near(angle, Ring.Angle(Ring.Offset(angle, 80)))
    end
  end)
end)
