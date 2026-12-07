-- membrane: the pictures
--
-- The skin in perspective, seen from the front and above: a sheet of
-- 16 x 8 nodes, lit from the back left, each cell of the mesh shaded by how
-- it faces the light, back to front (painter's order). The frame is dark,
-- the fixed rim a bright line, and on the screen's own edges the classic
-- notation of a surface glued from a square: edges marked alike are one
-- edge, an arrow reversed is a flip.

local View = {}

local floor, sqrt, max, min = math.floor, math.sqrt, math.max, math.min

local function lv(x)
  x = floor(x + 0.5)
  if x < 0 then return 0 elseif x > 15 then return 15 end
  return x
end
View.lv = lv

-- A perspective camera looking at the origin from the front (+Y) and
-- above, fitted so the flat sheet of half-sizes hw x hh fills the box.
function View.camera(o)
  local ce, se = math.cos(o.elev), math.sin(o.elev)
  local D = o.dist
  local function raw(X, Y, Z)
    local depth = D - Y * ce - Z * se
    return X / depth, (Y * se - Z * ce) / depth
  end
  local ax0, ax1, ay0, ay1 = math.huge, -math.huge, math.huge, -math.huge
  for _, c in ipairs({ { -o.hw, -o.hh }, { o.hw, -o.hh }, { o.hw, o.hh }, { -o.hw, o.hh } }) do
    local x, y = raw(c[1], c[2], 0)
    ax0, ax1 = min(ax0, x), max(ax1, x)
    ay0, ay1 = min(ay0, y), max(ay1, y)
  end
  local f = min((o.x1 - o.x0) / (ax1 - ax0), (o.y1 - o.y0) / (ay1 - ay0))
  local cx = (o.x0 + o.x1) / 2 - f * (ax0 + ax1) / 2
  local cy = (o.y0 + o.y1) / 2 - f * (ay0 + ay1) / 2
  return function(X, Y, Z)
    local depth = D - Y * ce - Z * se
    return cx + f * X / depth, cy + f * (Y * se - Z * ce) / depth
  end
end

-- light from the back left, above
local LX, LY, LZ = -0.45, -0.55, 0.7
do
  local l = sqrt(LX * LX + LY * LY + LZ * LZ)
  LX, LY, LZ = LX / l, LY / l, LZ / l
end

-- ------------------------------------------------------------------------
-- the skin page

-- display points: the 16 x 8 nodes and a ring of half-cell edge points
-- around them (ix 0..17, iy 0..9); X, Y in node steps from the centre
View.PW, View.PH = 18, 10
local PX, PY = {}, {}
for iy = 0, 9 do
  for ix = 0, 17 do
    local k = iy * 18 + ix + 1
    local x = (ix == 0) and 0.5 or ((ix == 17) and 16.5 or ix)
    local y = (iy == 0) and 0.5 or ((iy == 9) and 8.5 or iy)
    PX[k], PY[k] = x - 8.5, y - 4.5
  end
end
View.PX, View.PY = PX, PY

View.skin_cam = View.camera({ elev = 0.66, dist = 24, hw = 8, hh = 4, x0 = 8, x1 = 120, y0 = 24, y1 = 51 })

local sx, sy, lit = {}, {}, {}
local bucket = {}
for l = 0, 15 do bucket[l] = {} end
local RIM = 11

-- the light a point of the sheet catches, as a level: its slope from the
-- points either side (one-sided on the ring), Lambert, squared for
-- contrast, and the crests a little brighter
local function shade(z, k, ix, iy)
  local kl = (ix > 0) and k - 1 or k
  local kr = (ix < 17) and k + 1 or k
  local ku = (iy > 0) and k - 18 or k
  local kd = (iy < 9) and k + 18 or k
  local gx = (z[kr] - z[kl]) / (PX[kr] - PX[kl])
  local gy = (z[kd] - z[ku]) / (PY[kd] - PY[ku])
  local dif = (LZ - gx * LX - gy * LY) / sqrt(gx * gx + gy * gy + 1)
  if dif < 0 then dif = 0 end
  return 1 + 12 * dif * dif + z[k]
end

-- S.z[k] heights (node steps), S.kind[k] 0 moving, 1 frame node, 2 fixed
-- rim; S.fingers, S.flashes {k, age}; S.rule the topology's edges.
-- Hidden lines: the sheet is drawn strip by strip from the back, each strip
-- first filled black (it hides what lies behind it), then its lines, each
-- as bright as the light it catches. Frame cells are a dull plate, the
-- fixed rim a bright line.
function View.skin(S)
  local cam = View.skin_cam
  local z, kind = S.z, S.kind
  for iy = 0, 9 do
    for ix = 0, 17 do
      local k = iy * 18 + ix + 1
      sx[k], sy[k] = cam(PX[k], PY[k], z[k])
      lit[k] = shade(z, k, ix, iy)
    end
  end
  screen.aa(0)
  screen.line_width(1)
  -- segments gathered by level, then drawn a level at a time, chained
  -- where one starts at the last one's end
  -- (ia, ib: the points next to a rim segment, inside: the rim is drawn
  -- only where it holds skin)
  local function add(a, b, ia, ib)
    local l
    if kind[a] == 0 or kind[b] == 0 then l = lv((lit[a] + lit[b]) * 0.5)
    elseif kind[a] == 2 and kind[b] == 2 and ia and (kind[ia] == 0 or kind[ib] == 0) then l = RIM
    else return end
    local bk = bucket[l]
    bk[#bk + 1] = a
    bk[#bk + 1] = b
  end
  local function emit()
    for l = 0, 15 do
      local bk = bucket[l]
      local m = #bk
      if m > 0 then
        screen.level(l)
        local last = nil
        for j = 1, m, 2 do
          local a, b = bk[j], bk[j + 1]
          if a ~= last then screen.move(sx[a], sy[a]) end
          screen.line(sx[b], sy[b])
          last = b
        end
        for j = m, 1, -1 do bk[j] = nil end
        screen.stroke()
      end
    end
  end
  -- the far edge first
  for ix = 0, 16 do add(ix + 1, ix + 2, ix + 19, ix + 20) end
  emit()
  for iy = 1, 9 do
    local r0, r1 = (iy - 1) * 18, iy * 18
    -- the strip, near black; its far side a pixel low, so as not to eat
    -- the far row's line
    screen.level(1)
    screen.move(sx[r0 + 1], sy[r0 + 1] + 1)
    for ix = 1, 17 do screen.line(sx[r0 + ix + 1], sy[r0 + ix + 1] + 1) end
    for ix = 17, 0, -1 do screen.line(sx[r1 + ix + 1], sy[r1 + ix + 1]) end
    screen.close()
    screen.fill()
    -- frame cells in it
    local any = false
    for ix = 0, 16 do
      local a, b, c, d = r0 + ix + 1, r0 + ix + 2, r1 + ix + 2, r1 + ix + 1
      local ka, kb, kc, kd = kind[a], kind[b], kind[c], kind[d]
      if ka ~= 0 and kb ~= 0 and kc ~= 0 and kd ~= 0 and (ka == 1 or kb == 1 or kc == 1 or kd == 1) then
        if not any then
          screen.level(S.drawing and 6 or 3)
          any = true
        end
        screen.move(sx[a], sy[a])
        screen.line(sx[b], sy[b])
        screen.line(sx[c], sy[c])
        screen.line(sx[d], sy[d])
        screen.close()
      end
    end
    if any then screen.fill() end
    -- its lines: across, then the near row
    for ix = 0, 17 do
      local a, d = r0 + ix + 1, r1 + ix + 1
      if ix == 0 then add(a, d, a + 1, d + 1)
      elseif ix == 17 then add(a, d, a - 1, d - 1)
      else add(a, d) end
    end
    for ix = 0, 16 do
      local a = r1 + ix + 1
      if iy == 9 then add(a, a + 1, a - 18, a - 17) else add(a, a + 1) end
    end
    emit()
  end
  -- strikes: a ring spreading from the point, for a moment
  for _, f in ipairs(S.flashes) do
    local k = f.k
    local rr = 1.5 + f.age * 14
    screen.level(lv(12 * (1 - f.age / 0.35)))
    screen.move(sx[k] + rr, sy[k])
    screen.circle(sx[k], sy[k], rr)
    screen.stroke()
  end
  -- fingers resting on the skin: a fingertip and the finger above it
  for _, k in ipairs(S.fingers) do
    local x, y = floor(sx[k]) + 0.5, floor(sy[k]) + 0.5
    screen.level(0)
    screen.rect(x - 2.5, y - 9.5, 5, 9)
    screen.fill()
    screen.level(15)
    screen.move(x, y - 9)
    screen.line(x, y - 2)
    screen.stroke()
    screen.move(x + 1.5, y)
    screen.circle(x, y, 1.5)
    screen.fill()
  end
end

-- ------------------------------------------------------------------------
-- the square with arrows, on the screen's edges

-- a chevron at (x, y) pointing (dx, dy), arms 2 px
local function chevron(x, y, dx, dy)
  local px, py = -dy, dx
  screen.move(x - 2 * dx + 2 * px, y - 2 * dy + 2 * py)
  screen.line(x, y)
  screen.line(x - 2 * dx - 2 * px, y - 2 * dy - 2 * py)
  screen.stroke()
end

-- n chevrons (1 or 2) along an edge at its middle
local function arrows(x, y, dx, dy, n)
  if n == 1 then
    chevron(x + 1 * dx, y + 1 * dy, dx, dy)
  else
    chevron(x, y, dx, dy)
    chevron(x + 3 * dx, y + 3 * dy, dx, dy)
  end
end

-- the screen's border as the square: x edges (left/right) carry single
-- arrows, y edges (top/bottom) double ones; a fixed edge is a solid line
-- with a hatch, like a clamp
function View.square(rule)
  screen.aa(0)
  screen.line_width(1)
  local X0, X1, Y0, Y1 = 2.5, 125.5, 2.5, 61.5
  local function fixed_h(y, out)
    screen.level(9)
    screen.move(X0, y)
    screen.line(X1, y)
    screen.stroke()
    screen.level(4)
    for x = 6, 122, 6 do
      screen.move(x + 0.5, y + out)
      screen.line(x + 0.5 + 2 * out, y + 2 * out)
    end
    screen.stroke()
  end
  local function fixed_v(x, out)
    screen.level(9)
    screen.move(x, Y0)
    screen.line(x, Y1)
    screen.stroke()
    screen.level(4)
    for y = 6, 58, 6 do
      screen.move(x + out, y + 0.5)
      screen.line(x + 2 * out, y + 0.5 + 2 * out)
    end
    screen.stroke()
  end
  local function seam_h(y)
    screen.level(2)
    for x = 4, 124, 3 do screen.pixel(x, y - 0.5) end
    screen.fill()
  end
  local function seam_v(x)
    screen.level(2)
    for y = 4, 60, 3 do screen.pixel(x - 0.5, y) end
    screen.fill()
  end
  -- left and right: the x edges
  if rule.x then
    seam_v(X0)
    seam_v(X1)
    screen.level(15)
    -- left points up; right up too, or down for a flip
    arrows(X0, 33, 0, -1, 1)
    if rule.x == "flip" then arrows(X1, 30, 0, 1, 1) else arrows(X1, 33, 0, -1, 1) end
  else
    fixed_v(X0, -1)
    fixed_v(X1, 1)
  end
  -- top and bottom: the y edges
  if rule.y then
    seam_h(Y0)
    seam_h(Y1)
    screen.level(15)
    arrows(61, Y0, 1, 0, 2)
    if rule.y == "flip" then arrows(66, Y1, -1, 0, 2) else arrows(61, Y1, 1, 0, 2) end
  else
    fixed_h(Y0, -1)
    fixed_h(Y1, 1)
  end
end

-- ------------------------------------------------------------------------
-- the kac page: two drums side by side, their spectra under them

function View.kac_cams(drums)
  local cams = {}
  for d, D in ipairs(drums) do
    local hw, hh = (D.x1 - D.x0) / 2, (D.y1 - D.y0) / 2
    local x0 = (d == 1) and 5 or 69
    cams[d] = View.camera({ elev = 0.85, dist = 24, hw = hw, hh = hh, x0 = x0, x1 = x0 + 54, y0 = 15, y1 = 41 })
    D.xc, D.yc = (D.x0 + D.x1) / 2, (D.y0 + D.y1) / 2
    View.kac_prepare(D)
  end
  return cams
end

-- The drum's lattice for drawing: its points (inside or on the rim), its
-- cells band by band from the back (whole squares inside, half squares
-- along a diagonal edge) and the lines of each band.
function View.kac_prepare(D)
  local where = D.where
  local pts, at = {}, {}
  for y = D.y0, D.y1 do
    for x = D.x0, D.x1 do
      if where(D.poly, x, y) >= 0 then
        pts[#pts + 1] = { x = x, y = y, k = D.at[x .. "," .. y] or 0 }
        at[x .. "," .. y] = #pts
      end
    end
  end
  local function P(x, y) return at[x .. "," .. y] end
  local bands = {}
  -- the band between rows y and y - 1; far rows are the higher y
  for y = D.y1, D.y0 + 1, -1 do
    local B = { polys = {}, segs = {} }
    for x = D.x0, D.x1 - 1 do
      local a, b, c, d = P(x, y), P(x + 1, y), P(x + 1, y - 1), P(x, y - 1)
      local w = where(D.poly, x + 0.5, y - 0.5)
      if w == 1 then
        B.polys[#B.polys + 1] = { a, b, c, d }
      elseif w == 0 then
        -- a diagonal edge through the cell: keep the half inside
        for _, t in ipairs({ { a, b, c }, { a, c, d }, { a, b, d }, { b, c, d } }) do
          if t[1] and t[2] and t[3] then
            local cx = (pts[t[1]].x + pts[t[2]].x + pts[t[3]].x) / 3
            local cy = (pts[t[1]].y + pts[t[2]].y + pts[t[3]].y) / 3
            if where(D.poly, cx, cy) == 1 then B.polys[#B.polys + 1] = t end
          end
        end
      end
    end
    -- lines: its far row (again: the fill covers it), across the band,
    -- its near row
    for _, s in ipairs(D.segs) do
      local ya, yb = s[2], s[5]
      if (ya == y and yb == y) or (ya == y - 1 and yb == y) or (ya == y - 1 and yb == y - 1) then
        B.segs[#B.segs + 1] = { P(s[1], s[2]), P(s[4], s[5]) }
      end
    end
    bands[#bands + 1] = B
  end
  D.pts, D.pat, D.bands = pts, at, bands
  D.sx, D.sy, D.z, D.lit = {}, {}, {}, {}
end

-- one drum, as the skin is drawn: u[k] the height of node k (node steps)
function View.kac_drum(D, cam, u, flashes)
  local pts, sx, sy, z, lit = D.pts, D.sx, D.sy, D.z, D.lit
  for i, p in ipairs(pts) do
    z[i] = (p.k > 0) and (u[p.k] or 0) or 0
    sx[i], sy[i] = cam(p.x - D.xc, D.yc - p.y, z[i])
  end
  for i, p in ipairs(pts) do
    local at = D.pat
    local l = at[(p.x - 1) .. "," .. p.y] or i
    local r = at[(p.x + 1) .. "," .. p.y] or i
    local dn = at[p.x .. "," .. (p.y - 1)] or i
    local up = at[p.x .. "," .. (p.y + 1)] or i
    local gx = (r ~= l) and (z[r] - z[l]) / (pts[r].x - pts[l].x) or 0
    -- world Y runs against the lattice's y
    local gy = (up ~= dn) and -(z[up] - z[dn]) / (pts[up].y - pts[dn].y) or 0
    local dif = (LZ - gx * LX - gy * LY) / sqrt(gx * gx + gy * gy + 1)
    if dif < 0 then dif = 0 end
    lit[i] = 1 + 12 * dif * dif + z[i]
  end
  screen.aa(0)
  screen.line_width(1)
  for _, B in ipairs(D.bands) do
    if #B.polys > 0 then
      screen.level(1)
      for _, q in ipairs(B.polys) do
        screen.move(sx[q[1]], sy[q[1]])
        for j = 2, #q do screen.line(sx[q[j]], sy[q[j]]) end
        screen.close()
      end
      screen.fill()
    end
    for _, s in ipairs(B.segs) do
      local a, b = s[1], s[2]
      if pts[a].k > 0 or pts[b].k > 0 then
        screen.level(lv((lit[a] + lit[b]) * 0.5))
        screen.move(sx[a], sy[a])
        screen.line(sx[b], sy[b])
        screen.stroke()
      end
    end
  end
  -- the rim, fixed
  local function P(x, y) return cam(x - D.xc, D.yc - y, 0) end
  local poly = D.poly
  screen.level(12)
  local x, y = P(poly[1][1], poly[1][2])
  screen.move(x, y)
  for i = 2, #poly + 1 do
    local v = poly[(i - 1) % #poly + 1]
    x, y = P(v[1], v[2])
    screen.line(x, y)
  end
  screen.stroke()
  for _, f in ipairs(flashes) do
    local p = D.nodes[f.k]
    local fx, fy = cam(p.x - D.xc, D.yc - p.y, u[f.k] or 0)
    local rr = 1.5 + f.age * 12
    screen.level(lv(12 * (1 - f.age / 0.35)))
    screen.move(fx + rr, fy)
    screen.circle(fx, fy, rr)
    screen.stroke()
  end
end

-- the two spectra as aligned lines: drum 1 up from the middle, drum 2
-- down; each line as bright as its mode rings now (amps1, amps2 in 0..1)
function View.spectra(lam, amps1, amps2, y)
  local n = #lam
  if n == 0 then return end
  local s0, s1 = sqrt(lam[1]), sqrt(lam[n])
  local span = s1 - s0
  if span <= 0 then span = 1 end
  screen.level(2)
  screen.move(4, y + 0.5)
  screen.line(124, y + 0.5)
  screen.stroke()
  for k = 1, n do
    local x = floor(8 + (sqrt(lam[k]) - s0) / span * 112) + 0.5
    local a1, a2 = min(1, amps1[k] or 0), min(1, amps2[k] or 0)
    screen.level(lv(4 + 11 * a1))
    screen.move(x, y)
    screen.line(x, y - 2 - floor(6 * a1))
    screen.stroke()
    screen.level(lv(4 + 11 * a2))
    screen.move(x, y + 1)
    screen.line(x, y + 3 + floor(6 * a2))
    screen.stroke()
  end
end

return View
