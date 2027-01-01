local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")

local Actor = require(script.Parent.Actor)
local Press = require(script.Parent.Press)

local Bodies = {}

local CELL = 4
local PULL = 26 * CELL
local MOST = 90

local random = Random.new(7)
local alive = 0

function Bodies.splash(at, up, ink, count, speed)
  local side = Vector3.new(up.Z, up.X, up.Y)
  local other = up:Cross(side)
  for _ = 1, math.min(count, MOST - alive) do
    local turn = random:NextNumber(0, 2 * math.pi)
    local wide = random:NextNumber(0.1, 0.6) * speed
    local drop = Actor.plain(Workspace, Press.INK[ink])
    drop.Name = "Drop"
    drop.Shape = Enum.PartType.Ball
    drop.Size = Vector3.one * random:NextNumber(0.07, 0.17) * CELL
    drop.CanCollide = true
    drop.CustomPhysicalProperties = PhysicalProperties.new(1, 0.4, 0.55)
    drop.Position = at * CELL
    local middle = Instance.new("Attachment")
    middle.Parent = drop
    local pull = Instance.new("VectorForce")
    pull.Attachment0 = middle
    pull.ApplyAtCenterOfMass = true
    pull.RelativeTo = Enum.ActuatorRelativeTo.World
    pull.Force = -up * PULL * drop.Mass
    pull.Parent = drop
    drop.Anchored = false
    drop.AssemblyLinearVelocity = (
      side * math.cos(turn) * wide
      + other * math.sin(turn) * wide
      + up * random:NextNumber(0.4, 1) * speed
    ) * CELL
    alive += 1
    drop.Destroying:Once(function()
      alive -= 1
    end)
    Debris:AddItem(drop, random:NextNumber(0.9, 1.8))
  end
end

return Bodies
