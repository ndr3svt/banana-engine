local AssetService = game:GetService("AssetService")

local Digits = require(script.Parent.Digits)
local Rules = require(script.Parent.Rules)

local Press = {}

local INK = { Color3.fromHex("1482d6"), Color3.fromHex("ff488c"), Color3.fromHex("ffbe14") }
local PENCIL = Color3.fromHex("6a3df0")
local STOCK = {
  morning = { Color3.fromHex("eceadf"), Color3.fromHex("d6d0bb") },
  evening = { Color3.fromHex("e9e2ea"), Color3.fromHex("cdc0d6") },
  noon = { Color3.fromHex("e3eadf"), Color3.fromHex("bfd0bd") },
  night = { Color3.fromHex("e3e8f0"), Color3.fromHex("b4c2d8") },
}
local WHITE = Color3.new(1, 1, 1)
local LIGHT = { Vector3.new(0.42, 1, 0.23), Vector3.new(1, 0.23, 0.42), Vector3.new(0.23, 0.42, 1) }
local FACES = {
  { out = Vector3.yAxis, right = -Vector3.xAxis, down = -Vector3.zAxis, side = Enum.NormalId.Top },
  {
    out = Vector3.xAxis,
    right = -Vector3.zAxis,
    down = -Vector3.yAxis,
    side = Enum.NormalId.Right,
  },
  { out = Vector3.zAxis, right = Vector3.xAxis, down = -Vector3.yAxis, side = Enum.NormalId.Back },
}
local ORDER = { 2, 1, 3 }
local DOTS = { { 8, 2 }, { 2, 8 }, { 8, 0 } }

local SHEET = 1024
local TILE = 64
local GUTTER = 2
local FACE = TILE - 2 * GUTTER
local BLOCK = 4
local BLOCKS = FACE / BLOCK
local SHADES = 8
local PIXELS = FACE * FACE

Press.INK = INK
Press.PENCIL = PENCIL
Press.STOCK = STOCK
Press.FACES = FACES

local function pause(clock)
  if os.clock() - clock.at > clock.slice then
    task.wait()
    clock.at = os.clock()
  end
end

function Press.clock(slice)
  return { at = os.clock(), slice = slice }
end

local function mixed(ink, amount)
  return WHITE:Lerp(ink, amount)
end

local function times(a, b)
  return Color3.new(a.R * b.R, a.G * b.G, a.B * b.B)
end

local function packed(color, alpha)
  local r, g, b = math.round(color.R * 255), math.round(color.G * 255), math.round(color.B * 255)
  return bit32.bor(r, bit32.lshift(g, 8), bit32.lshift(b, 16), bit32.lshift(alpha, 24))
end

local function struck(paper, levels)
  local color = paper
  for ink = 1, 3 do
    local level = levels[ink]
    color = times(color, mixed(INK[ink], math.min(level, 2) * 0.48))
    color = times(color, mixed(INK[ink], math.max(level - 2, 0) * 0.4))
  end
  return color
end
Press.struck = struck

local screens = {}
for ink, turn in DOTS do
  local first, second = buffer.create(PIXELS), buffer.create(PIXELS)
  for y = 0, FACE - 1 do
    for x = 0, FACE - 1 do
      local u, v = (x + 0.5) / FACE, (y + 0.5) / FACE
      local a = (turn[1] * u + turn[2] * v) * 2 * math.pi
      local b = (turn[1] * v - turn[2] * u) * 2 * math.pi
      local at = y * FACE + x
      local wave = 0.5 + 0.25 * (math.cos(a) + math.cos(b))
      buffer.writeu8(first, at, math.round((1 - wave) * 255))
      buffer.writeu8(second, at, math.round(wave * 255))
    end
  end
  screens[ink] = { first, second }
end

