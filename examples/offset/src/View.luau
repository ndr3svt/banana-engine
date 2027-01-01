local Rules = require(script.Parent.Rules)

local View = {}

local BACK = Vector3.one.Unit
local THIRD = 2 * math.pi / 3
local LENS = 0.24
local BLEED = 1.16

View.BACK = BACK
View.THIRD = THIRD
View.BLEED = BLEED
View.LENS = LENS

local function spun(vector, axis, angle)
  return CFrame.fromAxisAngle(axis, angle):VectorToWorldSpace(vector)
end

function View.basis(turn, yaw, pitch)
  local up = spun((Vector3.yAxis - BACK * BACK.Y).Unit, BACK, turn)
  local right = up:Cross(BACK)
  local back = spun(BACK, up, yaw)
  right = spun(right, up, yaw)
  back = spun(back, right, pitch)
  return right, spun(up, right, pitch), back
end
local basis = View.basis

function View.facing(made, turn)
  local right, up = basis(turn, 0, 0)
  local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
  local left, far, bottom, top = math.huge, -math.huge, math.huge, -math.huge
  for cell = 0, made.count - 1 do
    if made.solid[cell] ~= 0 or made.gate[cell] ~= 0 then
      local at = Rules.place(made, cell)
      low, high = low:Min(at), high:Max(at + Vector3.one)
      for corner = 0, 7 do
        local point = at
          + Vector3.new(
            bit32.extract(corner, 0),
            bit32.extract(corner, 1),
            bit32.extract(corner, 2)
          )
        local across, along = right:Dot(point), up:Dot(point)
        left, far = math.min(left, across), math.max(far, across)
        bottom, top = math.min(bottom, along), math.max(top, along)
      end
    end
  end
  local middle = (low + high) / 2
  return {
    at = right * (left + far) / 2 + up * (bottom + top) / 2 + BACK * middle:Dot(BACK),
    width = far - left,
    height = top - bottom,
  }
end

function View.span(facing, aspect)
  local narrow = aspect < 1
  local wide, tall = if narrow then 0.92 else 0.54, if narrow then 0.52 else 0.84
  return math.max(facing.height / tall, facing.width / (wide * aspect)) * 1.03
end

local KEYS = {
  Vector2.new(0, 1),
  Vector2.new(0.866, 0.5),
  Vector2.new(0.866, -0.5),
  Vector2.new(0, -1),
  Vector2.new(-0.866, -0.5),
  Vector2.new(-0.866, 0.5),
}

function View.toward(screen, turn)
  local best, most = 1, -math.huge
  for index, key in KEYS do
    local match = key:Dot(screen)
    if match > most then
      best, most = index, match
    end
  end
  local right, up = basis(turn, 0, 0)
  local way, close = 1, -math.huge
  for direction, step in Rules.STEP do
    local match = right:Dot(step) * KEYS[best].X + up:Dot(step) * KEYS[best].Y
    if match > close then
      way, close = direction, match
    end
  end
  return way
end
View.KEYS = KEYS

return View
