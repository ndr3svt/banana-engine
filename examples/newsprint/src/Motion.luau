local Bodies = require(script.Parent.Bodies)
local Rules = require(script.Parent.Rules)
local View = require(script.Parent.View)

local Motion = {}
Motion.__index = Motion

local UP, STEP = Rules.UP, Rules.STEP
local DEAD, HOME = Rules.DEAD, Rules.HOME
local HALF = Vector3.one / 2

local STRIDE = { 1.95, 1.41, 1.66 }
local WAIT = { 3.2, 3, 8.6 }
local LEAP, HOP = 7, 8
local LONG = { [LEAP] = 1.375, [HOP] = 1.567 }
local PACE = 0.38
local LEAD = PACE * 0.45
local PULL = 20
local DEEP = 16

local function ease(k)
  k = math.clamp(k, 0, 1)
  return k * k * (3 - 2 * k)
end

local function flat(way, up)
  return way - up * way:Dot(up)
end

local function fallen(height)
  return math.sqrt(2 * height / PULL)
end

local function center(made, cell)
  return Rules.place(made, cell) + HALF
end
Motion.center = center

function Motion.new(ink)
  local self = setmetatable({ ink = ink, queue = {} }, Motion)
  self:place(Vector3.zero)
  self.shown = false
  return self
end

function Motion:place(at)
  self.at = at
  self.floor = self.ink
  self.queue = {}
  self.move = nil
  self.shown = true
  self.leaving = nil
  self.fade = 1
  self.angle = 0.9
  self.aim = 0.9
  self.speed = 0
  self.stride = self.ink * 0.3
  self.wait = self.ink * 0.27
  self.swing = 0
  self.air = 0
  self.clip = LEAP
  self.spot = 0.8
  self.limit = 1
  self.hold = 0
  self.crouch = 0
  self.cover = 0
  self.idle = 0
  self.nod = 0
end

function Motion:aimed(direction)
  local up = UP[self.floor]
  local side = Vector3.new(up.Z, up.X, up.Y)
  return math.atan2(direction:Dot(up:Cross(side)), direction:Dot(side))
end

function Motion:ahead(angle)
  local up = UP[self.floor]
  local side = Vector3.new(up.Z, up.X, up.Y)
  return side * math.cos(angle) + up:Cross(side) * math.sin(angle)
end

