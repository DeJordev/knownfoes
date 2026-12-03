-- `require` is standard Lua 5.1 but absent from the client, so the WoW
-- annotations do not declare it.
---@diagnostic disable-next-line: undefined-global
local support = require("spec.support.addon")

-- Client frames that only remember their event registrations and script.
local function fakeFrames()
  local frames = {}
  local function create()
    local frame = { events = {} }
    function frame:SetScript(_, handler)
      self.onEvent = handler
    end
    function frame:RegisterEvent(event)
      self.events[event] = true
    end
    function frame:UnregisterEvent(event)
      self.events[event] = nil
    end
    frames[#frames + 1] = frame
    return frame
  end
  local function fire(event, ...)
    for _, frame in ipairs(frames) do
      if frame.events[event] then
        frame.onEvent(frame, event, ...)
      end
    end
  end
  local function registered()
    local count = 0
    for _, frame in ipairs(frames) do
      for _ in pairs(frame.events) do
        count = count + 1
      end
    end
    return count
  end
  return create, fire, registered
end

describe("Platform events", function()
  local Platform, fire, registered, received

  local function record(...)
    received[#received + 1] = { ... }
  end

  before_each(function()
    local create
    create, fire, registered = fakeFrames()
    _G.CreateFrame = create
    Platform = support.load("Domain/Secret.lua", "Domain/Recap.lua", "Platform/Client.lua").Platform
    received = {}
  end)

  after_each(function()
    _G.CreateFrame = nil
  end)

  it("registers nothing until a handler subscribes", function()
    assert.equal(0, registered())
  end)

  it("passes the event and its arguments to the handler", function()
    Platform.On("NAME_PLATE_UNIT_ADDED", record)
    fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert.same({ { "NAME_PLATE_UNIT_ADDED", "nameplate1" } }, received)
  end)

  it("stops listening for an event once the handler unsubscribes, keeping its others", function()
    Platform.On("PLAYER_DEAD", record)
    Platform.On("PLAYER_LOGIN", record)
    Platform.Off("PLAYER_DEAD", record)
    fire("PLAYER_DEAD")
    fire("PLAYER_LOGIN")
    assert.same({ { "PLAYER_LOGIN" } }, received)
    assert.equal(1, registered())
  end)

  it("delivers an event once to a handler that subscribes twice", function()
    Platform.On("PLAYER_DEAD", record)
    Platform.On("PLAYER_DEAD", record)
    fire("PLAYER_DEAD")
    assert.equal(1, #received)
  end)

  it("keeps handlers of the same event independent", function()
    local other = 0
    local function count()
      other = other + 1
    end
    Platform.On("PLAYER_DEAD", record)
    Platform.On("PLAYER_DEAD", count)
    Platform.Off("PLAYER_DEAD", record)
    fire("PLAYER_DEAD")
    assert.equal(0, #received)
    assert.equal(1, other)
  end)

  it("ignores unsubscribing a handler that never subscribed", function()
    Platform.Off("PLAYER_DEAD", record)
    assert.equal(0, registered())
  end)
end)
