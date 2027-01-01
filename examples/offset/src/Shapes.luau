local Shapes = {}

local function room(tools, n)
  tools.box(7, { 0, 0, 0 }, { n, 0, n })
  tools.box(7, { 0, 0, 0 }, { 0, n, n })
  tools.box(7, { 0, 0, 0 }, { n, n, 0 })
end

local function star(tools, n, k)
  for i = 0, n do
    for j = 0, math.min(n, n + k - i) do
      tools.box(7, { i, 0, j })
      tools.box(7, { 0, i, j })
      tools.box(7, { i, j, 0 })
    end
  end
end

local function pile(tools, n, k)
  for x = 1, n do
    for y = 1, n do
      for z = 1, n do
        if x + y + z - 3 < k then
          tools.box(7, { x, y, z })
        end
      end
    end
  end
end

local shapes = {
  room = room,
  star = star,
}

function shapes.heap(tools, n, k)
  room(tools, n)
  pile(tools, n, k)
end

function shapes.heapstar(tools, n, k)
  star(tools, n, n - 3)
  pile(tools, n, k)
end

function shapes.rift(tools, n, k)
  star(tools, n, n - 2)
  tools.cut({ k, 0, 1 }, { k, 0, 2 })
  tools.cut({ 0, 1, k }, { 0, 2, k })
  tools.cut({ 1, k, 0 }, { 2, k, 0 })
end

function shapes.crown(tools, n, k)
  room(tools, n)
  for i = k, n, 2 do
    tools.cut({ i, 0, n })
    tools.cut({ n, i, 0 })
    tools.cut({ 0, n, i })
    tools.cut({ n, 0, i })
    tools.cut({ i, n, 0 })
    tools.cut({ 0, i, n })
  end
end

function shapes.windows(tools, n, k)
  room(tools, n)
  tools.cut({ k, 0, k }, { k + 1, 0, k + 1 })
  tools.cut({ 0, k, k }, { 0, k + 1, k + 1 })
  tools.cut({ k, k, 0 }, { k + 1, k + 1, 0 })
end

function Shapes.plate(given)
  local plate = table.clone(given)
  plate.size = given.side + 3
  function plate.make(tools)
    shapes[given.shape[1]](tools, given.side, given.shape[2])
    local x, y, z = unpack(given.exit)
    local corner = { x - 1, y - 1, z - 1 }
    tools.box(7, corner, { x - 1, y, z })
    tools.box(7, corner, { x, y - 1, z })
    tools.box(7, corner, { x, y, z - 1 })
    for _, block in given.blocks do
      tools[block[1]](select(2, unpack(block)))
    end
    if given.mark then
      tools.mark(given.mark)
    end
    for _, curl in given.curls or {} do
      tools.curl(curl[1], curl[2])
    end
    tools.cut(given.exit)
  end
  return plate
end

return Shapes
