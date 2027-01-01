local Workspace = game:GetService("Workspace")

local Actor = require(script.Parent.Actor)
local Rules = require(script.Parent.Rules)

local Room = {}
Room.__index = Room

local CELL = 4

function Room.new()
  local self = setmetatable({}, Room)
  self.sheet = Actor.plain(Workspace, Color3.new(1, 1, 1))
  self.sheet.Name = "Paper"
  return self
end

function Room:fill(made)
  if self.blocks then
    self.blocks:Destroy()
  end
  self.blocks = Instance.new("Folder")
  self.blocks.Name = "Blocks"
  self.gates = {}
  for cell = 0, made.count - 1 do
    local gated = made.gate[cell] ~= 0
    if (made.solid[cell] ~= 0 and cell ~= made.rub) or gated then
      local part = Actor.plain(self.blocks, Color3.new())
      part.Name = "Block"
      part.Size = Vector3.one * CELL
      part.Position = (Rules.place(made, cell) + Vector3.one / 2) * CELL
      part.Transparency = 1
      part.CanCollide = not gated
      if gated then
        self.gates[part] = made.bridge[cell]
      end
    end
  end
  self.blocks.Parent = Workspace
end

function Room:gate(open)
  for part, bridge in self.gates do
    part.CanCollide = open == bridge
  end
end

function Room:hang(eye, right, up, back, away, size, color)
  self.sheet.Color = color
  self.sheet.Size = Vector3.new(size.X, size.Y, 0.2)
  self.sheet.CFrame = CFrame.fromMatrix(eye - back * away, -right, up, -back)
end

return Room
