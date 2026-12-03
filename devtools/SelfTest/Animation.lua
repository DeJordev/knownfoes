-- Follows the alert's animation on the client's clock. It reads which part is
-- playing and where the client says the frame is; it changes nothing.

local _, host = ...

-- Seconds between two looks, and how far the end may be from the expected time.
local STEP, SLACK = 0.05, 0.5
-- Units the frame may be from where it should be.
local TOLERANCE = 0.5

---@class SelfTestSample
---@field order integer The order playing.
---@field y number? The frame's centre, when the client gives one.

---@class SelfTestAnimation
---@field frame table
---@field group table?
---@field startedAt number
---@field samples SelfTestSample[]

---@param group table
---@return number expected Seconds the whole group takes.
---@return table<integer, number> lengths Seconds of each order.
local function timing(group)
  local lengths = {}
  for _, animation in ipairs({ group:GetAnimations() }) do
    local order = animation:GetOrder()
    lengths[order] = math.max(lengths[order] or 0, animation:GetStartDelay() + animation:GetDuration())
  end
  local expected = 0
  for _, length in pairs(lengths) do
    expected = expected + length
  end
  return expected, lengths
end

---@param frame table
---@return number? y
local function height(frame)
  local ok, _, y = pcall(frame.GetCenter, frame)
  return ok and y or nil
end

host.Animation = {}

---@param frame table A frame whose animation has just started.
---@return SelfTestAnimation
function host.Animation.Watch(frame)
  return { frame = frame, group = (frame:GetAnimationGroups()), startedAt = GetTime(), samples = {} }
end

---@param watch SelfTestAnimation
---@return boolean ok Whether the order was followed from start to end.
---@return string? problem
local function inOrder(watch, expected, lengths, elapsed)
  if watch.group:IsPlaying() then
    return false, "still playing after " .. elapsed .. " s"
  end
  if elapsed < expected - SLACK then
    return false, ("ended after %.2f s instead of %.2f s"):format(elapsed, expected)
  end
  local seen, last = {}, 0
  for _, sample in ipairs(watch.samples) do
    if sample.order < last then
      return false, ("order %d played after order %d"):format(sample.order, last)
    end
    last = sample.order
    seen[sample.order] = true
  end
  for order, length in pairs(lengths) do
    if length > 0 and not seen[order] then
      return false, "never saw order " .. order .. " playing"
    end
  end
  if watch.frame:IsVisible() then
    return false, "the alert stayed on screen"
  end
  return true
end

---The frame ends where it rests, rises into that place and stays there.
---@param watch SelfTestAnimation
---@return SelfTestResult
---@return string? detail
local function withoutJump(watch)
  local net, rise = 0, 0
  for _, animation in ipairs({ watch.group:GetAnimations() }) do
    if animation:GetObjectType() == "Translation" then
      local _, y = animation:GetOffset()
      net, rise = net + y, math.max(rise, math.abs(y))
    end
  end
  if math.abs(net) > TOLERANCE then
    return "fail", ("the moves end %.1f units from where they start"):format(net)
  end
  local rest = height(watch.frame)
  local moved = false
  for _, sample in ipairs(watch.samples) do
    if rest and sample.y and math.abs(sample.y - rest) > TOLERANCE then
      moved = true
      local below = rest - sample.y
      if sample.order > 2 or below < 0 or below > rise + TOLERANCE then
        return "fail", ("%.1f units from its place during order %d"):format(sample.y - rest, sample.order)
      end
    end
  end
  if not moved then
    return "skipped", "the client reports no animated position: judge it on screen"
  end
  return "pass"
end

---Looks once. Call again after the returned delay until it returns results.
---@param watch SelfTestAnimation
---@return number? delay
---@return { name: string, result: SelfTestResult, detail: string? }[]? results
function host.Animation.Look(watch)
  if not watch.group then
    return nil, { { name = "animation runs in order", result = "fail", detail = "the alert has no animation" } }
  end
  local expected, lengths = timing(watch.group)
  local elapsed = GetTime() - watch.startedAt
  if watch.group:IsPlaying() and elapsed < expected + SLACK then
    local order
    for _, animation in ipairs({ watch.group:GetAnimations() }) do
      if animation:IsPlaying() then
        order = math.min(order or math.huge, animation:GetOrder())
      end
    end
    if order then
      watch.samples[#watch.samples + 1] = { order = order, y = height(watch.frame) }
    end
    return STEP
  end
  local ok, problem = inOrder(watch, expected, lengths, elapsed)
  local result, detail = withoutJump(watch)
  return nil,
    {
      { name = "animation runs in order", result = ok and "pass" or "fail", detail = problem },
      { name = "animation without a jump", result = result, detail = detail },
    }
end