local function palette(stock, solid)
  local colors = table.create(125)
  for index = 0, 124 do
    local levels = { index % 5, (index // 5) % 5, index // 25 }
    local bare = index == 0 and not solid
    colors[index] = packed(struck(STOCK[stock][1], levels), if bare then 96 else 255)
  end
  return colors
end

local function shaded(made, from, toward, ink)
  local x, y, z = math.floor(from.X), math.floor(from.Y), math.floor(from.Z)
  local size = made.size
  local solid = made.solid
  local tx, ty, tz =
    (x + 1 - from.X) / toward.X, (y + 1 - from.Y) / toward.Y, (z + 1 - from.Z) / toward.Z
  local dx, dy, dz = 1 / toward.X, 1 / toward.Y, 1 / toward.Z
  local bit = ink - 1
  while x < size and y < size and z < size do
    if bit32.extract(solid[x + size * (y + size * z)], bit) == 1 then
      return 1
    end
    if tx < ty and tx < tz then
      x += 1
      tx += dx
    elseif ty < tz then
      y += 1
      ty += dy
    else
      z += 1
      tz += dz
    end
  end
  return 0
end

local function at(made, where)
  local size = made.size
  if math.min(where.X, where.Y, where.Z) < 0 or math.max(where.X, where.Y, where.Z) >= size then
    return 0
  end
  return made.solid[where.X + size * (where.Y + size * where.Z)]
end

local function strip(levels, side, from, to, level)
  for run = 0, FACE - 1 do
    for deep = from, to do
      local x = if side == 1 then deep elseif side == 2 then FACE - 1 - deep else run
      local y = if side == 3 then deep elseif side == 4 then FACE - 1 - deep else run
      buffer.writeu8(levels, y * FACE + x, level)
    end
  end
end

local work = { buffer.create(PIXELS), buffer.create(PIXELS), buffer.create(PIXELS) }

local function fill(levels, ink, tones, hits)
  local first, second = screens[ink][1], screens[ink][2]
  for row = 0, BLOCKS - 1 do
    for column = 0, BLOCKS - 1 do
      local block = row * BLOCKS + column + 1
      local tone, hit = tones[block], hits[block]
      for y = row * BLOCK, row * BLOCK + BLOCK - 1 do
        for p = y * FACE + column * BLOCK, y * FACE + column * BLOCK + BLOCK - 1 do
          local over = tone - buffer.readu8(first, p)
          local level = if over < -16 then 0 elseif over < 16 then 1 else 2
          if level == 2 and hit > 8 then
            local again = hit - buffer.readu8(second, p)
            level = if again < -16 then 2 elseif again < 16 then 3 else 4
          end
          buffer.writeu8(levels, p, level)
        end
      end
    end
  end
end

local function bilinear(grid, width, u, v)
  local x, y = math.clamp(u * width - 0.5, 0, width - 1), math.clamp(v * width - 0.5, 0, width - 1)
  local left, top = math.min(math.floor(x), width - 2), math.min(math.floor(y), width - 2)
  local a, b = x - left, y - top
  local index = top * width + left + 1
  return (grid[index] * (1 - a) + grid[index + 1] * a) * (1 - b)
    + (grid[index + width] * (1 - a) + grid[index + width + 1] * a) * b
end

local function toned(made, where, face, ink)
  local out, right, down = FACES[face].out, FACES[face].right, FACES[face].down
  local front = where + out
  local function hard(r, d)
    return if Rules.inks(at(made, front + right * r + down * d), ink) then 1 else 0
  end
  local function crowd(r, d)
    local a, b = hard(r, 0), hard(0, d)
    return if a + b == 2 then 1 else (a + b + hard(r, d)) / 3
  end
  local corners = { crowd(-1, -1), crowd(1, -1), crowd(-1, 1), crowd(1, 1) }
  local center = where + Vector3.new(0.5, 0.5, 0.5) + out * 0.504
  local lit = table.create(SHADES * SHADES)
  local light = LIGHT[ink]
  for row = 0, SHADES - 1 do
    for column = 0, SHADES - 1 do
      local from = center
        + right * ((column + 0.5) / SHADES - 0.5)
        + down * ((row + 0.5) / SHADES - 0.5)
      table.insert(lit, shaded(made, from, light, ink))
    end
  end
  local floor = face == ink
  local turn = (ORDER[face] - ORDER[ink]) % 3
  local base = if floor then 0.8 elseif turn == 1 then 0.15 else 0.26
  local tones, hits = table.create(BLOCKS * BLOCKS), table.create(BLOCKS * BLOCKS)
  local sum = 0
  for row = 0, BLOCKS - 1 do
    for column = 0, BLOCKS - 1 do
      local u, v = (column + 0.5) / BLOCKS, (row + 0.5) / BLOCKS
      local crowded = (corners[1] * (1 - u) + corners[2] * u) * (1 - v)
        + (corners[3] * (1 - u) + corners[4] * u) * v
      local dark = math.clamp(bilinear(lit, SHADES, u, v) * 0.6 + crowded * 0.46, 0, 1)
      sum += dark
      table.insert(tones, math.round((base + (1 - base) * dark * 0.92) * 255))
      table.insert(hits, math.round(dark * (if floor then 0.42 else 0.18) * 255))
    end
  end
  local edges = {}
  for side, step in { -right, right, -down, down } do
    local raised = Rules.inks(at(made, front + step), ink)
    local level = Rules.inks(at(made, where + step), ink)
    edges[side] = if raised then 2 elseif level then 0 else 1
  end
  return tones, hits, edges, sum
end

local function engrave(levels, edges)
  for side, kind in edges do
    if kind == 0 then
      for run = 0, FACE - 1 do
        local x = if side == 1 then 0 elseif side == 2 then FACE - 1 else run
        local y = if side == 3 then 0 elseif side == 4 then FACE - 1 else run
        local p = y * FACE + x
        buffer.writeu8(levels, p, buffer.readu8(levels, p) // 2)
      end
    end
  end
  for side, kind in edges do
    if kind == 2 then
      strip(levels, side, 0, 0, 3)
    end
  end
  for side, kind in edges do
    if kind == 1 then
      strip(levels, side, 0, 2, 4)
    end
  end
end

local function ring(levels)
  for y = 0, FACE - 1 do
    for x = 0, FACE - 1 do
      local away = math.sqrt((x + 0.5 - FACE / 2) ^ 2 + (y + 0.5 - FACE / 2) ^ 2) / FACE
      if math.abs(away - 0.2) < 0.035 then
        buffer.writeu8(levels, y * FACE + x, 4)
      end
    end
  end
end

local function composite(mask, colors)
  local pixels = buffer.create(TILE * TILE * 4)
  local first = if Rules.inks(mask, 1) then work[1] else nil
  local second = if Rules.inks(mask, 2) then work[2] else nil
  local third = if Rules.inks(mask, 3) then work[3] else nil
  for y = 0, TILE - 1 do
    local row = math.clamp(y - GUTTER, 0, FACE - 1) * FACE
    for x = 0, TILE - 1 do
      local p = row + math.clamp(x - GUTTER, 0, FACE - 1)
      local index = (if first then buffer.readu8(first, p) else 0)
        + (if second then buffer.readu8(second, p) * 5 else 0)
        + (if third then buffer.readu8(third, p) * 25 else 0)
      buffer.writeu32(pixels, (y * TILE + x) * 4, colors[index])
    end
  end
  return pixels
end

local function dashed(ink, paper)
  local pixels = buffer.create(TILE * TILE * 4)
  for y = 0, TILE - 1 do
    for x = 0, TILE - 1 do
      local u = math.clamp((x - GUTTER + 0.5) / FACE, 0, 1)
      local v = math.clamp((y - GUTTER + 0.5) / FACE, 0, 1)
      local across, along = math.min(u, 1 - u), math.min(v, 1 - v)
      if math.min(across, along) < 0.06 then
        local run = if across < along then v else u
        local on = (run * 4 + 0.25) % 1 > 0.5
        local color = if on then ink else paper
        if color then
          buffer.writeu32(pixels, (y * TILE + x) * 4, color)
        end
      end
    end
  end
  return pixels
end

local function inked(mask)
  return {
    if Rules.inks(mask, 1) then 4 else 0,
    if Rules.inks(mask, 2) then 4 else 0,
    if Rules.inks(mask, 3) then 4 else 0,
  }
end

function Press.sheets()
  local sheets = { images = {}, count = 0, known = {} }
  function sheets.add(pixels)
    local per = SHEET // TILE
    local index = sheets.count % (per * per)
    if index == 0 then
      local image = AssetService:CreateEditableImage({ Size = Vector2.new(SHEET, SHEET) })
      table.insert(sheets.images, image)
    end
    sheets.count += 1
    local corner = Vector2.new(index % per, index // per) * TILE
    local image = sheets.images[#sheets.images]
    image:WritePixelsBuffer(corner, Vector2.new(TILE, TILE), pixels)
    return { image = image, corner = corner + Vector2.new(GUTTER, GUTTER) }
  end
  function sheets.destroy()
    for _, image in sheets.images do
      image:Destroy()
    end
  end
  return sheets
end

function Press.lay(tile, parent, side, studs, zindex)
  local texture = Instance.new("Texture")
  texture.Face = side
  texture.StudsPerTileU = SHEET / FACE * studs
  texture.StudsPerTileV = SHEET / FACE * studs
  texture.OffsetStudsU = tile.corner.X / FACE * studs
  texture.OffsetStudsV = tile.corner.Y / FACE * studs
  texture.TextureContent = Content.fromObject(tile.image)
  texture.ZIndex = zindex or 1
  texture.Parent = parent
  return texture
end

local function face(made, sheets, where, side, mask, colors, solid, gate)
  local key = { side, mask, if solid then 1 else 0, if gate then 1 else 0 }
  local shades = {}
  for ink = 1, 3 do
    if Rules.inks(mask, ink) then
      local tones, hits, edges, sum = toned(made, where, side, ink)
      if gate then
        edges = { 1, 1, 1, 1 }
      end
      shades[ink] = { tones, hits, edges }
      table.insert(key, table.concat(edges))
      table.insert(key, if sum == 0 then "-" else table.concat(tones, " "))
    end
  end
  local name = table.concat(key, "/")
  local known = sheets.known[name]
  if known then
    return known
  end
  for ink, shade in shades do
    fill(work[ink], ink, shade[1], shade[2])
    engrave(work[ink], shade[3])
    if gate then
      ring(work[ink])
    end
  end
  local tile = sheets.add(composite(mask, colors))
  sheets.known[name] = tile
  return tile
end

function Press.faces(made, stock, clock, sheets)
  local full, thin = palette(stock, true), palette(stock, false)
  local cells = {}
  for cell = 0, made.count - 1 do
    local solid, gate = made.solid[cell], made.gate[cell]
    if solid == 0 and gate == 0 then
      continue
    end
    local where = Rules.place(made, cell)
    local laid = { cell = cell, where = where, solid = solid, gate = gate, tiles = {}, away = {} }
    for side, way in FACES do
      local covered = at(made, where + way.out)
      local mask = bit32.band(solid + gate, bit32.bnot(covered))
      if mask ~= 0 then
        local colors = if solid == 7 then full else thin
        laid.tiles[side] = face(made, sheets, where, side, mask, colors, solid == 7, gate ~= 0)
        if gate ~= 0 then
          local name = "dash" .. mask
          local tile = sheets.known[name]
          if not tile then
            local ink = packed(struck(STOCK[stock][1], inked(mask)), 255)
            tile = sheets.add(dashed(ink, packed(STOCK[stock][1], 255)))
            sheets.known[name] = tile
          end
          laid.away[side] = tile
        end
        pause(clock)
      end
    end
    if next(laid.tiles) or solid == 7 then
      table.insert(cells, laid)
    end
  end
  return cells
end

function Press.trace(sheets)
  local tile = sheets.known.trace
  if not tile then
    tile = sheets.add(dashed(packed(PENCIL, 220), nil))
    sheets.known.trace = tile
  end
  return tile
end

local function drawn(size, clock, paint)
  local image = AssetService:CreateEditableImage({ Size = Vector2.new(size, size) })
  local pixels = buffer.create(size * size * 4)
  for y = 0, size - 1 do
    if clock then
      pause(clock)
    end
    for x = 0, size - 1 do
      local color, alpha = paint((x + 0.5) / size * 2 - 1, (y + 0.5) / size * 2 - 1)
      if alpha > 0 then
        buffer.writeu32(pixels, (y * size + x) * 4, packed(color, math.round(alpha * 255)))
      end
    end
  end
  image:WritePixelsBuffer(Vector2.zero, Vector2.new(size, size), pixels)
  return image
end

local function line(away, half)
  return math.clamp((half - away) / 0.02 + 0.5, 0, 1)
end

local function cross(x, y, grown)
  local away = math.sqrt(x * x + y * y)
  local bars = math.max(
    line(math.abs(x), 0.045 + grown) * line(math.abs(y), 0.94 + grown),
    line(math.abs(y), 0.045 + grown) * line(math.abs(x), 0.94 + grown)
  )
  return math.max(line(math.abs(away - 0.56), 0.065 + grown), bars), away
end

function Press.register(stock, home, clock)
  local paper = STOCK[stock][1]
  return drawn(160, clock, function(x, y)
    local levels = {}
    local most = 0
    for ink, shift in { { -0.018, 0.012 }, { 0.02, 0.008 }, { 0, -0.022 } } do
      local value, away = cross(x + shift[1], y + shift[2], 0)
      if home[ink] then
        value = math.max(value, line(away, 0.38))
      end
      levels[ink] = value * 4
      most = math.max(most, value)
    end
    local halo = cross(x, y, 0.055)
    return struck(paper, levels), math.max(most, halo)
  end)
end

function Press.target(stock, ink, pressed, clock)
  local paper = STOCK[stock][1]
  return drawn(128, clock, function(x, y)
    local away = math.sqrt(x * x + y * y) / 2
    local value = math.max(line(math.abs(away - 0.39), 0.035), line(math.abs(away - 0.23), 0.03))
    value = math.max(value, line(away, if pressed then 0.33 else 0.09))
    local levels = { 0, 0, 0 }
    levels[ink] = value * 4
    return struck(paper, levels), line(away, 0.44)
  end)
end

local function speckle(x, y)
  return math.noise(x, y, 3.7) * 0.5 + math.noise(x * 2.3, y * 2.3, 9.1) * 0.5
end

local function paperground(image, stock, clock)
  local size = image.Size
  local width, height = size.X // 4, size.Y // 4
  local pixels = buffer.create(width * height * 4)
  local paper, edge = STOCK[stock][1], STOCK[stock][2]
  for y = 0, height - 1 do
    pause(clock)
    for x = 0, width - 1 do
      local away = math.sqrt((x / width - 0.5) ^ 2 + ((y / height - 0.5) * 0.9) ^ 2)
      local k = math.clamp((away - 0.25) / 0.55, 0, 1)
      local shade = paper:Lerp(edge, k * k * (3 - 2 * k))
      local grain = 0.985 + 0.05 * speckle(x * 0.31, y * 1.37)
      buffer.writeu32(
        pixels,
        (y * width + x) * 4,
        packed(
          Color3.new(
            math.min(1, shade.R * grain),
            math.min(1, shade.G * grain),
            math.min(1, shade.B * grain)
          ),
          255
        )
      )
    end
  end
  local small = AssetService:CreateEditableImage({ Size = Vector2.new(width, height) })
  small:WritePixelsBuffer(Vector2.zero, small.Size, pixels)
  image:DrawImageTransformed(
    size / 2,
    Vector2.new(size.X / width, size.Y / height),
    0,
    small,
    { CombineType = Enum.ImageCombineType.Overwrite }
  )
  small:Destroy()
end

local function scenery(plate, ink, x, y)
  local tone = 0
  local sun, glow, hill = plate.sun[ink], plate.glow[ink], plate.hill[ink]
  if sun and (x - sun[1]) ^ 2 + (y - sun[2]) ^ 2 < sun[3] ^ 2 then
    tone = sun[4] * (1 - 0.5 * (y - sun[2] + sun[3]) / (2 * sun[3]))
  end
  if glow then
    local k = math.clamp((y - glow[1]) / (glow[2] - glow[1]), 0, 1)
    tone = math.max(tone, glow[4] * k ^ 1.5)
  end
  if hill then
    local top = hill[1]
      + hill[2] * (0.6 * math.sin(x * hill[3]) + 0.4 * math.sin(x * hill[3] * 2.3 + 1.7))
    if y < top then
      tone = math.max(tone, hill[4] * (0.7 + 0.3 * math.min(1, (top - y) * 4)))
    end
  end
  return tone
end

local ANGLES = { math.rad(15), math.rad(75), 0 }

local function rows(text)
  local spans = {}
  for count, runs in string.gmatch(text, "(%d+):([%d ]*)") do
    local edges = {}
    for edge in string.gmatch(runs, "%d+") do
      table.insert(edges, tonumber(edge) / 1000)
    end
    for _ = 1, tonumber(count) do
      table.insert(spans, edges)
    end
  end
  return spans
end

Press.rows = rows

local function numeral(image, number, ink, center, baseline, em, pitch, clock)
  local digits = string.split(tostring(number), "")
  local width = 0
  for _, digit in digits do
    width += Digits[tonumber(digit)].width * em
  end
  local left = center - width / 2
  local top = baseline - Digits.top * em
  local tall = (Digits.top - Digits.bottom) * em
  local corner = Vector2.new(math.max(0, math.floor(left)), math.max(0, math.floor(top)))
  local size = Vector2.new(
    math.min(image.Size.X - corner.X, math.ceil(width) + 1),
    math.min(image.Size.Y - corner.Y, math.ceil(tall) + 1)
  )
  local pixels = image:ReadPixelsBuffer(corner, size)
  local color = mixed(INK[ink], 0.9)
  local cos, sin =
    math.cos(ANGLES[ink]) * 2 * math.pi / pitch, math.sin(ANGLES[ink]) * 2 * math.pi / pitch
  local tint = { color.R, color.G, color.B }
  for _, name in digits do
    local digit = tonumber(name)
    local spans = rows(Digits[digit].rows)
    for y = 0, size.Y - 1 do
      pause(clock)
      local edges = spans[math.floor((y + corner.Y - top) / tall * #spans) + 1]
      for run = 1, if edges then #edges else 0, 2 do
        local from = math.max(0, math.round(left + edges[run] * em - corner.X))
        local to = math.min(size.X - 1, math.round(left + edges[run + 1] * em - corner.X) - 1)
        for x = from, to do
          local px, py = x + corner.X, y + corner.Y
          local wave = math.cos(px * cos - py * sin) + math.cos(px * sin + py * cos)
          local cover = math.clamp(wave * 1.3 + 0.62, 0, 1)
          if cover > 0 then
            local p = (y * size.X + x) * 4
            for channel = 0, 2 do
              local before = buffer.readu8(pixels, p + channel)
              local after = before * (1 - cover + cover * tint[channel + 1])
              buffer.writeu8(pixels, p + channel, math.round(after))
            end
          end
        end
      end
    end
    left += Digits[digit].width * em
  end
  image:WritePixelsBuffer(corner, size, pixels)
end

function Press.backdrop(plate, number, aspect, bleed, clock)
  local size = if aspect >= 1
    then Vector2.new(SHEET, math.round(SHEET / aspect))
    else Vector2.new(math.round(SHEET * aspect), SHEET)
  local image = AssetService:CreateEditableImage({ Size = size })
  paperground(image, plate.stock, clock)
  pause(clock)
  local unit = size.Y / bleed
  local pitch = math.max(unit * 0.0107, 5)
  local middle = size / 2
  local reach = math.ceil(middle.Magnitude / pitch)
  for ink = 1, 3 do
    local cos, sin = math.cos(ANGLES[ink]), math.sin(ANGLES[ink])
    local color = mixed(INK[ink], 0.9)
    for row = -reach, reach do
      for column = -reach, reach do
        local a, b = column * pitch, row * pitch
        local x, y = middle.X + a * cos + b * sin, middle.Y - a * sin + b * cos
        if x > -pitch and y > -pitch and x < size.X + pitch and y < size.Y + pitch then
          local tone = scenery(plate, ink, (x - middle.X) / unit, (middle.Y - y) / unit)
          if tone > 0.015 then
            image:DrawCircle(
              Vector2.new(x, y),
              pitch * math.sqrt(tone / math.pi),
              color,
              0,
              Enum.ImageCombineType.Multiply,
              Enum.AntiAliasing.Enabled,
              Enum.ImageAlphaType.LockCanvasAlpha
            )
          end
        end
      end
      pause(clock)
    end
  end
  local narrow = aspect < 1
  local em = unit * (if narrow then 0.26 else 0.74) * (if number > 9 then 0.8 else 1)
  local across = if narrow then -0.27 elseif number % 2 == 0 then 0.29 else -0.295
  local baseline = if narrow then 0.955 else 0.065 + em / unit * 0.88
  numeral(
    image,
    number,
    plate.roll + 1,
    middle.X + across * (size.X / bleed),
    middle.Y + (baseline - 0.5) * unit,
    em,
    pitch,
    clock
  )
  return image
end

return Press
