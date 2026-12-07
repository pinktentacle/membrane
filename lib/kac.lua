-- membrane: two drums that sound the same
--
-- Gordon, Webb and Wolpert (1992) answered Kac's question ("Can one hear
-- the shape of a drum?", 1966) with two different drums of the same
-- spectrum. Each is seven copies of one triangle, unfolded across its
-- edges by two different rules (Buser, Conway, Doyle and Semmler, "Some
-- planar isospectral domains", 1994; the rules below are the pair's
-- permutations as Giraud and Thas give them, a(1) = (23)(56),
-- a(2) = (12)(67), a(3) = (25)(47) for the first drum, and their action on
-- the lines of the Fano plane for the second). With a half-square for the
-- triangle, legs along the axes, unfolded across a leg (rules 1, 2) or the
-- hypotenuse (rule 3), they are the classic pair of eight-sided polygons
-- below, in units of a leg.
--
-- On the square lattice the unfoldings are reflections across lines of the
-- lattice (axis-aligned or diagonal, through nodes), which carry the
-- five-point Laplacian into itself: the transplantation proof goes through
-- node by node, and the two lattice drums are isospectral too, to rounding.
-- With legs of 3 lattice steps each drum has 19 nodes inside, and fits in
-- 8 x 8 keys: drum 1 on the grid's left half, drum 2 on its right half.

local Eig = include("lib/eigen")

local Kac = {}

Kac.LEG = 3
Kac.POLY = {
  { { 0, 0 }, { 1, 0 }, { 0, 1 }, { -1, 1 }, { -1, 2 }, { -2, 2 }, { -2, 1 }, { 0, -1 } },
  { { 0, 0 }, { 1, 0 }, { 0, 1 }, { -1, 1 }, { -1, -1 }, { -2, -1 }, { -1, -2 }, { 0, -1 } },
}
-- lattice offsets putting each drum's inside on keys 1..8 x 1..8 of its
-- half: column = x + OX, row = OY - y (row 1 at the top)
Kac.OX = { 6, 14 }
Kac.OY = { 6, 3 }

local function on_segment(px, py, ax, ay, bx, by)
  local cr = (bx - ax) * (py - ay) - (by - ay) * (px - ax)
  if cr ~= 0 then return false end
  return px >= math.min(ax, bx) and px <= math.max(ax, bx) and py >= math.min(ay, by) and py <= math.max(ay, by)
end

-- 1 inside, 0 on the boundary, -1 outside
local function where(poly, px, py)
  local inside = false
  local m = #poly
  for i = 1, m do
    local a, b = poly[i], poly[i % m + 1]
    if on_segment(px, py, a[1], a[2], b[1], b[2]) then return 0 end
    if (a[2] > py) ~= (b[2] > py) then
      local xc = a[1] + (py - a[2]) * (b[1] - a[1]) / (b[2] - a[2])
      if px < xc then inside = not inside end
    end
  end
  return inside and 1 or -1
end
Kac.where = where

-- One drum on the lattice: its polygon scaled, its nodes (x, y and key),
-- the operator, and its modes.
function Kac.build(d, want)
  local P = {}
  local x0, x1, y0, y1 = 1e9, -1e9, 1e9, -1e9
  for i, v in ipairs(Kac.POLY[d]) do
    P[i] = { v[1] * Kac.LEG, v[2] * Kac.LEG }
    x0, x1 = math.min(x0, P[i][1]), math.max(x1, P[i][1])
    y0, y1 = math.min(y0, P[i][2]), math.max(y1, P[i][2])
  end
  local D = { poly = P, x0 = x0, x1 = x1, y0 = y0, y1 = y1, nodes = {}, at = {}, key = {}, where = where }
  for y = y1, y0, -1 do
    for x = x0, x1 do
      if where(P, x, y) == 1 then
        local k = #D.nodes + 1
        local gx, gy = x + Kac.OX[d], Kac.OY[d] - y
        D.nodes[k] = { x = x, y = y, gx = gx, gy = gy }
        D.at[x .. "," .. y] = k
        D.key[gx .. "," .. gy] = k
      end
    end
  end
  local n = #D.nodes
  local A = {}
  for a = 1, n do
    local r = {}
    for b = 1, n do r[b] = 0 end
    r[a] = 4
    local p = D.nodes[a]
    for _, dd in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      local b = D.at[(p.x + dd[1]) .. "," .. (p.y + dd[2])]
      if b then r[b] = -1 end
    end
    A[a] = r
  end
  local lam, vec = Eig.lowest(A, n, math.min(n, want or n))
  for _, v in ipairs(vec) do
    local s = 0
    for a = 1, n do s = s + v[a] end
    if s < 0 then for a = 1, n do v[a] = -v[a] end end
  end
  D.n, D.lam, D.vec = n, lam, vec
  -- the lattice segments to draw: unit steps between points of the closed
  -- polygon, at least one end inside (boundary points are 0)
  D.segs = {}
  for y = y0, y1 do
    for x = x0, x1 do
      for _, dd in ipairs({ { 1, 0 }, { 0, 1 } }) do
        local bx, by = x + dd[1], y + dd[2]
        local ka, kb = D.at[x .. "," .. y], D.at[bx .. "," .. by]
        if (ka or kb) and where(P, x, y) >= 0 and where(P, bx, by) >= 0 then
          D.segs[#D.segs + 1] = { x, y, ka or 0, bx, by, kb or 0 }
        end
      end
    end
  end
  return D
end

-- The largest relative difference between the two spectra.
function Kac.compare(A, B)
  local m = math.min(#A.lam, #B.lam)
  local worst = 0
  for k = 1, m do
    worst = math.max(worst, math.abs(A.lam[k] - B.lam[k]) / math.abs(A.lam[k]))
  end
  if #A.lam ~= #B.lam then worst = math.huge end
  return worst
end

return Kac
