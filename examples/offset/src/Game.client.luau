local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Actor = require(script.Actor)
local Bodies = require(script.Bodies)
local Dial = require(script.Dial)
local Plates = require(script.Plates)
local Press = require(script.Press)
local Rules = require(script.Rules)
local Shapes = require(script.Shapes)
local Stage = require(script.Stage)
local View = require(script.View)

local CELL = Stage.CELL
local HALF = Vector3.one / 2
local DEAD, HOME = Rules.DEAD, Rules.HOME
local UP, STEP, RISE = Rules.UP, Rules.STEP, Rules.RISE
local THIRD = View.THIRD
local NOWHERE = CFrame.new(0, -4000, 0)

local camera = Workspace.CurrentCamera
local selves = {}
local game_ = { phase = "load", number = 0, time = 0, enter = 0, leave = 0, wait = 0, history = {} }
local sight = {
  turn = 0,
  toward = 0,
  yaw = 0,
  pitch = 0,
  lookYaw = 0,
  lookPitch = 0,
  at = Vector3.zero,
  span = 12,
}
local baked = {}
local backs = {}

for ink = 1, 3 do
  selves[ink] = {
    ink = ink,
    floor = ink,
    at = Vector3.zero,
    queue = {},
    angle = 0,
    aim = 0,
    run = 0,
    swing = 0,
    squash = 0,
    foot = 0,
    scale = 1,
    idle = 0,
    spin = 0,
    shown = false,
    actor = Actor.new(ink, Workspace),
  }
  selves[ink].actor:hide()
end

local function ease(k)
  k = math.clamp(k, 0, 1)
  return k * k * (3 - 2 * k)
end

local function aspect()
  local size = camera.ViewportSize
  return math.max(0.3, size.X / math.max(1, size.Y))
end

local function center(made, cell)
  return Rules.place(made, cell) + HALF
end

local function bake(number, slice)
  local known = baked[number]
  if known then
    return known
  end
  local plate = Shapes.plate(Plates[number])
  local entry = { plate = plate, number = number, clock = Press.clock(slice) }
  baked[number] = entry
  task.spawn(function()
    entry.made = Rules.level(plate)
    entry.sheets = Press.sheets()
    entry.cells = Press.faces(entry.made, plate.stock, entry.clock, entry.sheets)
    entry.register = Press.register(plate.stock, {}, entry.clock)
    entry.targets = {}
    if plate.mark then
      for ink = 1, 3 do
        entry.targets[ink] = {
          Press.target(plate.stock, ink, false, entry.clock),
          Press.target(plate.stock, ink, true, entry.clock),
        }
      end
    end
    entry.aspect = aspect()
    entry.backdrop = Press.backdrop(plate, number, entry.aspect, View.BLEED, entry.clock)
    entry.ready = true
  end)
  return entry
end

local function forget(number)
  local entry = baked[number]
  if not entry or not entry.ready then
    return
  end
  baked[number] = nil
  entry.sheets.destroy()
  entry.register:Destroy()
  entry.backdrop:Destroy()
  for _, pair in entry.targets do
    pair[1]:Destroy()
    pair[2]:Destroy()
  end
end

local function hang(entry)
  local part = Actor.plain(Workspace, Press.STOCK[entry.plate.stock][1])
  part.Name = "Backdrop"
  part.Transparency = 1
  local decal = Instance.new("Decal")
  decal.Face = Enum.NormalId.Front
  decal.TextureContent = Content.fromObject(entry.backdrop)
  decal.Transparency = if #backs == 0 then 0 else 1
  decal.Parent = part
  table.insert(backs, { part = part, decal = decal, shown = decal.Transparency == 0 and 1 or 0 })
end

local function aimed(self, direction)
  local up = UP[self.floor]
  local side = Vector3.new(up.Z, up.X, up.Y)
  return math.atan2(direction:Dot(up:Cross(side)), direction:Dot(side))
end

local function forward(self, angle)
  local up = UP[self.floor]
  local side = Vector3.new(up.Z, up.X, up.Y)
  return side * math.cos(angle) + up:Cross(side) * math.sin(angle)
end

