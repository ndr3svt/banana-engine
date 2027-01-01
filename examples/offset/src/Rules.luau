local Rules = {}

local UP = { Vector3.yAxis, Vector3.xAxis, Vector3.zAxis }
local STEP = {
  Vector3.xAxis,
  -Vector3.xAxis,
  Vector3.yAxis,
  -Vector3.yAxis,
  Vector3.zAxis,
  -Vector3.zAxis,
}
local RISE = { 3, 1, 5 }
local CURLS = { { 1, 2 }, { 2, 3 }, { 1, 3 } }
local DEAD, HOME = -1, -2
local UNTOUCHED = -1

Rules.UP = UP
Rules.STEP = STEP
Rules.RISE = RISE
Rules.CURLS = CURLS
Rules.DEAD = DEAD
Rules.HOME = HOME

local function inks(mask, ink)
  return bit32.btest(mask, bit32.lshift(1, ink - 1))
end
Rules.inks = inks

function Rules.axis(direction)
  return (direction + 1) // 2
end
local axis = Rules.axis

local function level(plate)
  local size = plate.size
  local count = size * size * size
  local function id(x, y, z)
    return x + size * (y + size * z)
  end
  local made = {
    size = size,
    count = count,
    id = id,
    solid = table.create(count, 0),
    gate = table.create(count, 0),
    bridge = {},
    mark = {},
    curl = {},
    eraser = nil,
    rub = UNTOUCHED,
    gated = false,
    marked = false,
  }
  for cell = 0, count - 1 do
    made.solid[cell] = 0
    made.gate[cell] = 0
  end
  local function each(from, to, visit)
    to = to or from
    for z = math.min(from[3], to[3]), math.max(from[3], to[3]) do
      for y = math.min(from[2], to[2]), math.max(from[2], to[2]) do
        for x = math.min(from[1], to[1]), math.max(from[1], to[1]) do
          if math.min(x, y, z) >= 0 and math.max(x, y, z) < size then
            visit(id(x, y, z))
          end
        end
      end
    end
  end
  local tools = {}
  function tools.box(mask, from, to)
    each(from, to, function(cell)
      made.solid[cell] = mask
      made.gate[cell] = 0
    end)
  end
  function tools.cut(from, to)
    tools.box(0, from, to)
  end
  local function gate(mask, from, to, bridge)
    made.gated = true
    each(from, to, function(cell)
      made.solid[cell] = 0
      made.gate[cell] = mask
      made.bridge[cell] = bridge
    end)
  end
  function tools.bridge(mask, from, to)
    gate(mask, from, to, true)
  end
  function tools.door(mask, from, to)
    gate(mask, from, to, false)
  end
  function tools.mark(at)
    made.gated = true
    made.mark[id(unpack(at))] = true
  end
  function tools.curl(kind, at)
    made.curl[id(unpack(at))] = kind
  end
  plate.make(tools)
  made.start = id(unpack(plate.start))
  made.exit = id(unpack(plate.exit))
  made.eraser = plate.eraser and id(unpack(plate.eraser))
  made.near = {}
  for direction, step in STEP do
    local near = table.create(count, -1)
    for cell = 0, count - 1 do
      local x = cell % size + step.X
      local y = (cell // size) % size + step.Y
      local z = cell // (size * size) + step.Z
      local outside = math.min(x, y, z) < 0 or math.max(x, y, z) >= size
      near[cell] = if outside then -1 else id(x, y, z)
    end
    made.near[direction] = near
  end
  return made
end
Rules.level = level

function Rules.place(made, cell)
  local size = made.size
  return Vector3.new(cell % size, (cell // size) % size, cell // (size * size))
end

function Rules.cell(made, state)
  return state % made.count
end

function Rules.floor(made, state)
  return state // made.count + 1
end
local floorOf = Rules.floor

local function solid(made, cell, ink, open)
  if cell < 0 or cell == made.rub then
    return false
  end
  if inks(made.solid[cell], ink) then
    return true
  end
  if inks(made.gate[cell], ink) then
    return open == made.bridge[cell]
  end
  return false
end
Rules.solid = solid

local function held(made, selves)
  if not made.gated then
    return false
  end
  local open, alive = false, 0
  for ink = 1, 3 do
    local state = selves[ink]
    if state ~= DEAD then
      alive += 1
    end
    if state >= 0 then
      local cell = state % made.count
      if made.mark[cell] then
        open = true
      end
      if made.bridge[cell] == false and inks(made.gate[cell], ink) then
        open = true
      end
    end
  end
  return open or alive == 1
end
Rules.held = held

local function settle(made, cell, ink, floor, open, path)
  local above = made.near[RISE[floor]]
  local below = made.near[RISE[floor] + 1]
  while cell >= 0 and solid(made, cell, ink, open) do
    cell = above[cell]
    if path and cell >= 0 then
      table.insert(path, cell)
    end
  end
  if cell < 0 then
    return DEAD
  end
  if cell == made.exit then
    return HOME
  end
  while true do
    if cell == made.eraser and made.rub == UNTOUCHED then
      made.rub = -1 - ink
    end
    local under = below[cell]
    if under < 0 then
      return DEAD
    end
    if solid(made, under, ink, open) then
      return cell
    end
    cell = under
    if path then
      table.insert(path, cell)
    end
    if cell == made.exit then
      return HOME
    end
  end
end

local function walk(made, cell, ink, floor, direction, open)
  if axis(direction) == axis(RISE[floor]) then
    return cell
  end
  local ahead = made.near[direction][cell]
  if ahead < 0 then
    return DEAD
  end
  if not solid(made, ahead, ink, open) then
    return ahead
  end
  local above = made.near[RISE[floor]]
  local top, head = above[ahead], above[cell]
  if top < 0 or head < 0 or solid(made, top, ink, open) or solid(made, head, ink, open) then
    return cell
  end
  return top
end

local function rest(made, selves, paths, before)
  local turned = {}
  for _ = 1, 12 do
    local open = held(made, selves)
    local moved = false
    for ink = 1, 3 do
      local state = selves[ink]
      if state < 0 then
        continue
      end
      local floor = floorOf(made, state)
      local cell = settle(made, state % made.count, ink, floor, open, paths and paths[ink])
      local after = if cell < 0 then cell else cell + (floor - 1) * made.count
      if after ~= state then
        selves[ink] = after
        moved = true
      end
      local curl = after >= 0 and not turned[ink] and made.curl[cell]
      if curl and not (before and before[ink] == after) then
        local pair = CURLS[curl]
        local other = if floor == pair[1] then pair[2] elseif floor == pair[2] then pair[1] else nil
        if other then
          turned[ink] = other
          selves[ink] = cell + (other - 1) * made.count
          moved = true
        end
      end
    end
    if not moved and held(made, selves) == open then
      break
    end
  end
  return turned
end

function Rules.press(made, selves, direction)
  made.rub = selves.rub
  local open = held(made, selves)
  local after = table.clone(selves)
  local paths = { {}, {}, {} }
  local erased
  for ink = 1, 3 do
    local state = selves[ink]
    if state < 0 then
      continue
    end
    local cell = state % made.count
    local floor = floorOf(made, state)
    local to = walk(made, cell, ink, floor, direction, open)
    local ahead = made.near[direction][cell]
    if
      to == cell
      and made.rub == -1 - ink
      and axis(direction) ~= axis(RISE[floor])
      and made.solid[ahead] ~= 0
    then
      erased = ahead
    end
    after[ink] = if to == made.exit
      then HOME
      elseif to < 0 then DEAD
      else to + (floor - 1) * made.count
    if to >= 0 and to ~= cell then
      table.insert(paths[ink], to)
    end
  end
  if erased then
    made.rub = erased
  end
  local turned = rest(made, after, paths, selves)
  after.rub = made.rub
  return { selves = after, paths = paths, turned = turned, erased = erased }
end

function Rules.waiting(made)
  local selves = { made.start, made.start + made.count, made.start + 2 * made.count }
  selves.rub = UNTOUCHED
  return selves
end

function Rules.begin(made)
  made.rub = UNTOUCHED
  local selves = Rules.waiting(made)
  local paths = { {}, {}, {} }
  local turned = rest(made, selves, paths)
  selves.rub = made.rub
  return { selves = selves, paths = paths, turned = turned }
end

return Rules