function Motion:resting()
  local last = self.queue[#self.queue]
  return if last then last.to elseif self.move then self.move.to else self.at
end

function Motion:busy()
  return self.move ~= nil or #self.queue > 0
end

function Motion:folding()
  if self.move and self.move.kind == "fold" then
    return true
  end
  for _, move in self.queue do
    if move.kind == "fold" then
      return true
    end
  end
  return false
end

function Motion:add(move)
  move.from = move.from or self:resting()
  move.to = move.to or move.from
  table.insert(self.queue, move)
end

local function dropped(move, side, height, up)
  move.kind = "drop"
  move.side = side
  move.face = if side.Magnitude > 0.1 then side else nil
  move.lead = if move.face then LEAD else 0
  move.height = height
  move.long = move.lead + fallen(height)
  move.to = move.from + side - up * height
  return move
end

function Motion:follow(made, path, ending, direction, turned)
  local up = UP[self.floor]
  local first = #self.queue + 1
  if ending == DEAD and #path == 0 and direction then
    self:add({ kind = "walk", to = self:resting() + STEP[direction], face = STEP[direction] })
  end
  local index = 1
  while index <= #path do
    local from = self:resting()
    local to = center(made, path[index])
    local side = flat(to - from, up)
    local rise = (to - from):Dot(up)
    if rise > 0.5 then
      local climbs = side.Magnitude > 0.1
      self:add({
        kind = if climbs then "climb" else "lift",
        to = to,
        long = if climbs then 0.6 else 0.3,
        face = if climbs then side else nil,
      })
    else
      while index < #path do
        local way = center(made, path[index + 1]) - to
        if way:Dot(up) > -0.5 or flat(way, up).Magnitude > 0.1 then
          break
        end
        to += way
        index += 1
      end
      local height = (from - to):Dot(up)
      if height > 0.5 then
        self:add(dropped({ from = from }, side, height, up))
      else
        self:add({ kind = "walk", to = to, face = side })
      end
    end
    index += 1
  end
  if ending == DEAD then
    local last = self.queue[#self.queue]
    local move = { from = self:resting() }
    local side, height = Vector3.zero, 0
    if #self.queue >= first and (last.kind == "walk" or last.kind == "drop") then
      table.remove(self.queue)
      move.from = last.from
      side, height = flat(last.to - last.from, up), last.height or 0
    end
    self:add(dropped(move, side, height + DEEP, up))
    move.lost = true
  end
  if turned then
    self:add({ kind = "fold", floor = turned, long = 0.5 })
  end
  if ending == HOME then
    self:add({ kind = "home", long = 0.02 })
  end
  self.idle = 0
end

function Motion:refuse(direction)
  local upright = Rules.axis(direction) == Rules.axis(Rules.RISE[self.floor])
  local kind = if not upright then "bump" elseif direction % 2 == 0 then "duck" else "hop"
  self:add({ kind = kind, way = direction, long = if kind == "hop" then 0.5 else 0.3 })
  self.idle = 0
end

function Motion:rescued(middle, to, home)
  local up = UP[self.floor]
  local from = self:resting()
  local side = flat(middle - from, up)
  local low = middle - up * 2.6
  self:add(dropped({ from = from }, side, 2.6 + (from - middle):Dot(up), up))
  self:add({ kind = "rescue", from = low, to = to, long = 0.75 })
  if home then
    self:add({ kind = "home", long = 0.02 })
  end
  self.idle = 0
end

function Motion:recall(to, floor)
  self.floor = floor
  local from = if self.shown and not self.leaving then self.at else to + UP[floor] * 0.6
  self.queue = {}
  self.move = { kind = "back", from = from, to = to, long = 0.24, spent = 0 }
  self.shown = true
  self.leaving = nil
end

function Motion:began(move)
  move.spent = 0
  if move.face then
    self.aim = self:aimed(move.face)
  end
  if move.kind == "walk" then
    move.gone = 0
    self.speed = math.max(self.speed, 1.3)
  elseif move.kind == "fold" then
    move.before = self.floor
    move.facing = self:ahead(self.angle)
    self.floor = move.floor
    self.angle = self:aimed(UP[move.before])
    self.aim = self.angle
  end
end

function Motion:fly(clip, spot, limit)
  if self.clip ~= clip and self.air < 0.3 then
    self.air = 0
  end
  self.clip = clip
  self.spot = spot
  self.limit = limit or spot
end

function Motion:land(depth)
  self.limit = self.spot + 0.27 * math.clamp(depth, 0, 1)
  self.hold = 0.07 + 0.06 * math.clamp(depth, 0, 1)
  self.speed = 0
end

function Motion:ended(move, home)
  local up = UP[self.floor]
  local kind = move.kind
  self.at = move.to
  if kind == "drop" then
    if move.lost then
      self.shown = false
      return
    end
    self:land(0.3 + move.height * 0.2)
    if move.height > 1.5 then
      local many, speed = 4 + math.floor(move.height * 1.5), 3 + move.height * 0.5
      Bodies.splash(self.at - up * 0.4, up, self.ink, many, speed)
    end
  elseif kind == "climb" or kind == "hop" then
    self.hold = 0.05
    self.limit = self.spot + 0.3
  elseif kind == "rescue" then
    self:land(0.8)
  elseif kind == "home" then
    self.leaving = 0
    Bodies.splash(self.at - up * 0.2, up, self.ink, 12, 5)
    home(self.ink)
  end
end

local walks = {}

function walks.walk(self, move, _, dt)
  local goal = 1 / PACE
  if #self.queue == 0 then
    goal = math.min(goal, 1.2 + (1 - move.gone) * 3.6)
  end
  self.speed += (goal - self.speed) * math.min(1, dt * 16)
  move.gone = math.min(1, move.gone + self.speed * dt)
  self.stride += self.speed * dt / STRIDE[self.ink]
  self.at = move.from + (move.to - move.from) * move.gone
end

function walks.climb(self, move, k, dt)
  local up = UP[self.floor]
  local way = move.to - move.from
  local side = flat(way, up)
  local rise = way:Dot(up)
  local lift = math.clamp((k - 0.24) / 0.6, 0, 1)
  self:fly(HOP, if k < 0.24 then 0.12 + 0.25 * k / 0.24 else 0.37 + 0.5 * lift)
  self.at = move.from
    + side * ease((k - 0.12) / 0.74)
    + up * (rise * lift + 2.3 * lift * (1 - lift))
  self.stride += dt * 0.5 / STRIDE[self.ink]
end

function walks.hop(self, move, k)
  local lift = math.clamp((k - 0.3) / 0.5, 0, 1)
  self:fly(HOP, if k < 0.3 then 0.1 + 0.27 * k / 0.3 else 0.37 + 0.5 * lift)
  self.at = move.from + UP[self.floor] * 1.3 * lift * (1 - lift)
end

function walks.drop(self, move, _, dt)
  local up = UP[self.floor]
  local spent = move.spent
  if spent < move.lead then
    self.at = move.from + move.side * (0.5 * spent / move.lead)
    self.stride += 0.5 / move.lead * dt / STRIDE[self.ink]
    return
  end
  local time = spent - move.lead
  local part = time / (move.long - move.lead)
  local down = PULL / 2 * time * time
  local along = if not move.face
    then 0
    elseif move.lost then 0.5 + 1.5 * time
    else 0.5 + 0.5 * (1 - (1 - part) ^ 2)
  self:fly(LEAP, if move.lost then 0.8 + 0.15 * math.sin(time * 8) else 0.48 + 0.5 * part)
  self.at = move.from + move.side * along - up * down
  if move.lost then
    self.fade = math.clamp((DEEP - down) / 8, 0, 1)
    if not move.told and down > (move.height - DEEP) + 3.2 then
      move.told = true
      Bodies.splash(self.at, up, self.ink, 14, 7)
    end
  end
end

function walks.lift(self, move, k)
  self:fly(HOP, 0.37 + 0.5 * k)
  self.at = move.from + (move.to - move.from) * ease(k)
end

function walks.fold(self, move, _, dt)
  self.stride += dt * 1.5 / STRIDE[self.ink]
  self.at = move.to
end

function walks.rescue(self, move, k)
  local way = UP[self.floor]:Cross(View.BACK).Unit
  self:fly(LEAP, 0.8 + 0.15 * math.sin(k * 9))
  self.at = move.from + (move.to - move.from) * ease(k) + way * math.sin(ease(k) * math.pi) * 1.5
  self.fade = 1
end

function walks.back(self, move, k)
  self.at = move.from + (move.to - move.from) * ease(k)
  self.fade = 0.25 + 0.75 * math.abs(2 * k - 1)
end

function walks.bump(self, move, k, dt)
  self.at = move.from + STEP[move.way] * math.sin(k * math.pi) * 0.13
  self.stride += dt * (if k < 0.5 then 0.9 else -0.9) / STRIDE[self.ink]
end

function walks.duck(self, move, k)
  self.crouch = math.sin(k * math.pi) * 0.75
  self.at = move.from
end

local STRIDING = { walk = true, bump = true, fold = true }
local FLYING = { climb = true, hop = true, lift = true, rescue = true }

function Motion:advance(move, dt)
  move.spent += dt
  local k = if move.long then math.clamp(move.spent / move.long, 0, 1) else 0
  local act = walks[move.kind]
  if act then
    act(self, move, k, dt)
  end
  if move.kind == "walk" then
    return move.gone >= 1
  end
  return move.spent >= move.long - 1e-6
end

function Motion:roofed(made, open)
  local up = UP[self.floor]
  local above = self.at + up
  local cell = Vector3.new(math.floor(above.X), math.floor(above.Y), math.floor(above.Z))
  if math.min(cell.X, cell.Y, cell.Z) < 0 or math.max(cell.X, cell.Y, cell.Z) >= made.size then
    return false
  end
  return Rules.solid(made, made.id(cell.X, cell.Y, cell.Z), self.ink, open)
end

function Motion:step(dt, made, open, home)
  local left = dt * (1 + math.max(0, #self.queue - 1) * 0.5)
  self.crouch *= math.exp(-dt * 12)
  while left > 1e-5 do
    if not self.move then
      self.move = table.remove(self.queue, 1)
      if not self.move then
        break
      end
      self:began(self.move)
    end
    local move = self.move
    local use = math.min(left, if move.long then math.max(1e-4, move.long - move.spent) else 1 / 60)
    left -= use
    if self:advance(move, use) then
      self.move = nil
      self:ended(move, home)
    end
  end
  local move = self.move
  local kind = move and move.kind
  local off = kind == "drop" and move.spent > move.lead - 0.04
  local flying = off or FLYING[kind] == true
  local striding = STRIDING[kind] == true or (kind == "drop" and not off)
  self.swing += ((if striding then 1 else 0) - self.swing) * math.min(1, dt * 13)
  if flying then
    self.air += (1 - self.air) * math.min(1, dt * 20)
  elseif self.hold > 0 then
    self.hold -= dt
    self.spot = math.min(self.limit, self.spot + dt * 2.6)
  else
    self.air *= math.exp(-dt * (if striding then 15 else 8))
    self.spot = math.min(self.limit, self.spot + dt * 1.2)
  end
  if kind ~= "walk" and kind ~= "drop" then
    self.speed *= math.exp(-dt * 12)
  end
  self.wait += dt / WAIT[self.ink]
  self.idle = if move then 0 else self.idle + dt
  local up = UP[self.floor]
  local rest = self.idle > 1.6 and not self.leaving
  if rest then
    self.aim = self:aimed(View.BACK - up * View.BACK:Dot(up))
  end
  local turn = (self.aim - self.angle + math.pi) % (2 * math.pi) - math.pi
  self.angle += turn * math.min(1, dt * (if rest then 4 else 13))
  self.nod += ((if rest then -0.34 else 0) - self.nod) * math.min(1, dt * 3)
  local low = self.shown and not flying and self:roofed(made, open)
  self.cover += ((if low then 1 else 0) - self.cover) * math.min(1, dt * 12)
  if self.leaving then
    self.leaving += dt
    self.fade = math.clamp(1 - self.leaving / 0.5, 0, 1)
    if self.fade <= 0 then
      self.shown = false
    end
  elseif not (kind == "back" or kind == "drop") then
    self.fade = math.min(1, self.fade + dt * 5)
  end
end

function Motion:pose()
  local up = UP[self.floor]
  local facing = self:ahead(self.angle)
  local fold
  local move = self.move
  if move and move.kind == "fold" then
    local k = ease(move.spent / move.long)
    up = UP[move.before]:Lerp(up, k).Unit
    facing = flat(move.facing:Lerp(facing, k), up)
    facing = if facing.Magnitude > 0.1 then facing.Unit else up:Cross(View.BACK).Unit
    fold = { at = self.at, radius = k * 15, floor = move.before, next = self.floor }
  end
  return {
    at = self.at - up * 0.5,
    up = up,
    forward = facing,
    fade = self.fade,
    crouch = math.max(self.crouch, self.cover),
    nod = self.nod,
    fold = fold,
    tracks = {
      { self.ink, self.stride % 1, (1 - self.air) * self.swing },
      { self.ink + 3, self.wait % 1, (1 - self.air) * (1 - self.swing) },
      { self.clip, math.clamp(self.spot / LONG[self.clip], 0, 1), self.air },
    },
  }
end

return Motion