local function resting(self)
  local last = self.queue[#self.queue]
  return if last then last.to elseif self.move then self.move.to else self.at
end

local function enqueue(self, path, ending, direction, turned)
  local made = game_.made
  local from = resting(self)
  local up = UP[self.floor]
  local function add(move)
    move.from = from
    move.to = move.to or from
    table.insert(self.queue, move)
    from = move.to
  end
  if ending == DEAD and #path == 0 and direction then
    add({ kind = "walk", to = from + STEP[direction], long = 0.13 })
  end
  local index = 1
  while index <= #path do
    local to = center(made, path[index])
    local step = to - from
    local rise = step:Dot(up)
    local side = step - up * rise
    if side.Magnitude > 0.1 then
      local climbs = rise > 0.5
      add({
        kind = if climbs then "climb" else "walk",
        to = to,
        long = if climbs then 0.19 else 0.135,
        face = side,
      })
    elseif rise > 0 then
      add({ kind = "lift", to = to, long = 0.12 })
    else
      while index < #path do
        local below = center(made, path[index + 1])
        if (below - to):Dot(up) > -0.5 then
          break
        end
        to = below
        index += 1
      end
      local height = (from - to):Dot(up)
      add({ kind = "fall", to = to, height = height, long = math.sqrt(2 * height / 62) + 0.02 })
    end
    index += 1
  end
  if ending == DEAD then
    add({ kind = "lost", to = from - up * 16, long = math.sqrt(32 / 46) })
  end
  if turned then
    add({ kind = "fold", floor = turned, long = 0.3 })
  end
  if ending == HOME then
    add({ kind = "home", long = 0.02 })
  end
  self.idle = 0
end

local function began(self, move)
  move.spent = 0
  if move.face then
    self.aim = aimed(self, move.face)
  end
  if move.kind == "fold" then
    move.before = self.floor
    move.facing = forward(self, self.angle)
    self.floor = move.floor
    self.angle = aimed(self, UP[move.before])
    self.aim = self.angle
  end
end

local function arrived(ink)
  local entry = game_.entry
  game_.homes[ink] = true
  local image = Press.register(entry.plate.stock, game_.homes)
  game_.stage:home(image)
  if game_.cross then
    game_.cross:Destroy()
  end
  game_.cross = image
end

local function ended(self, move)
  self.at = move.to
  if move.kind == "fall" then
    self.squash = math.clamp(0.35 + move.height * 0.12, 0, 1)
    if move.height > 1.5 then
      local up = UP[self.floor]
      Bodies.splash(
        self.at - up * 0.3,
        up,
        self.ink,
        4 + math.floor(move.height * 1.5),
        3 + move.height * 0.5
      )
    end
  elseif move.kind == "climb" then
    self.squash = 0.3
  elseif move.kind == "fold" or move.kind == "lift" then
    self.squash = 0.55
  elseif move.kind == "rescue" then
    self.squash = 0.8
  elseif move.kind == "home" then
    self.leaving = 0
    Bodies.splash(self.at, UP[self.floor], self.ink, 9, 5)
    arrived(self.ink)
  elseif move.kind == "lost" then
    self.shown = false
  end
end

local function advance(self, move, k)
  local up = UP[self.floor]
  local kind = move.kind
  local way = move.to - move.from
  if kind == "fall" or kind == "lost" then
    self.at = move.from + way * k * k
    if kind == "lost" and not move.told and k * k * 16 > 3.2 then
      move.told = true
      Bodies.splash(self.at, up, self.ink, 14, 7)
    end
  elseif kind == "walk" or kind == "climb" then
    local rise = way:Dot(up)
    local side = way - up * rise
    local climbs = kind == "climb"
    local along = if climbs then ease((k - 0.25) / 0.75) else (k + ease(k)) / 2
    local hop = math.sin(k * math.pi) * (if climbs then 0.22 else 0.07)
    self.at = move.from + side * along + up * (rise * ease(k * 1.5) + hop)
    self.swing = 1
  elseif kind == "bump" then
    self.at = move.from + STEP[move.way] * math.sin(k * math.pi) * 0.12
  elseif kind == "hop" then
    self.at = move.from + up * math.sin(k * math.pi) * 0.2
  elseif kind == "duck" then
    self.squash = math.sin(k * math.pi) * 0.8
  elseif kind == "rescue" then
    local side = up:Cross(View.BACK).Unit
    self.at = move.from + way * ease(k) + side * math.sin(ease(k) * math.pi) * 1.5
    self.spin = (1 - k) * 2 * math.pi
  elseif kind == "back" or kind == "lift" then
    self.at = move.from + way * ease(k)
  end
end

local function busy()
  for _, self in selves do
    if self.move or #self.queue > 0 then
      return true
    end
  end
  return false
end

local function animate(self, dt)
  local left = dt * (1 + math.max(0, #self.queue - 1) * 0.5)
  while left > 0 do
    if not self.move then
      self.move = table.remove(self.queue, 1)
      if not self.move then
        break
      end
      began(self, self.move)
    end
    local move = self.move
    local use = math.min(left, move.long - move.spent)
    move.spent += use
    left -= use
    if move.kind == "walk" or move.kind == "climb" then
      self.run += use / move.long * math.pi
    end
    advance(self, move, math.clamp(move.spent / move.long, 0, 1))
    if move.spent >= move.long - 1e-6 then
      self.spin = 0
      self.move = nil
      ended(self, move)
    end
  end
  local kind = self.move and self.move.kind
  local walking = kind == "walk" or kind == "climb"
  self.swing += ((if walking then 1 else 0) - self.swing) * math.min(1, dt * 14)
  self.squash *= math.exp(-dt * 11)
  self.idle = if self.move then 0 else self.idle + dt
  local up = UP[self.floor]
  if self.idle > 2.2 and not self.leaving then
    self.aim = aimed(self, View.BACK - up * View.BACK:Dot(up))
  end
  local turn = (self.aim - self.angle + math.pi) % (2 * math.pi) - math.pi
  self.angle += turn * math.min(1, dt * 16)
  local air = kind == "fall" or kind == "lost" or kind == "rescue"
  local grounded = self.shown and not self.leaving and kind ~= "lost" and game_.phase ~= "enter"
  self.foot += ((if grounded then 1 else 0) - self.foot) * math.min(1, dt * (if air then 5 else 12))
  self.lag = if air then -0.22 else 0
  if self.leaving then
    self.leaving += dt
    self.scale = math.clamp(1 - self.leaving / 0.28, 0, 1)
  end
end

local function below(self)
  local made = game_.made
  local up = UP[self.floor]
  local at = self.at - up * 0.1
  local cell = Vector3.new(math.floor(at.X), math.floor(at.Y), math.floor(at.Z))
  for _ = 1, made.size do
    if math.min(cell.X, cell.Y, cell.Z) < 0 or math.max(cell.X, cell.Y, cell.Z) >= made.size then
      return nil, 0
    end
    if Rules.solid(made, made.id(cell.X, cell.Y, cell.Z), self.ink, game_.open) then
      local top = (cell + up):Dot(up) + 0.012
      local ground = self.at - up * (self.at:Dot(up) - top)
      return ground, math.max(0, self.at:Dot(up) - top - 0.5)
    end
    cell -= up
  end
  return nil, 0
end

local function pose(self)
  local hidden = game_.only and game_.only ~= self.ink
  if not self.shown or hidden or self.scale < 0.02 then
    self.actor:hide()
    return
  end
  local move = self.move
  local up = UP[self.floor]
  local facing = forward(self, self.angle + self.spin)
  if move and move.kind == "fold" then
    local k = ease(move.spent / move.long)
    up = UP[move.before]:Lerp(up, k).Unit
    facing = move.facing:Lerp(facing, k)
    facing -= up * facing:Dot(up)
    facing = if facing.Magnitude > 0.1 then facing.Unit else up:Cross(View.BACK).Unit
  end
  local falling = move and (move.kind == "fall" or move.kind == "lost")
  local ground, drop = below(self)
  self.actor:pose({
    at = self.at,
    up = up,
    forward = facing,
    stretch = if falling then 0.16 * move.spent / move.long else 0,
    squash = self.squash,
    scale = self.scale * (if game_.phase == "enter" then ease((game_.enter - 0.25) / 0.4) else 1),
    run = self.run,
    swing = self.swing,
    lag = self.lag or 0,
    time = game_.time + self.ink * 1.7,
    foot = self.foot,
    ground = ground,
    drop = drop,
  })
end

local function restage()
  local entry = game_.entry
  local bare = table.clone(game_.made)
  bare.solid = table.clone(bare.solid)
  for cell in game_.patches do
    bare.solid[cell] = 0
  end
  if bare.rub >= 0 then
    bare.solid[bare.rub] = 0
  end
  entry.cells = Press.faces(bare, entry.plate.stock, Press.clock(1), entry.sheets)
  local stage = Stage.new(entry, entry.number)
  game_.stage:destroy()
  game_.stage = stage
  stage:settle(9, 0, 0)
  stage:gate(game_.open)
  if game_.cross then
    stage:home(game_.cross)
  end
  for cell in game_.patches do
    stage:patch(cell)
  end
  if game_.made.rub >= 0 then
    stage:trace(game_.made.rub)
  end
  game_.erased = game_.made.rub
end

local function gates()
  local open = Rules.held(game_.made, game_.selves)
  if open ~= game_.open then
    game_.open = open
    game_.latch = 0.16
  end
end

local function place()
  local at = center(game_.made, game_.made.start)
  for ink, self in selves do
    self.at = at
    self.queue = {}
    self.move = nil
    self.shown = true
    self.leaving = nil
    self.scale = 1
    self.foot = 0
    self.squash = 0
    self.spin = 0
    self.floor = ink
    self.angle = 0.9
    self.aim = 0.9
    self.idle = 0
    self.actor:stock(game_.entry.plate.stock)
  end
end

local function open(number, again)
  local entry = bake(number, 0.006)
  while not entry.ready do
    entry.clock.slice = 0.012
    task.wait()
  end
  if game_.stage then
    game_.stage:destroy()
  end
  if game_.cross then
    game_.cross:Destroy()
    game_.cross = nil
  end
  local before = game_.number
  game_.entry = entry
  game_.number = number
  entry.made = Rules.level(entry.plate)
  game_.made = entry.made
  if again then
    entry.cells = Press.faces(entry.made, entry.plate.stock, Press.clock(1), entry.sheets)
  end
  game_.stage = Stage.new(entry, number)
  game_.selves = Rules.waiting(entry.made)
  game_.homes = {}
  game_.patches = {}
  game_.history = {}
  game_.open = false
  game_.latch = 0
  game_.erased = -1
  game_.buffer = nil
  game_.enter = if again then 0.7 else 0
  game_.leave = 0
  game_.phase = "enter"
  local want = ({ 0, 2, 1 })[entry.plate.roll + 1]
  local turns = math.round(sight.toward / THIRD)
  while turns % 3 ~= want do
    turns += 1
  end
  sight.toward = turns * THIRD
  sight.facing = View.facing(entry.made, sight.toward)
  place()
  if before ~= number then
    hang(entry)
  end
  if before == 0 then
    sight.turn = sight.toward
    sight.at = sight.facing.at
    sight.span = View.span(sight.facing, aspect()) * 1.12
  end
  for other in table.clone(baked) do
    if other ~= number and other ~= before then
      forget(other)
    end
  end
  task.delay(1.9, function()
    if game_.number == number then
      if before ~= number then
        forget(before)
      end
      bake(number % #Plates + 1, 0.003)
    end
  end)
end

local function go(number, again)
  if game_.phase == "load" then
    return
  end
  game_.phase = "load"
  task.spawn(open, number, again)
end

local function snapshot(was)
  return {
    selves = was,
    solid = table.clone(game_.made.solid),
    patches = table.clone(game_.patches),
  }
end

local function rescue(self, state, result, direction)
  local made = game_.made
  local ink = self.ink
  local cell = Rules.cell(made, state)
  local target = result.paths[ink][1] or cell
  local under = made.near[RISE[self.floor] + 1][target]
  local stand = cell
  if under >= 0 and under ~= made.exit then
    if under == made.rub then
      made.rub = -5
      result.selves.rub = -5
    end
    made.solid[under] = 7
    stand = target
    game_.patches[under] = true
    game_.stage:patch(under)
  end
  result.selves[ink] = if stand == made.exit then HOME else stand + (self.floor - 1) * made.count
  local up = UP[self.floor]
  local from = resting(self)
  local middle = if result.paths[ink][1] then center(made, target) else from + STEP[direction]
  local to = center(made, stand)
  local low = middle - up * 2.6
  local moves = {
    { kind = "walk", from = from, to = middle, long = 0.13, face = STEP[direction] },
    { kind = "fall", from = middle, to = low, height = 1, long = 0.34 },
    { kind = "rescue", from = low, to = to, long = 0.5 },
  }
  if stand == made.exit then
    table.insert(moves, { kind = "home", from = to, to = to, long = 0.02 })
  end
  if (middle - from).Magnitude < 0.01 then
    table.remove(moves, 1)
  end
  for _, move in moves do
    table.insert(self.queue, move)
  end
end

local function press(direction)
  if game_.phase == "enter" then
    game_.enter += 0.3
    return false
  end
  if game_.phase ~= "play" then
    return false
  end
  for _, self in selves do
    local folding = self.move and self.move.kind == "fold"
    for _, move in self.queue do
      folding = folding or move.kind == "fold"
    end
    if #self.queue > 1 or folding then
      return false
    end
  end
  game_.buffer = nil
  game_.dial:flash(direction, sight.toward)
  local made = game_.made
  local was = game_.selves
  local shot = snapshot(was)
  local result = Rules.press(made, was, direction)
  local left, dying = 0, nil
  for ink = 1, 3 do
    if result.selves[ink] ~= DEAD then
      left += 1
    elseif was[ink] ~= DEAD then
      dying = ink
    end
  end
  local saved = if left == 0 then dying else nil
  local changed = saved ~= nil or result.erased ~= nil
  for ink = 1, 3 do
    local self = selves[ink]
    local state = was[ink]
    if state < 0 then
      continue
    end
    if ink == saved then
      rescue(self, state, result, direction)
      continue
    end
    local upright = Rules.axis(direction) == Rules.axis(RISE[self.floor])
    if not upright then
      self.aim = aimed(self, STEP[direction])
    end
    if result.selves[ink] == state and #result.paths[ink] == 0 then
      local at = resting(self)
      local kind = if not upright then "bump" elseif direction % 2 == 0 then "duck" else "hop"
      table.insert(self.queue, { kind = kind, from = at, to = at, way = direction, long = 0.18 })
    else
      changed = true
      enqueue(self, result.paths[ink], result.selves[ink], direction, result.turned[ink])
    end
  end
  if result.erased then
    game_.rub = 0.1
    local at = center(made, result.erased)
    for ink = 1, 3 do
      if Rules.inks(made.solid[result.erased], ink) then
        Bodies.splash(at, UP[ink], ink, 8, 6)
      end
    end
  end
  if changed then
    table.insert(game_.history, shot)
  end
  game_.selves = result.selves
  gates()
  return true
end

local function undo()
  if game_.phase ~= "play" or #game_.history == 0 then
    return
  end
  local shot = table.remove(game_.history)
  local made = game_.made
  local redraw = next(game_.patches) ~= nil or (shot.selves.rub >= 0) ~= (game_.erased >= 0)
  made.solid = shot.solid
  made.rub = shot.selves.rub
  game_.patches = shot.patches
  for ink, self in selves do
    local state = shot.selves[ink]
    if state >= 0 then
      local to = center(made, Rules.cell(made, state))
      self.floor = Rules.floor(made, state)
      local from = if self.shown and not self.leaving then self.at else to + UP[self.floor] * 3
      self.queue = {}
      self.move = { kind = "back", from = from, to = to, long = 0.16, spent = 0 }
      self.shown = true
      self.leaving = nil
      self.scale = 1
      if game_.homes[ink] then
        game_.homes[ink] = nil
        game_.recross = true
      end
    end
  end
  game_.selves = shot.selves
  game_.open = Rules.held(made, shot.selves)
  game_.rub = 0
  if redraw then
    restage()
  end
  game_.stage:gate(game_.open)
  if game_.recross then
    game_.recross = nil
    local image = Press.register(game_.entry.plate.stock, game_.homes)
    game_.stage:home(image)
    game_.cross:Destroy()
    game_.cross = image
  end
end

local function onward()
  if game_.phase ~= "play" then
    return
  end
  local home = false
  for ink = 1, 3 do
    home = home or game_.selves[ink] == HOME
  end
  if home then
    for ink = 1, 3 do
      if game_.selves[ink] >= 0 then
        game_.selves[ink] = DEAD
      end
    end
  end
end

local function turned()
  if game_.phase == "load" then
    return
  end
  sight.toward += THIRD
  sight.facing = View.facing(game_.made, sight.toward)
end

local function only(ink)
  game_.only = ink
  if game_.stage then
    game_.stage:only(ink)
  end
end

local KEYS = {
  [Enum.KeyCode.W] = 1,
  [Enum.KeyCode.E] = 2,
  [Enum.KeyCode.D] = 3,
  [Enum.KeyCode.S] = 4,
  [Enum.KeyCode.A] = 5,
  [Enum.KeyCode.Q] = 6,
  [Enum.KeyCode.Up] = 1,
  [Enum.KeyCode.Down] = 4,
}
local WORLDS = { [Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3 }
local held
local touches = {}
local fingers = 0
local grip

local function toward(screen)
  local direction = View.toward(screen, sight.toward)
  local done = press(direction)
  if not done then
    game_.buffer = { direction = direction, left = 0.4 }
  end
  return done
end

local function pointed(input)
  if input.UserInputType == Enum.UserInputType.Touch then
    return Vector2.new(input.Position.X, input.Position.Y) + GuiService:GetGuiInset()
  elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
    return UserInputService:GetMouseLocation()
  end
  return nil
end

local function handled(input)
  local at = pointed(input)
  if not at then
    return false
  end
  local wedge, ink = game_.dial:wedge(at), game_.dial:swatch(at)
  if wedge then
    held = { input = input, screen = View.KEYS[wedge], spent = -0.12 }
    toward(held.screen)
  elseif ink then
    game_.peek = input
    only(ink)
  end
  return wedge ~= nil or ink ~= nil
end

local function released(a, b)
  return a == b or (a and a.UserInputType == b.UserInputType and not touches[a])
end

UserInputService.InputBegan:Connect(function(input)
  local key = input.KeyCode
  if handled(input) then
    return
  end
  if input.UserInputType == Enum.UserInputType.Touch then
    fingers += 1
    touches[input] = Vector2.new(input.Position.X, input.Position.Y)
    if fingers == 2 then
      undo()
    elseif fingers == 3 then
      go(game_.number, true)
    end
  elseif
    input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.MouseButton2
  then
    grip = {
      from = UserInputService:GetMouseLocation(),
      yaw = sight.lookYaw,
      pitch = sight.lookPitch,
    }
  elseif KEYS[key] then
    held = { key = key, screen = View.KEYS[KEYS[key]], spent = 0 }
    toward(held.screen)
  elseif WORLDS[key] then
    only(WORLDS[key])
  elseif key == Enum.KeyCode.Space then
    turned()
  elseif key == Enum.KeyCode.Z or key == Enum.KeyCode.Backspace then
    undo()
  elseif key == Enum.KeyCode.R then
    go(game_.number, true)
  elseif key == Enum.KeyCode.Return then
    onward()
  elseif key == Enum.KeyCode.N or key == Enum.KeyCode.Right then
    go(game_.number % #Plates + 1)
  elseif key == Enum.KeyCode.P or key == Enum.KeyCode.Left then
    go((game_.number - 2) % #Plates + 1)
  end
end)

UserInputService.InputChanged:Connect(function(input)
  local from = touches[input]
  if not from or fingers > 1 then
    return
  end
  local at = Vector2.new(input.Position.X, input.Position.Y)
  local way = at - from
  if way.Magnitude > 34 and toward(Vector2.new(way.X, -way.Y).Unit) then
    touches[input] = at
  end
end)

UserInputService.InputEnded:Connect(function(input)
  if touches[input] then
    touches[input] = nil
    fingers = math.max(0, fingers - 1)
  end
  if held and (held.key == input.KeyCode or released(held.input, input)) then
    held = nil
  end
  if game_.peek and released(game_.peek, input) then
    game_.peek = nil
    only(nil)
  end
  if WORLDS[input.KeyCode] then
    only(nil)
  end
  if
    input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.MouseButton2
  then
    grip = nil
  end
end)

UserInputService.WindowFocusReleased:Connect(function()
  held, grip = nil, nil
  only(nil)
end)

local function finished()
  for ink = 1, 3 do
    if game_.selves[ink] >= 0 then
      return false
    end
  end
  return not busy()
end

local function flow(dt)
  if game_.phase == "enter" then
    game_.enter += dt * 1.15
    if game_.enter > 1.75 then
      game_.phase = "play"
      local start = Rules.begin(game_.made)
      game_.selves = start.selves
      for ink, self in selves do
        enqueue(self, start.paths[ink], start.selves[ink], nil, start.turned[ink])
      end
      gates()
    end
  elseif game_.phase == "play" then
    game_.enter += dt
    if game_.buffer then
      game_.buffer.left -= dt
      if game_.buffer.left <= 0 then
        game_.buffer = nil
      else
        press(game_.buffer.direction)
      end
    end
    if held then
      held.spent += dt
      if held.spent > 0.24 and press(View.toward(held.screen, sight.toward)) then
        held.spent = 0.08
      end
    end
    if finished() then
      game_.phase = "done"
      game_.wait = 0
      for ink, self in selves do
        if game_.homes[ink] then
          Bodies.splash(center(game_.made, game_.made.exit), UP[self.floor], ink, 12, 8)
        end
      end
    end
  elseif game_.phase == "done" then
    game_.wait += dt
    if game_.wait > 1.1 then
      game_.phase = "leave"
      for _, self in selves do
        self.shown = false
      end
    end
  elseif game_.phase == "leave" then
    game_.leave += dt * 1.25
    if game_.leave > 1.15 then
      go(game_.number % #Plates + 1)
    end
  end
  if game_.latch and game_.latch > 0 then
    game_.latch -= dt
    if game_.latch <= 0 then
      game_.stage:gate(game_.open)
    end
  end
  if game_.rub and game_.rub > 0 then
    game_.rub -= dt
    if game_.rub <= 0 then
      restage()
    end
  end
end

local function rubber()
  local made = game_.made
  if not made.eraser then
    return
  end
  local rub = made.rub
  local stage = game_.stage
  if game_.enter < 0.9 or game_.leave > 0.3 or rub >= 0 or rub == -5 then
    stage:hold(nil, UP[1], 0)
  elseif rub == -1 then
    local at = center(made, made.eraser) + View.BACK * 0.06 * math.sin(game_.time * 2.2)
    stage:hold(at, UP[1], game_.time * 1.1, 0.84)
  else
    local self = selves[-1 - rub]
    local shown = self.shown and not self.leaving
    local up = UP[self.floor]
    local at = self.at + up * (0.58 + 0.03 * math.sin(game_.time * 3))
    stage:hold(if shown then at else nil, up, game_.time * 1.1, 0.62)
  end
end

local function look(dt)
  local size = camera.ViewportSize
  local wide = aspect()
  local swayYaw, swayPitch = math.sin(game_.time * 0.31) * 0.02, math.cos(game_.time * 0.27) * 0.015
  if UserInputService.TouchEnabled then
    swayYaw += math.sin(game_.time * 0.43) * 0.05
    swayPitch += math.cos(game_.time * 0.31) * 0.025
  else
    local at = UserInputService:GetMouseLocation()
    swayYaw += math.clamp(at.X / math.max(1, size.X) * 2 - 1, -1, 1) * 0.1
    swayPitch += math.clamp(at.Y / math.max(1, size.Y) * 2 - 1, -1, 1) * 0.06
    if grip then
      local way = at - grip.from
      sight.lookYaw = math.clamp(grip.yaw - way.X / size.X * 3, -0.7, 0.7)
      sight.lookPitch = math.clamp(grip.pitch - way.Y / size.Y * 2, -0.55, 0.55)
      swayYaw, swayPitch = 0, 0
    end
  end
  if not grip then
    sight.lookYaw *= math.exp(-dt * 3.2)
    sight.lookPitch *= math.exp(-dt * 3.2)
  end
  sight.turn += (sight.toward - sight.turn) * math.min(1, dt * 7)
  sight.yaw += (sight.lookYaw + swayYaw - sight.yaw) * math.min(1, dt * 9)
  sight.pitch += (sight.lookPitch + swayPitch - sight.pitch) * math.min(1, dt * 9)
  if not sight.facing then
    return
  end
  local near = math.min(1, dt * 5)
  sight.at = sight.at:Lerp(sight.facing.at, near)
  sight.span += (View.span(sight.facing, wide) - sight.span) * near
  local right, up, back = View.basis(sight.turn, sight.yaw, sight.pitch)
  local away = sight.span / 2 / math.tan(View.LENS / 2)
  local shift = if wide < 1 then up * 0.03 else right * 0.035 * wide + up * 0.012
  local eye = sight.at + back * away - shift * sight.span
  camera.CameraType = Enum.CameraType.Scriptable
  camera.FieldOfView = math.deg(View.LENS)
  camera.CFrame = CFrame.fromMatrix(eye * CELL, right, up, back)
  local far = (away + 24) * CELL
  local tall = 2 * far * math.tan(View.LENS / 2) * View.BLEED
  for index, sheet in backs do
    local drift = right * sight.yaw * 0.16 - up * sight.pitch * 0.16
    local depth = far - index * 2
    sheet.part.Size = Vector3.new(tall * wide, tall, 0.2)
    sheet.part.CFrame =
      CFrame.fromMatrix(eye * CELL - back * depth + drift * tall * 0.4, -right, up, -back)
    sheet.shown = math.min(1, sheet.shown + dt * 2.2)
    sheet.decal.Transparency = 1 - ease(sheet.shown)
  end
  while #backs > 1 and backs[#backs].shown >= 1 do
    table.remove(backs, 1).part:Destroy()
  end
end

local function retouch()
  local entry = game_.entry
  if not entry or game_.retouching or math.abs(entry.aspect / aspect() - 1) < 0.02 then
    game_.stale = 0
    return
  end
  game_.stale = (game_.stale or 0) + 1
  if game_.stale < 20 then
    return
  end
  game_.retouching = true
  task.spawn(function()
    local wide = aspect()
    local image = Press.backdrop(entry.plate, entry.number, wide, View.BLEED, Press.clock(0.006))
    if game_.entry == entry then
      local old = entry.backdrop
      entry.backdrop, entry.aspect = image, wide
      for _, sheet in backs do
        sheet.decal.TextureContent = Content.fromObject(image)
      end
      old:Destroy()
    else
      image:Destroy()
    end
    for number, other in table.clone(baked) do
      if other ~= game_.entry then
        forget(number)
      end
    end
    game_.retouching = false
  end)
end

local function frame(dt)
  dt = math.min(dt, 0.05)
  game_.time += dt
  if game_.stage and game_.phase ~= "load" then
    flow(dt)
  end
  look(dt)
  game_.dial:layout(camera.ViewportSize)
  if not game_.stage then
    return
  end
  local floors, lost = {}, {}
  for ink, self in selves do
    floors[ink] = self.floor
    lost[ink] = game_.selves[ink] == DEAD
  end
  game_.dial:update(dt, sight.toward, game_.entry.plate.stock, floors, lost)
  for _, self in selves do
    animate(self, dt)
    pose(self)
  end
  rubber()
  local ring = 0.62 * ease((game_.enter - 0.5) / 0.4) * (1 - game_.leave * 2)
  if game_.phase == "done" then
    ring *= 1 + math.sin(math.min(1, game_.wait * 2) * math.pi) * 0.5
  end
  game_.stage:settle(game_.enter, game_.leave, ring)
  retouch()
end

local gui = Players.LocalPlayer:WaitForChild("PlayerGui")
local blank = Instance.new("ScreenGui")
blank.DisplayOrder = -1
blank.IgnoreGuiInset = true
local sheet = Instance.new("Frame")
sheet.Size = UDim2.fromScale(1, 1)
sheet.BorderSizePixel = 0
sheet.BackgroundColor3 = Press.STOCK.morning[1]
sheet.Parent = blank
blank.Parent = gui
game_.dial = Dial.new(gui, UserInputService.KeyboardEnabled or not UserInputService.TouchEnabled)
Lighting.GlobalShadows = false
Workspace.Gravity = 0
for _, self in selves do
  self.actor.shadow.CFrame = NOWHERE
end
RunService:BindToRenderStep("Offset", Enum.RenderPriority.Camera.Value + 1, frame)
open(1)
blank:Destroy()
