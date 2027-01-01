local AssetService = game:GetService("AssetService")

local Letters = require(script.Parent.Letters)
local Press = require(script.Parent.Press)
local Rules = require(script.Parent.Rules)
local View = require(script.Parent.View)

local Dial = {}
Dial.__index = Dial

local LETTERS = { "W", "E", "D", "S", "A", "Q" }
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.fromHex("1b1410")
local SIZE = 384
local REACH = 92
local EM = 17
local INNER, OUTER = 24, 80
local NARROW, WIDE = math.pi / 6 - 0.13, math.pi / 6 - 0.045

local function corners(key)
  local angle = math.atan2(View.KEYS[key].Y, View.KEYS[key].X)
  local function corner(radius, turn)
    return Vector2.new(math.cos(angle + turn), -math.sin(angle + turn)) * radius
  end
  return {
    corner(INNER, -NARROW),
    corner(INNER, NARROW),
    corner(OUTER, WIDE),
    corner(OUTER, -WIDE),
  }
end

local function depth(points, x, y)
  local least = math.huge
  for index, from in points do
    local to = points[index % #points + 1]
    local across, down = to.X - from.X, to.Y - from.Y
    local long = math.sqrt(across * across + down * down)
    least = math.min(least, (across * (y - from.Y) - down * (x - from.X)) / long)
  end
  return least
end

local function drawn(boxes, paint)
  local image = AssetService:CreateEditableImage({ Size = Vector2.new(SIZE, SIZE) })
  local pixels = buffer.create(SIZE * SIZE * 4)
  for p = 0, SIZE * SIZE - 1 do
    buffer.writeu32(pixels, p * 4, 0xffffff)
  end
  local unit = SIZE / 2 / REACH
  for _, box in boxes do
    local left, top = math.floor((box[1] + REACH) * unit), math.floor((box[2] + REACH) * unit)
    local right, bottom = math.ceil((box[3] + REACH) * unit), math.ceil((box[4] + REACH) * unit)
    for y = math.max(0, top), math.min(SIZE - 1, bottom) do
      for x = math.max(0, left), math.min(SIZE - 1, right) do
        local alpha =
          math.clamp(paint((x + 0.5) / unit - REACH, (y + 0.5) / unit - REACH, box), 0, 1)
        buffer.writeu8(pixels, (y * SIZE + x) * 4 + 3, math.round(alpha * 255))
      end
    end
  end
  image:WritePixelsBuffer(Vector2.zero, image.Size, pixels)
  return image
end

local function picture(parent, image, color)
  local label = Instance.new("ImageLabel")
  label.BackgroundTransparency = 1
  label.Size = UDim2.fromScale(1, 1)
  label.ImageContent = Content.fromObject(image)
  label.ImageColor3 = color
  label.Parent = parent
  return label
end

local function letters()
  local boxes = {}
  for key, letter in LETTERS do
    local at = View.KEYS[key] * Vector2.new(57, -57)
    local box = { at.X - EM * 0.35, at.Y - EM * 0.45, at.X + EM * 0.35, at.Y + EM * 0.45 }
    box.at = at
    box.rows = Press.rows(Letters[letter])
    table.insert(boxes, box)
  end
  local tall = Letters.top - Letters.bottom
  local function inside(box, x, y)
    local down = Letters.top - Letters.middle + (y - box.at.Y) / EM
    local edges = box.rows[math.floor(down / tall * #box.rows) + 1] or {}
    local across = (x - box.at.X) / EM + 0.5
    for run = 1, #edges, 2 do
      if across >= edges[run] and across < edges[run + 1] then
        return true
      end
    end
    return false
  end
  local third = 2 * REACH / SIZE / 3
  return drawn(boxes, function(x, y, box)
    local cover = 0
    for sample = 0, 8 do
      if inside(box, x + (sample % 3 - 1) * third, y + (sample // 3 - 1) * third) then
        cover += 1 / 9
      end
    end
    return cover
  end)
end

function Dial.new(parent, lettered)
  local self = setmetatable({}, Dial)
  self.shapes = {}
  self.wedges = {}
  self.swatches = {}
  self.glow = {}
  local gui = Instance.new("ScreenGui")
  gui.Name = "Controls"
  gui.IgnoreGuiInset = true
  gui.ResetOnSpawn = false
  self.frame = Instance.new("Frame")
  self.frame.BackgroundTransparency = 1
  self.frame.Parent = gui
  local box = { { -OUTER * 0.6, -OUTER - 2, OUTER * 0.6, -INNER * 0.6 } }
  local upright = corners(1)
  local fill = drawn(box, function(x, y)
    return depth(upright, x, y) * 2 + 0.5
  end)
  local edge = drawn(box, function(x, y)
    return (0.9 - math.abs(depth(upright, x, y))) * 2 + 0.5
  end)
  for key = 1, 6 do
    self.shapes[key] = corners(key)
    self.glow[key] = 0
    self.wedges[key] = picture(self.frame, fill, WHITE)
    self.wedges[key].Rotation = (key - 1) * 60
    local line = picture(self.frame, edge, BLACK)
    line.Rotation = (key - 1) * 60
    line.ZIndex = 2
  end
  if lettered then
    local names = picture(self.frame, letters(), BLACK)
    names.ZIndex = 3
  end
  for ink = 1, 3 do
    local swatch = Instance.new("Frame")
    swatch.BorderSizePixel = 0
    swatch.BackgroundColor3 = Press.INK[ink]
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 3)
    corner.Parent = swatch
    swatch.Parent = gui
    self.swatches[ink] = swatch
  end
  gui.Parent = parent
  return self
end

function Dial:layout(view)
  if self.view == view then
    return
  end
  self.view = view
  local size = math.clamp(view.X * 0.15, 168, 214)
  local margin = if view.X < view.Y then 10 else 26
  self.size = size
  self.middle = Vector2.new(view.X - margin - size / 2, view.Y - margin - size / 2 - 20)
  self.frame.Size = UDim2.fromOffset(size, size)
  self.frame.Position = UDim2.fromOffset(self.middle.X - size / 2, self.middle.Y - size / 2)
  self.square = 34
  self.corner = Vector2.new(
    self.middle.X + size * OUTER / REACH / 2 - 3 * self.square - 12,
    self.middle.Y - size / 2 - self.square - 4
  )
  for ink, swatch in self.swatches do
    local across = (ink - 1) * (self.square + 6)
    swatch.Size = UDim2.fromOffset(self.square, self.square)
    swatch.Position = UDim2.fromOffset(self.corner.X + across, self.corner.Y)
  end
end

function Dial:wedge(at)
  local from = (at - self.middle) / self.size * 2 * REACH
  for key, points in self.shapes do
    if depth(points, from.X, from.Y) > -3 then
      return key
    end
  end
  return nil
end

function Dial:swatch(at)
  for ink = 1, 3 do
    local from = at - self.corner - Vector2.new((ink - 1) * (self.square + 6), 0)
    if math.min(from.X, from.Y) >= 0 and math.max(from.X, from.Y) <= self.square then
      return ink
    end
  end
  return nil
end

function Dial:flash(direction, turn)
  for key, screen in View.KEYS do
    if View.toward(screen, turn) == direction then
      self.glow[key] = 1
    end
  end
end

function Dial:update(dt, turn, stock, floors, lost)
  local paper = Press.STOCK[stock][1]
  for key, screen in View.KEYS do
    local axis = Rules.axis(View.toward(screen, turn))
    local color = paper
    for ink = 1, 3 do
      if Rules.axis(Rules.RISE[floors[ink]]) ~= axis then
        local amount = if lost[ink] then 0.07 else 0.5 + 0.5 * self.glow[key]
        local tint = WHITE:Lerp(Press.INK[ink], amount)
        color = Color3.new(color.R * tint.R, color.G * tint.G, color.B * tint.B)
      end
    end
    self.wedges[key].ImageColor3 = color
    self.glow[key] = math.max(0, self.glow[key] - dt * 6)
  end
  for ink, swatch in self.swatches do
    swatch.BackgroundTransparency = if lost[ink] then 0.84 else 0
  end
end

return Dial
