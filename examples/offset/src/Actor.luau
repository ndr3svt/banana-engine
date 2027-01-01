local Press = require(script.Parent.Press)

local Actor = {}
Actor.__index = Actor

local CELL = 4
local GROWN = 1.04

local PIECES = {
  { kind = "ball", size = Vector3.new(0.4, 0.34, 0.35), at = Vector3.new(0, 0.28, 0), bob = true },
  { kind = "ball", size = Vector3.new(0.38, 0.38, 0.34), at = Vector3.new(0, 0.4, 0), bob = true },
  {
    kind = "ball",
    size = Vector3.new(0.39, 0.39, 0.39),
    at = Vector3.new(0.02, 0.66, 0),
    bob = true,
  },
  {
    kind = "ball",
    size = Vector3.new(0.13, 0.24, 0.13),
    at = Vector3.new(0.01, 0.1, 0.09),
    leg = 1,
  },
  {
    kind = "ball",
    size = Vector3.new(0.13, 0.24, 0.13),
    at = Vector3.new(0.01, 0.1, -0.09),
    leg = -1,
  },
  {
    kind = "flat",
    size = Vector3.new(0.17, 0.1, 0.03),
    at = Vector3.new(-0.17, 0.5, 0),
    tail = 0.1,
  },
  {
    kind = "flat",
    size = Vector3.new(0.17, 0.085, 0.03),
    at = Vector3.new(-0.3, 0.485, 0),
    tail = 0.24,
  },
  {
    kind = "flat",
    size = Vector3.new(0.17, 0.07, 0.03),
    at = Vector3.new(-0.43, 0.47, 0),
    tail = 0.38,
  },
}
local EYES = {
  {
    kind = "ball",
    size = Vector3.new(0.09, 0.11, 0.1),
    at = Vector3.new(0.175, 0.69, 0.085),
    bob = true,
  },
  {
    kind = "ball",
    size = Vector3.new(0.09, 0.11, 0.1),
    at = Vector3.new(0.175, 0.69, -0.085),
    bob = true,
  },
}

local function plain(parent, color)
  local part = Instance.new("Part")
  part.Anchored = true
  part.CanCollide = false
  part.CanQuery = false
  part.CanTouch = false
  part.CastShadow = false
  part.Material = Enum.Material.SmoothPlastic
  part.Color = color
  part.Parent = parent
  return part
end
Actor.plain = plain

local function built(parent, pieces, color)
  local parts = {}
  for _, piece in pieces do
    local part = plain(parent, color)
    if piece.kind == "ball" then
      local mesh = Instance.new("SpecialMesh")
      mesh.MeshType = Enum.MeshType.Sphere
      mesh.Parent = part
    end
    table.insert(parts, part)
  end
  return parts
end

local function lit(model, fill, outline, clear)
  local highlight = Instance.new("Highlight")
  highlight.FillColor = fill
  highlight.FillTransparency = 0
  highlight.OutlineColor = outline
  highlight.OutlineTransparency = clear
  highlight.Adornee = model
  highlight.Parent = model
  return highlight
end

function Actor.new(ink, parent)
  local self = setmetatable({}, Actor)
  self.ink = ink
  self.body = Instance.new("Model")
  self.body.Name = "Body"
  self.face = Instance.new("Model")
  self.face.Name = "Face"
  self.parts = built(self.body, PIECES, Color3.new())
  self.eyes = built(self.face, EYES, Color3.new())
  self.fill = lit(self.body, Color3.new(), Color3.new(), 0)
  self.gaze = lit(self.face, Color3.new(), Color3.new(), 1)
  self.shadow = plain(parent, Color3.new())
  self.shadow.Shape = Enum.PartType.Cylinder
  self.shadow.Name = "Shadow"
  self.body.Parent = parent
  self.face.Parent = parent
  return self
end

function Actor:stock(stock)
  local paper = Press.STOCK[stock][1]
  local levels = { 0, 0, 0 }
  levels[self.ink] = 4
  local color = Press.struck(paper, levels)
  for _, part in self.parts do
    part.Color = color
  end
  for _, part in self.eyes do
    part.Color = paper
  end
  self.fill.FillColor = color
  self.fill.OutlineColor = paper
  self.gaze.FillColor = paper
  self.shadow.Color = color:Lerp(Color3.new(0.1, 0.08, 0.1), 0.35)
end

local AWAY = CFrame.new(0, -4000, 0)

function Actor:hide()
  for _, part in self.parts do
    part.CFrame = AWAY
  end
  for _, part in self.eyes do
    part.CFrame = AWAY
  end
  self.shadow.CFrame = AWAY
end

local function posed(parts, pieces, pose, frame, wide, tall)
  local scale = Vector3.new(wide, tall, wide)
  for index, piece in pieces do
    local at = piece.at
    if piece.leg then
      local stride = piece.leg * math.sin(pose.run) * pose.swing
      at += Vector3.new(stride * 0.13, math.max(0, stride) * 0.08, 0)
    elseif piece.bob then
      at += Vector3.new(0, math.abs(math.sin(pose.run)) * pose.swing * 0.04, 0)
    elseif piece.tail then
      local k = piece.tail
      local wave = math.sin(pose.time * 5 + k * 9) * 0.12 + pose.lag * 1.2
      at += Vector3.new(0, k * wave, k * 0.14 * math.sin(pose.time * 4.1 + k * 7))
    end
    parts[index].Size = piece.size * scale
    parts[index].CFrame = frame * CFrame.new(at * scale)
  end
end

function Actor:pose(pose)
  local scale = pose.scale * GROWN * CELL
  if scale < 0.05 then
    self:hide()
    return
  end
  local tall = 1 + pose.stretch - pose.squash * 0.34
  local wide = scale / math.sqrt(tall)
  local feet = (pose.at + pose.up * ((1 - pose.scale) * 0.5 - 0.5)) * CELL
  local frame = CFrame.fromMatrix(feet, pose.forward, pose.up, pose.forward:Cross(pose.up))
  posed(self.parts, PIECES, pose, frame, wide, tall * scale)
  posed(self.eyes, EYES, pose, frame, wide, tall * scale)
  if pose.ground and pose.foot > 0.02 then
    local width = 0.58 * math.clamp(1 - pose.drop * 0.12, 0.35, 1) * CELL
    self.shadow.Size = Vector3.new(0.06, width, width)
    self.shadow.Transparency = 1 - pose.foot * 0.7
    self.shadow.CFrame = CFrame.fromMatrix(pose.ground * CELL, pose.up, pose.forward)
  else
    self.shadow.CFrame = AWAY
  end
end

return Actor
