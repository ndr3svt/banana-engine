local Workspace = game:GetService("Workspace")

local Actor = require(script.Parent.Actor)
local Press = require(script.Parent.Press)
local Rules = require(script.Parent.Rules)
local View = require(script.Parent.View)

local Stage = {}
Stage.__index = Stage

local CELL = 4
local HALF = Vector3.one / 2
local RADIUS = 0.62

Stage.CELL = CELL

local function eased(k)
  return 1 - (1 - math.clamp(k, 0, 1)) ^ 3
end

local function label(parent, image, size)
  local board = Instance.new("BillboardGui")
  board.AlwaysOnTop = true
  board.LightInfluence = 0
  board.Size = UDim2.fromScale(size, size)
  board.ResetOnSpawn = false
  local picture = Instance.new("ImageLabel")
  picture.BackgroundTransparency = 1
  picture.Size = UDim2.fromScale(1, 1)
  picture.ImageContent = Content.fromObject(image)
  picture.Parent = board
  board.Parent = parent
  return board, picture
end

local function anchored(parent, name, size, color)
  local part = Actor.plain(parent, color)
  part.Name = name
  part.Size = size
  return part
end

function Stage.new(baked, seed)
  local self = setmetatable({}, Stage)
  self.baked = baked
  self.made = baked.made
  self.paper = Press.STOCK[baked.plate.stock][1]
  self.folder = Instance.new("Folder")
  self.folder.Name = "Sculpture"
  self.movers = {}
  self.gates = {}
  self.targets = {}
  self.links = {}
  self.random = Random.new(seed)
  self.source = Rules.place(self.made, self.made.start) + HALF
  for _, cell in baked.cells do
    self:cube(cell)
  end
  self:curls()
  self:marks()
  self:threads()
  self:way()
  self:rubber()
  self.folder.Parent = Workspace
  self:gate(false)
  return self
end

function Stage:mover(part, home, turn)
  local away = (home - self.source).Magnitude
  local chance = self.random:NextNumber()
  table.insert(self.movers, {
    part = part,
    home = home,
    turn = turn or CFrame.identity,
    enter = away * 0.075 + chance * 0.12,
    leave = away * 0.04 + chance * 0.15,
    fall = Rules.UP[self.random:NextInteger(1, 3)],
  })
end

function Stage:cube(cell)
  local levels = {}
  for ink = 1, 3 do
    levels[ink] = if Rules.inks(cell.solid + cell.gate, ink) then 3 else 0
  end
  local part = anchored(self.folder, "Cube", Vector3.one * CELL, Press.struck(self.paper, levels))
  part.Transparency = if cell.solid == 7 then 0 else 1
  part.CanCollide = cell.solid ~= 0
  local textures = {}
  for side, tile in cell.tiles do
    table.insert(textures, Press.lay(tile, part, Press.FACES[side].side, CELL))
  end
  if cell.gate ~= 0 then
    local away = {}
    for side, tile in cell.away do
      table.insert(away, Press.lay(tile, part, Press.FACES[side].side, CELL))
    end
    table.insert(
      self.gates,
      { bridge = self.made.bridge[cell.cell], solid = textures, away = away }
    )
  elseif cell.solid ~= 7 then
    table.insert(self.links, { mask = cell.solid, textures = textures })
  end
  self:mover(part, cell.where + HALF)
end

function Stage:curls()
  local slats = 12
  for cell, kind in self.made.curl do
    local corner = Rules.place(self.made, cell)
    local first, second = Rules.CURLS[kind][1], Rules.CURLS[kind][2]
    local p, q = Rules.UP[first], Rules.UP[second]
    local along = Vector3.one - p - q
    local function slat(index, width, lift, color, length)
      local angle = (index - 0.5) / slats * math.pi / 2
      local normal = p * math.sin(angle) + q * math.cos(angle)
      local at = corner
        + p * (RADIUS * (1 - math.sin(angle)) + 0.01)
        + q * (RADIUS * (1 - math.cos(angle)) + 0.01)
        + along * 0.5
        + normal * lift
      local part = anchored(self.folder, "Curl", Vector3.new(width, 0.04, length) * CELL, color)
      self:mover(part, at, CFrame.fromMatrix(Vector3.zero, along, normal))
    end
    local length = RADIUS * math.pi / 2 / slats * 1.12
    for index = 1, slats do
      local angle = (index - 0.5) / slats * math.pi / 2
      local levels = { 0, 0, 0 }
      levels[first] = 0.3 + 1.7 * math.sin(angle) ^ 1.5
      levels[second] = 0.3 + 1.7 * math.cos(angle) ^ 1.5
      local edge = index == 1 or index == slats
      local dark = { 0, 0, 0 }
      dark[first], dark[second] = 4, 4
      slat(index, 0.92, 0, Press.struck(self.paper, if edge then dark else levels), length)
      local off = math.abs((index - 0.5) / slats - 0.5)
      if off < 0.4 then
        local wide = if off > 0.18 then (0.4 - off) * 2.3 else 0.14
        slat(index, wide + 0.05, 0.012, self.paper, length)
      end
    end
  end
end

