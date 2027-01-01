local HttpService = game:GetService("HttpService")

local Digits = require(script.Parent.Digits)

local Reel = {}

function Reel.plate(made, plate, number, patches)
  local cells, gates = table.create(made.count), table.create(made.count)
  for cell = 0, made.count - 1 do
    local gate = made.gate[cell]
    cells[cell + 1] = if cell == made.rub then "0" else tostring(made.solid[cell])
    gates[cell + 1] = if made.bridge[cell] then string.char(96 + gate) else tostring(gate)
  end
  local curls, marks, drawn, digits = {}, {}, {}, {}
  for cell, kind in made.curl do
    table.insert(curls, { cell, kind })
  end
  for cell in made.mark do
    table.insert(marks, cell)
  end
  for cell in patches do
    table.insert(drawn, cell)
  end
  for _, digit in string.split(tostring(number), "") do
    table.insert(digits, Digits[tonumber(digit)])
  end
  print("Plate " .. HttpService:JSONEncode({
    number = number,
    size = made.size,
    roll = plate.roll,
    cells = table.concat(cells),
    gates = table.concat(gates),
    curls = curls,
    marks = marks,
    exit = made.exit,
    start = made.start,
    rub = made.rub,
    patches = drawn,
    sun = plate.sun,
    glow = plate.glow,
    hill = plate.hill,
    digits = digits,
  }))
end

local line = {}
local count = 0

local function add(value)
  count += 1
  line[count] = string.format("%.4f", value)
end

local function vector(value)
  add(value.X)
  add(value.Y)
  add(value.Z)
end

local function color(value)
  add(value.R)
  add(value.G)
  add(value.B)
end

local function person(self)
  add(if self.shown then 1 else 0)
  if not self.shown then
    return
  end
  local pose = self:pose()
  local fold = pose.fold
  vector(pose.at)
  vector(pose.up)
  vector(pose.forward)
  add(pose.fade)
  add(pose.crouch)
  add(pose.nod)
  add((if fold then fold.floor else self.floor) - 1)
  add((if fold then fold.next else self.floor) - 1)
  vector(if fold then fold.at else Vector3.zero)
  add(if fold then fold.radius else 0)
  for _, track in pose.tracks do
    for _, value in track do
      add(value)
    end
  end
end

function Reel.frame(shot)
  count = 0
  for _, value in shot.numbers do
    add(value)
  end
  vector(shot.eye)
  vector(shot.right)
  vector(shot.up)
  vector(shot.back)
  color(shot.paper)
  color(shot.edge)
  for ink = 1, 3 do
    add(if shot.homes[ink] then 1 else 0)
  end
  for ink = 1, 3 do
    add(shot.lay[ink])
  end
  for _, value in shot.panel do
    add(value)
  end
  local rubber = shot.rubber
  add(rubber.size)
  vector(rubber.at)
  vector(rubber.up)
  add(rubber.spin)
  for ink = 1, 3 do
    person(shot.selves[ink])
  end
  print("Frame " .. table.concat(line, " ", 1, count))
end

return Reel
