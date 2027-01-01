local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Bodies = require(script.Bodies)
local Dial = require(script.Dial)
local Motion = require(script.Motion)
local Plates = require(script.Plates)
local Press = require(script.Press)
local Reel = require(script.Reel)
local Room = require(script.Room)
local Rules = require(script.Rules)
local Shapes = require(script.Shapes)
local View = require(script.View)

local CELL = 4
local CLOSE = 4.2
local DEAD, HOME = Rules.DEAD, Rules.HOME
local UP, STEP = Rules.UP, Rules.STEP
local THIRD = View.THIRD

local camera = Workspace.CurrentCamera
local center = Motion.center
local selves = { Motion.new(1), Motion.new(2), Motion.new(3) }
local room = Room.new()
local play = {
  phase = "load",
  number = 0,
  time = 0,
  enter = 0,
  leave = 0,
  wait = 0,
  open = false,
  latch = 0,
  gate = 0,
  lay = { 1, 1, 1 },
  history = {},
  homes = {},
  patches = {},
}
local sight = {
  turn = 0,
  toward = 0,
  yaw = 0,
  pitch = 0,
  lookYaw = 0,
  lookPitch = 0,
  at = Vector3.zero,
  span = 12,
  zoom = 1,
  near = 1,
  eye = Vector3.zero,
}
local panel = {}
local dial

local function ease(k)
  k = math.clamp(k, 0, 1)
  return k * k * (3 - 2 * k)
end

local function aspect()
  local size = camera.ViewportSize
  return math.max(0.3, size.X / math.max(1, size.Y))
end

local function busy()
  for _, self in selves do
    if self:busy() then
      return true
    end
  end
  return false
end

local function redraw()
  Reel.plate(play.made, play.plate, play.number, play.patches)
  room:fill(play.made)
  room:gate(play.open)
end

local function arrived(ink)
  play.homes[ink] = true
end

local function gates()
  local open = Rules.held(play.made, play.rules)
  if open ~= play.open then
    play.open = open
    play.latch = 0.16
  end
end

local function open(number, again)
  play.plate = Shapes.plate(Plates[number])
  play.made = Rules.level(play.plate)
  play.rules = Rules.waiting(play.made)
  play.homes, play.patches, play.history = {}, {}, {}
  play.open, play.latch, play.gate = false, 0, 0
  play.buffer, play.rub = nil, nil
  local first = play.number == 0
  play.enter = if again then 0.7 elseif first then -0.8 else 0
  play.leave = 0
  play.phase = "enter"
  play.number = number
  local want = ({ 0, 2, 1 })[play.plate.roll + 1]
  local turns = math.round(sight.toward / THIRD)
  while turns % 3 ~= want do
    turns += 1
  end
  sight.toward = turns * THIRD
  sight.facing = View.facing(play.made, sight.toward)
  for _, self in selves do
    self:place(center(play.made, play.made.start))
  end
  if first then
    sight.turn = sight.toward
    sight.at = center(play.made, play.made.start)
    sight.span = View.span(sight.facing, aspect()) / 2.6
    play.paper, play.edge = unpack(Press.STOCK[play.plate.stock])
  end
  redraw()
end

local function go(number, again)
  if play.phase == "leave" and play.next then
    return
  end
  if again or play.phase == "enter" then
    open(number, again)
  else
    play.phase = "leave"
    play.next = number
    for _, self in selves do
      self.leaving = self.leaving or 0
    end
  end
end

local function rescue(self, state, result, direction)
  local made = play.made
  local ink = self.ink
  local cell = Rules.cell(made, state)
  local target = result.paths[ink][1] or cell
  local under = made.near[Rules.RISE[self.floor] + 1][target]
  local stand = cell
  if under >= 0 and under ~= made.exit then
    if under == made.rub then
      made.rub = -5
      result.selves.rub = -5
    end
    made.solid[under] = 7
    stand = target
    play.patches[under] = true
    redraw()
  end
  local home = stand == made.exit
  result.selves[ink] = if home then HOME else stand + (self.floor - 1) * made.count
  local middle = if result.paths[ink][1]
    then center(made, target)
    else self:resting() + STEP[direction]
  self:rescued(middle, center(made, stand), home)
