-- the opening: sand lies on a drum skin; a mallet strikes it and the skin
-- rings in two of its modes at once (on a skin twice as wide as it is
-- tall they share a pitch). The sand dances off the moving parts and
-- gathers on the still lines between them, a Chladni figure; then it hops
-- into the title. Silent; any key skips it.

local Title = include("lib/title")

local S = {}

S.DUR = 3.3
local WORD = "membrane"
local SC = 2
local TY = 22                   -- the title's ascender line
local X0, Y0, W, H = 16, 6, 96, 48   -- the skin, twice as wide as tall
local MIX = 0.6                 -- the second mode's share
local HZ = 4                    -- how fast it is seen to move
local STRIKE = 0.45
local SX, SY = 0.3, 0.35        -- where the mallet falls, across and down
local SETTLE = 1.45             -- the figure is drawn
local HOP0, HOP = 1.65, 0.4
local GONE0, GONE1 = 1.65, 2.2  -- the skin fades, leaving the title
local SUB0 = 2.3

local function ease(x) x = util.clamp(x, 0, 1); return 1 - (1 - x) ^ 3 end
local function smooth(x) x = util.clamp(x, 0, 1); return x * x * (3 - 2 * x) end
local function lv(x) return util.clamp(math.floor(x + 0.5), 0, 15) end

-- the same scatter every time
local function hash(i, k)
  local h = math.sin(i * 12.9898 + k * 78.233) * 43758.5453
  return h - math.floor(h)
end

-- the skin's shape, x and y from 0 to 1: modes (4,1) and (2,2) of a
-- rectangle fixed at its rim. Its still lines are x = 1/2 and the two
-- curves cos(2 pi x) = -MIX cos(pi y).
local function mode(x, y)
  return math.sin(4 * math.pi * x) * math.sin(math.pi * y)
    + MIX * math.sin(2 * math.pi * x) * math.sin(2 * math.pi * y)
end

-- how hard it rings, t seconds into the opening
local function ringing(t)
  if t < STRIKE then return 0 end
  local a = t - STRIKE
  return math.min(1, a / 0.04) * math.exp(-a / 1.4)
end

-- the skin's displacement now at (x, y), from 0 to 1 across: for the grid
function S.skin(x, y, t)
  return mode(x, y) * math.cos(2 * math.pi * HZ * (t - STRIKE)) * ringing(t)
end

-- the nearest point of the still lines to (px, py), in pixels
local function still_point(px, py)
  local mx = X0 + W / 2
  local best, bx, by = math.abs(px - mx), mx, py
  for k = 0, 96 do
    local y = k / 96
    local xl = math.acos(-MIX * math.cos(math.pi * y)) / (2 * math.pi)
    for _, x in ipairs({ xl, 1 - xl }) do
      local qx, qy = X0 + x * W, Y0 + y * H
      local d = math.sqrt((qx - px) ^ 2 + (qy - py) ^ 2)
      if d < best then best, bx, by = d, qx, qy end
    end
  end
  return bx, by
end

-- a grain per cell of the title, strewn over the skin
local cells, x0
local function layout()
  if cells then return end
  cells = Title.cell_list(WORD, SC)
  x0 = math.floor(64 - Title.cells(WORD) * SC / 2)
  local tw = Title.cells(WORD) * SC
  for n, c in ipairs(cells) do
    c.sx = X0 + 2 + hash(n, 1) * (W - 4)
    c.sy = Y0 + 2 + hash(n, 2) * (H - 4)
    c.nx, c.ny = still_point(c.sx, c.sy)
    c.t_on = 0.05 + hash(n, 3) * 0.25
    c.a = hash(n, 4) * 2 * math.pi
    c.t = HOP0 + c[1] / tw * 0.25 + hash(n, 5) * 0.06
  end
end

-- a grain on the skin: drifting to its still line, jumping about as hard
-- as the skin moves under it
local function grain(c, t)
  local m = smooth((t - STRIKE) / (SETTLE - STRIKE))
  local x = c.sx + (c.nx - c.sx) * m
  local y = c.sy + (c.ny - c.sy) * m
  local u = mode((x - X0) / W, (y - Y0) / H) * ringing(t)
  local j = math.abs(u) * 2.2 * math.sin(t * 47 + c.a * 5)
  return x + math.cos(c.a) * j, y + math.sin(c.a) * j
end

function S.draw(t)
  layout()
  screen.clear()
  screen.aa(0)
  screen.line_width(1)
  local fade = 1
  if t > S.DUR - 0.4 then fade = util.clamp((S.DUR - t) / 0.4, 0, 1) end
  local keep = (1 - util.clamp((t - GONE0) / (GONE1 - GONE0), 0, 1)) * fade
  local show = ease(t / 0.3) * keep
  if show > 0 then
    -- the rim
    screen.level(lv(6 * show))
    screen.rect(X0 - 0.5, Y0 - 0.5, W + 1, H + 1)
    screen.stroke()
    -- the lattice, a node per key, each as bright as it moves (as on the grid)
    for j = 1, 8 do
      for i = 1, 16 do
        local u = math.abs(S.skin((i - 0.5) / 16, (j - 0.5) / 8, t))
        screen.level(lv((1 + 5 * u) * show))
        screen.rect(X0 + (i - 1) * W / 16 + 3, Y0 + (j - 1) * H / 8 + 3, 1, 1)
        screen.fill()
      end
    end
  end
  -- the mallet: closing in on its point, then the strike spreading
  local px, py = X0 + SX * W, Y0 + SY * H
  local a = t - STRIKE
  if a > -0.2 and a < 0 then
    local r = 1 - a * 25
    screen.level(lv((10 + a * 30) * fade))
    screen.move(px + r, py)
    screen.circle(px, py, r)
    screen.stroke()
  elseif a >= 0 and a < 0.35 then
    local r = 1 + a * 40
    screen.level(lv(12 * (1 - a / 0.35) * fade))
    screen.move(px + r, py)
    screen.circle(px, py, r)
    screen.stroke()
    if a < 0.08 then
      screen.level(lv(15 * fade))
      screen.rect(math.floor(px) - 1, math.floor(py) - 1, 3, 3)
      screen.fill()
    end
  end
  -- the sand: strewn, dancing to the still lines, then hopping to the title
  for _, c in ipairs(cells) do
    if t >= c.t_on then
      local u = (t - c.t) / HOP
      if u < 0 then
        local x, y = grain(c, t)
        local drop = 1 - ease((t - c.t_on) / 0.15)
        screen.level(lv((12 - 6 * drop) * fade))
        screen.rect(math.floor(x + 0.5), math.floor(y - 4 * drop + 0.5), 1, 1)
        screen.fill()
      else
        local e = ease(u)
        local tx, ty = x0 + c[1], TY + c[2]
        local x = c.nx + (tx - c.nx) * e
        local y = c.ny + (ty - c.ny) * e - math.sin(e * math.pi) * 6
        local sz = (u >= 1 or e > 0.5) and SC or 1
        screen.level(lv(((u >= 1) and 15 or 12 + 3 * e) * fade))
        screen.rect(math.floor(x + 0.5), math.floor(y + 0.5), sz, sz)
        screen.fill()
      end
    end
  end
  -- the line under it
  if t > SUB0 then
    screen.font_face(1)
    screen.font_size(8)
    screen.level(lv(util.clamp((t - SUB0) / 0.35, 0, 1) * 10 * fade))
    screen.move(64, 60)
    screen.text_center("a drum skin and its modes")
  end
end

return S