function Stage:marks()
  local baked = self.baked
  for cell in self.made.mark do
    local at = Rules.place(self.made, cell)
    for side, way in Press.FACES do
      local under = self.made.near[Rules.RISE[side] + 1][cell]
      if under >= 0 and Rules.inks(self.made.solid[under], side) then
        local part = anchored(self.folder, "Mark", Vector3.new(CELL, 0.02, CELL), self.paper)
        part.Transparency = 1
        local decals = {}
        for index, image in { baked.targets[side][1], baked.targets[side][2] } do
          local decal = Instance.new("Decal")
          decal.Face = Enum.NormalId.Top
          decal.TextureContent = Content.fromObject(image)
          decal.Parent = part
          decals[index] = decal
        end
        table.insert(self.targets, decals)
        local turn = CFrame.fromMatrix(Vector3.zero, way.right, way.out)
        self:mover(part, at + HALF - way.out * 0.49, turn)
      end
    end
  end
end

function Stage:threads()
  local from, to, many = nil, Vector3.zero, 0
  for cell in self.made.mark do
    from = Rules.place(self.made, cell) + HALF
  end
  for cell in self.made.bridge do
    to += Rules.place(self.made, cell) + HALF
    many += 1
  end
  self.thread = {}
  if not from or many == 0 then
    return
  end
  to /= many
  local function point(k)
    return from:Lerp(to, k) + View.BACK * math.sin(k * math.pi) * 0.9
  end
  for dash = 0, 19 do
    local a, b = point(dash / 20), point((dash + 0.55) / 20)
    local part = anchored(
      self.folder,
      "Thread",
      Vector3.new(0.13, 0.13, (b - a).Magnitude * CELL),
      Press.PENCIL
    )
    part.CFrame = CFrame.lookAt(a:Lerp(b, 0.5) * CELL, b * CELL)
    part.Transparency = 1
    table.insert(self.thread, part)
  end
end

function Stage:way()
  local part = anchored(self.folder, "Exit", Vector3.one * 0.1, self.paper)
  part.Transparency = 1
  part.Position = (Rules.place(self.made, self.made.exit) + HALF) * CELL
  self.exit, self.cross = label(part, self.baked.register, 0)
end

function Stage:home(image)
  self.cross.ImageContent = Content.fromObject(image)
end

function Stage:rubber()
  if not self.made.eraser then
    return
  end
  self.eraser = Instance.new("Model")
  self.eraser.Name = "Eraser"
  local block = anchored(self.eraser, "Block", Vector3.one, Press.PENCIL)
  local band = anchored(self.eraser, "Band", Vector3.one, self.paper)
  self.slabs = { block, band }
  local highlight = Instance.new("Highlight")
  highlight.FillTransparency = 1
  highlight.OutlineColor = self.paper
  highlight.Adornee = self.eraser
  highlight.Parent = self.eraser
  self.eraser.Parent = self.folder
end

function Stage:hold(at, up, spin, size)
  if not self.eraser then
    return
  end
  local frame = CFrame.new(0, -4000, 0)
  if at then
    local side = Vector3.new(up.Z, up.X, up.Y)
    local forward = CFrame.fromAxisAngle(up, spin):VectorToWorldSpace(side)
    frame = CFrame.fromMatrix(at * CELL, forward, up)
  end
  size = (size or 1) * CELL
  self.slabs[1].Size = Vector3.new(0.88, 0.36, 0.46) * size
  self.slabs[2].Size = Vector3.new(0.26, 0.42, 0.52) * size
  self.slabs[1].CFrame = frame
  self.slabs[2].CFrame = frame
end

function Stage:trace(cell)
  local part = anchored(self.folder, "Trace", Vector3.one * CELL * 0.96, self.paper)
  part.Transparency = 1
  part.Position = (Rules.place(self.made, cell) + HALF) * CELL
  for _, way in Press.FACES do
    Press.lay(Press.trace(self.baked.sheets), part, way.side, CELL)
  end
  return part
end

function Stage:patch(cell)
  local part = self:trace(cell)
  part.Name = "Patch"
  part.Color = self.paper:Lerp(Press.PENCIL, 0.45)
  part.Transparency = 0.15
  return part
end

function Stage:gate(open)
  for _, gate in self.gates do
    local solid = open == gate.bridge
    for _, texture in gate.solid do
      texture.Transparency = if solid then 0 else 1
    end
    for _, texture in gate.away do
      texture.Transparency = if solid then 1 else 0
    end
  end
  for _, decals in self.targets do
    decals[1].Transparency = if open then 1 else 0
    decals[2].Transparency = if open then 0 else 1
  end
end

function Stage:only(ink)
  for _, link in self.links do
    local shown = not ink or Rules.inks(link.mask, ink)
    for _, texture in link.textures do
      texture.Transparency = if shown then 0 else 0.9
    end
  end
end

function Stage:settle(enter, leave, ring)
  local parts, frames = {}, {}
  for _, mover in self.movers do
    local a = eased((enter - mover.enter) / 0.55)
    local b = math.clamp((leave - mover.leave) / 0.5, 0, 1) ^ 2
    if mover.a ~= a or mover.b ~= b then
      mover.a, mover.b = a, b
      local shift = mover.fall * ((1 - a) * 18 - b * 24)
      local at = if a <= 0 then Vector3.new(0, -900, 0) else mover.home + shift
      table.insert(parts, mover.part)
      table.insert(frames, mover.turn + at * CELL)
    end
  end
  if #parts > 0 then
    Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
  end
  local shown = if enter > 1.6 and leave <= 0 then 0.1 else 1
  if self.threaded ~= shown then
    self.threaded = shown
    for _, part in self.thread do
      part.Transparency = shown
    end
  end
  local width = math.max(0, ring) * 2 * CELL
  self.exit.Size = UDim2.fromScale(width, width)
  self.exit.Enabled = width > 0.01
end

function Stage:destroy()
  self.folder:Destroy()
end

return Stage