end

local function press(direction)
  if play.phase == "enter" then
    play.enter += 0.3
    return false
  end
  if play.phase ~= "play" then
    return false
  end
  for _, self in selves do
    if #self.queue > 1 or self:folding() then
      return false
    end
  end
  play.buffer = nil
  dial:flash(direction, sight.toward)
  local made = play.made
  local was = play.rules
  local shot = {
    selves = was,
    solid = table.clone(made.solid),
    patches = table.clone(play.patches),
  }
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
  for ink, self in selves do
    local state = was[ink]
    if state < 0 then
      continue
    end
    if ink == saved then
      rescue(self, state, result, direction)
      continue
    end
    if Rules.axis(direction) ~= Rules.axis(Rules.RISE[self.floor]) then
      self.aim = self:aimed(STEP[direction])
    end
    if result.selves[ink] == state and #result.paths[ink] == 0 then
      self:refuse(direction)
    else
      changed = true
      self:follow(made, result.paths[ink], result.selves[ink], direction, result.turned[ink])
    end
  end
  if result.erased then
    play.rub = 0.2
    local at = center(made, result.erased)
    for ink = 1, 3 do
      if Rules.inks(made.solid[result.erased], ink) then
        Bodies.splash(at, UP[ink], ink, 8, 6)
      end
    end
  end
  if changed then
    table.insert(play.history, shot)
  end
  play.rules = result.selves
  gates()
  return true
end

local function undo()
  if play.phase ~= "play" or #play.history == 0 then
    return
  end
  local shot = table.remove(play.history)
  local made = play.made
  local changed = next(play.patches) ~= nil or (shot.selves.rub >= 0) ~= (made.rub >= 0)
  made.solid = shot.solid
  made.rub = shot.selves.rub
  play.patches = shot.patches
  for ink, self in selves do
    local state = shot.selves[ink]
    if state >= 0 then
      self:recall(center(made, Rules.cell(made, state)), Rules.floor(made, state))
      play.homes[ink] = nil
    end
  end
  play.rules = shot.selves
  play.open = Rules.held(made, shot.selves)
  play.rub = nil
  if changed then
    redraw()
  end
  room:gate(play.open)
end

local function onward()
  if play.phase ~= "play" then
    return
  end
  local home = false
  for ink = 1, 3 do
    home = home or play.rules[ink] == HOME
  end
  for ink = 1, 3 do
    if home and play.rules[ink] >= 0 then
      play.rules[ink] = DEAD
    end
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
local BUTTONS = {
  [Enum.UserInputType.MouseButton1] = true,
  [Enum.UserInputType.MouseButton2] = true,
}
local held, grip
local touches = {}
local fingers = 0

local function toward(screen)
  local direction = View.toward(screen, sight.toward)
  local done = press(direction)
  if not done then
    play.buffer = { direction = direction, left = 0.4 }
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

local function framed(at)
  for ink = 1, 3 do
    local from = at - Vector2.new(panel.left + (ink - 1) * panel.step, panel.top)
    if math.min(from.X, from.Y) >= 0 and from.X <= panel.wide and from.Y <= panel.tall then
      return ink
    end
  end
  return nil
end

local function handled(input)
  local at = pointed(input)
  if not at then
    return false
  end
  local wedge, ink = dial:wedge(at), framed(at)
  if wedge then
    held = { input = input, screen = View.KEYS[wedge], spent = -0.2 }
    toward(held.screen)
  elseif ink then
    play.peek = input
    play.only = ink
  end
  return wedge ~= nil or ink ~= nil
end

local function nearest(at, most)
  local best
  for ink, self in selves do
    if self.shown and not self.leaving then
      local spot = camera:WorldToViewportPoint((self.at + UP[self.floor] * 0.35) * CELL)
      local away = (Vector2.new(spot.X, spot.Y) - at).Magnitude
      if away < most then
        best, most = ink, away
      end
    end
  end
  return best
end

local function tapped(at)
  local ink = nearest(at, camera.ViewportSize.Y / sight.span * 0.95)
  if ink and not (sight.focus == ink and sight.near > 2) then
    sight.focus, sight.near = ink, CLOSE
  else
    sight.near = 1
  end
end

local function zoomed(way)
  if sight.near <= 1.01 and way > 0 then
    sight.focus = nearest(UserInputService:GetMouseLocation(), math.huge)
  end
  sight.near = math.clamp(sight.near * 1.16 ^ math.clamp(way, -3, 3), 1, CLOSE * 1.3)
end

local function released(a, b)
  return a == b or (a and a.UserInputType == b.UserInputType and not touches[a])
end

UserInputService.InputBegan:Connect(function(input)
  local key = input.KeyCode
  if play.phase == "load" or handled(input) then
    return
  end
  if input.UserInputType == Enum.UserInputType.Touch then
    fingers += 1
    touches[input] = Vector2.new(input.Position.X, input.Position.Y)
    if fingers == 1 then
      play.tap = { at = pointed(input), time = play.time, input = input }
    elseif fingers == 2 then
      undo()
    elseif fingers == 3 then
      go(play.number, true)
    end
    if fingers > 1 then
      play.tap = nil
    end
  elseif BUTTONS[input.UserInputType] then
    local from = UserInputService:GetMouseLocation()
    grip = { from = from, yaw = sight.lookYaw, pitch = sight.lookPitch }
    play.tap = { at = from, time = play.time, input = input }
  elseif KEYS[key] then
    held = { key = key, screen = View.KEYS[KEYS[key]], spent = 0 }
    toward(held.screen)
  elseif WORLDS[key] then
    play.only = WORLDS[key]
  elseif key == Enum.KeyCode.Space then
    sight.toward += THIRD
    sight.facing = View.facing(play.made, sight.toward)
  elseif key == Enum.KeyCode.Z or key == Enum.KeyCode.Backspace then
    undo()
  elseif key == Enum.KeyCode.R then
    go(play.number, true)
  elseif key == Enum.KeyCode.Return then
    onward()
  elseif key == Enum.KeyCode.N or key == Enum.KeyCode.Right then
    go(play.number % #Plates + 1)
  elseif key == Enum.KeyCode.P or key == Enum.KeyCode.Left then
    go((play.number - 2) % #Plates + 1)
  elseif key == Enum.KeyCode.Home then
    play.number = 0
    open(1)
  end
end)

UserInputService.InputChanged:Connect(function(input)
  if input.UserInputType == Enum.UserInputType.MouseWheel then
    zoomed(input.Position.Z)
    return
  end
  local from = touches[input]
  if not from or fingers > 1 then
    return
  end
  local at = Vector2.new(input.Position.X, input.Position.Y)
  local way = at - from
  if way.Magnitude > 12 then
    play.tap = nil
  end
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
  if (play.peek and released(play.peek, input)) or WORLDS[input.KeyCode] then
    play.peek, play.only = nil, nil
  end
  local tap = play.tap
  if tap and released(tap.input, input) then
    local at = if grip then UserInputService:GetMouseLocation() else tap.at
    if play.time - tap.time < 0.7 and (at - tap.at).Magnitude < 12 then
      tapped(tap.at)
    end
    play.tap = nil
  end
  if BUTTONS[input.UserInputType] then
    grip = nil
  end
end)

UserInputService.WindowFocusReleased:Connect(function()
  held, grip = nil, nil
  play.peek, play.only, play.tap = nil, nil, nil
end)

local function finished()
  for ink = 1, 3 do
    if play.rules[ink] >= 0 then
      return false
    end
  end
  return not busy()
end

local function flow(dt)
  if play.phase == "enter" then
    play.enter += dt * 1.15
    if play.enter > 1.75 then
      play.phase = "play"
      local start = Rules.begin(play.made)
      play.rules = start.selves
      for ink, self in selves do
        self:follow(play.made, start.paths[ink], start.selves[ink], nil, start.turned[ink])
      end
      gates()
    end
  elseif play.phase == "play" then
    play.enter += dt
    if play.buffer then
      play.buffer.left -= dt
      if play.buffer.left <= 0 then
        play.buffer = nil
      else
        press(play.buffer.direction)
      end
    end
    if held then
      held.spent += dt
      if held.spent > 0.24 and press(View.toward(held.screen, sight.toward)) then
        held.spent = 0.08
      end
    end
    if finished() then
      play.phase = "done"
      play.wait = 0
      for ink, self in selves do
        if play.homes[ink] then
          Bodies.splash(center(play.made, play.made.exit), UP[self.floor], ink, 12, 8)
        end
      end
    end
  elseif play.phase == "done" then
    play.wait += dt
    if play.wait > 1.1 then
      play.phase = "leave"
      play.next = play.number % #Plates + 1
    end
  elseif play.phase == "leave" then
    play.leave += dt * 1.25
    if play.leave > 1.15 then
      local number = play.next
      play.next = nil
      open(number)
    end
  end
  if play.latch > 0 then
    play.latch -= dt
    if play.latch <= 0 then
      room:gate(play.open)
    end
  end
  if play.rub then
    play.rub -= dt
    if play.rub <= 0 then
      play.rub = nil
      redraw()
    end
  end
  local open = if play.open and play.latch <= 0 then 1 else 0
  play.gate += math.clamp(open - play.gate, -dt * 4, dt * 4)
  for ink = 1, 3 do
    local lay = if play.only and play.only ~= ink then 0.07 else 1
    play.lay[ink] += (lay - play.lay[ink]) * math.min(1, dt * 14)
  end
  local stock = Press.STOCK[play.plate.stock]
  play.paper = play.paper:Lerp(stock[1], math.min(1, dt * 4))
  play.edge = play.edge:Lerp(stock[2], math.min(1, dt * 4))
end

local NOTHING = { size = 0, at = Vector3.zero, up = Vector3.yAxis, spin = 0 }

local function rubber()
  local made = play.made
  local rub = made.rub
  if not made.eraser or play.enter < 0.9 or play.leave > 0.3 or rub >= 0 or rub == -5 then
    return NOTHING
  end
  if rub == -1 then
    local at = center(made, made.eraser) + View.BACK * 0.06 * math.sin(play.time * 2.2)
    return { size = 1, at = at, up = UP[1], spin = play.time * 1.1 }
  end
  local self = selves[-1 - rub]
  if not self.shown or self.leaving then
    return NOTHING
  end
  local up = self:pose().up
  local at = self.at + up * (1.72 + 0.03 * math.sin(play.time * 3))
  return { size = 0.7, at = at, up = up, spin = play.time * 1.1 }
end

local function look(dt)
  local size = camera.ViewportSize
  local wide = aspect()
  local swayYaw, swayPitch = math.sin(play.time * 0.31) * 0.02, math.cos(play.time * 0.27) * 0.015
  if UserInputService.TouchEnabled then
    swayYaw += math.sin(play.time * 0.43) * 0.05
    swayPitch += math.cos(play.time * 0.31) * 0.025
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
  local followed = sight.focus and selves[sight.focus]
  if followed and (not followed.shown or followed.leaving or play.phase ~= "play") then
    sight.near = 1
  end
  sight.zoom += (sight.near - sight.zoom) * math.min(1, dt * 6)
  local close = math.clamp((sight.zoom - 1) / (CLOSE - 1), 0, 1)
  local aim = sight.facing.at
  if followed and followed.shown then
    local middle = followed.at + UP[followed.floor] * 0.42
    aim = aim:Lerp(middle, 1 - (1 - close) ^ 2)
  end
  local pace = if play.enter < 0 then 0.3 elseif play.enter < 1.2 then 2.6 else 5 + close * 5
  sight.at = sight.at:Lerp(aim, math.min(1, dt * pace))
  local span = View.span(sight.facing, wide) / sight.zoom
  sight.span += (span - sight.span) * math.min(1, dt * pace)
  local right, up, back = View.basis(sight.turn, sight.yaw, sight.pitch)
  local away = sight.span / 2 / math.tan(View.LENS / 2)
  local shift = if wide < 1 then up * 0.1 else right * 0.035 * wide + up * 0.012
  local eye = sight.at + back * away - shift * sight.span * (1 - close)
  camera.CameraType = Enum.CameraType.Scriptable
  camera.FieldOfView = math.deg(View.LENS)
  camera.CFrame = CFrame.fromMatrix(eye * CELL, right, up, back)
  local far = (away + 24) * CELL
  local tall = 2.3 * far * math.tan(View.LENS / 2)
  room:hang(eye * CELL, right, up, back, far, Vector2.new(tall * wide, tall), play.paper)
  return eye, right, up, back
end

local function lay()
  local view = camera.ViewportSize
  if panel.view == view then
    return
  end
  panel.view = view
  dial:layout(view)
  panel.wide = math.round(math.clamp(view.X * 0.068, 52, 104))
  panel.tall = math.round(panel.wide * 1.26)
  panel.step = panel.wide + 6
  panel.left = math.round(dial.middle.X + dial.size * 0.435 - panel.wide - 2 * panel.step)
  panel.top = math.round(dial.middle.Y - dial.size / 2 - panel.tall + 2)
end

local function frame(dt)
  dt = math.min(dt, 0.05)
  play.time += dt
  flow(dt)
  for _, self in selves do
    self:step(dt, play.made, play.open, arrived)
  end
  local eye, right, up, back = look(dt)
  lay()
  local floors, lost = {}, {}
  for ink, self in selves do
    floors[ink] = self.floor
    lost[ink] = play.rules[ink] == DEAD
  end
  dial:update(dt, sight.toward, play.plate.stock, floors, lost)
  local ring = 0.62 * ease((play.enter - 0.5) / 0.4) * math.max(0, 1 - play.leave * 2)
  if play.phase == "done" then
    ring *= 1 + math.sin(math.min(1, play.wait * 2) * math.pi) * 0.5
  end
  local page = ease((play.enter - 0.05) / 0.6) * (1 - ease((play.leave - 0.35) / 0.6))
  Reel.frame({
    numbers = {
      play.time,
      play.enter,
      play.leave,
      play.gate,
      if play.open then 1 else 0,
      ring,
      page,
      sight.yaw,
      sight.pitch,
      View.LENS,
    },
    eye = eye,
    right = right,
    up = up,
    back = back,
    paper = play.paper,
    edge = play.edge,
    homes = play.homes,
    lay = play.lay,
    panel = {
      dial.middle.X,
      dial.middle.Y,
      dial.size,
      panel.left,
      panel.top,
      panel.wide,
      panel.step,
      panel.tall,
    },
    rubber = rubber(),
    selves = selves,
  })
end

dial = Dial.new(
  Players.LocalPlayer:WaitForChild("PlayerGui"),
  UserInputService.KeyboardEnabled or not UserInputService.TouchEnabled
)
for _, swatch in dial.swatches do
  swatch.Visible = false
end
Lighting.GlobalShadows = false
Workspace.Gravity = 0
open(1)
RunService:BindToRenderStep("Newsprint", Enum.RenderPriority.Camera.Value + 1, frame)
