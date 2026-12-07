-- membrane: the skin, a 16 x 8 lattice
--
-- One node per grid key. The skin's motion obeys the wave equation, and on
-- the lattice the Laplacian is the five-point one: at a node, four times
-- its displacement less its four neighbours'. A neighbour that is frame
-- (fixed, Dirichlet) counts as zero, which is the same as leaving that node
-- out of the problem; the operator is the matrix of the remaining (skin)
-- nodes, symmetric, and its eigenpairs are the skin's modes: lambda_k and
-- the shape phi_k. A mode rings at f_k = F sqrt(lambda_k), F set by the
-- tension.
--
-- Past the lattice's edges a topology decides who the neighbour is:
--   drum              the rim is fixed all round
--   torus             x wraps, y wraps
--   mobius band       x wraps with y flipped; top and bottom are fixed
--   klein bottle      x wraps with y flipped; y wraps plainly
--   projective plane  both wrap, each with a flip
-- A closed surface (no fixed edge, no frame) can move as a whole at no cost:
-- a zero mode, which is skipped.
--
-- Only the bottom of the spectrum is the drum's: high up, a lattice of
-- springs disperses (lambda saturates at 8 where a membrane's grows without
-- end), so its top modes are an artefact of the discretisation. The sound
-- uses the lowest 40, the picture the lowest 16.

local Eig = include("lib/eigen")

local Skin = {}

Skin.W, Skin.H = 16, 8
Skin.N = Skin.W * Skin.H
Skin.TOPOS = { "drum", "torus", "mobius band", "klein bottle", "projective plane" }
-- per topology, how the x edges (left/right) and the y edges (top/bottom)
-- are identified: false fixed, "plain", "flip"
Skin.RULES = {
  { x = false, y = false },
  { x = "plain", y = "plain" },
  { x = "flip", y = false },
  { x = "flip", y = "plain" },
  { x = "flip", y = "flip" },
}

function Skin.index(x, y) return (y - 1) * Skin.W + x end

-- The node one step (dx, dy) from (x, y) on topology t, or nil past a fixed
-- edge.
function Skin.neighbour(t, x, y, dx, dy)
  local W, H = Skin.W, Skin.H
  local r = Skin.RULES[t]
  local nx, ny = x + dx, y + dy
  if nx < 1 or nx > W then
    if not r.x then return nil end
    nx = (nx < 1) and W or 1
    if r.x == "flip" then ny = H + 1 - ny end
  end
  if ny < 1 or ny > H then
    if not r.y then return nil end
    ny = (ny < 1) and H or 1
    if r.y == "flip" then nx = W + 1 - nx end
  end
  return nx, ny
end

local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

-- The operator on the skin nodes. mask[i] true = frame. Returns the node
-- list (row -> lattice index), the row of each lattice index (nil = frame),
-- and the dense matrix.
function Skin.operator(t, mask)
  local rows, row = {}, {}
  for i = 1, Skin.N do
    if not mask[i] then
      rows[#rows + 1] = i
      row[i] = #rows
    end
  end
  local n = #rows
  local A = {}
  for a = 1, n do
    local r = {}
    for b = 1, n do r[b] = 0 end
    A[a] = r
  end
  for a = 1, n do
    local i = rows[a]
    local x, y = (i - 1) % Skin.W + 1, (i - 1) // Skin.W + 1
    A[a][a] = 4
    for _, d in ipairs(DIRS) do
      local nx, ny = Skin.neighbour(t, x, y, d[1], d[2])
      if nx then
        local b = row[Skin.index(nx, ny)]
        if b then A[a][b] = A[a][b] - 1 end
      end
    end
  end
  return rows, row, A
end

-- The skin's modes: { n, rows, row, lam = {}, vec = {} } with the zero mode
-- of a closed surface left out. vec[k][a] is mode k at skin row a, with
-- unit norm; its sign is chosen so that it leans up on the whole.
function Skin.modes(t, mask, want, pause)
  local rows, row, A = Skin.operator(t, mask)
  local n = #rows
  local lam, vec = Eig.lowest(A, n, math.min(n, want + 1), pause)
  local M = { n = n, rows = rows, row = row, lam = {}, vec = {} }
  for j = 1, #lam do
    if lam[j] > 1e-8 and #M.lam < want then
      local v = vec[j]
      local s = 0
      for a = 1, n do s = s + v[a] * (1 + 0.01 * a) end
      if s < 0 then for a = 1, n do v[a] = -v[a] end end
      M.lam[#M.lam + 1] = lam[j]
      M.vec[#M.vec + 1] = v
    end
  end
  return M
end

-- The analytic spectra the tests check the solver against.
function Skin.analytic(t)
  local W, H = Skin.W, Skin.H
  local s2 = function(x) local s = math.sin(x) return 4 * s * s end
  local out = {}
  if t == 1 then
    for m = 1, W do for n = 1, H do
      out[#out + 1] = s2(math.pi * m / (2 * (W + 1))) + s2(math.pi * n / (2 * (H + 1)))
    end end
  elseif t == 2 then
    for m = 0, W - 1 do for n = 0, H - 1 do
      out[#out + 1] = s2(math.pi * m / W) + s2(math.pi * n / H)
    end end
  elseif t == 3 then
    -- across: sin(pi n y / 9), even under the flip for n odd (x periodic),
    -- odd for n even (x antiperiodic)
    for n = 1, H do for m = 0, W - 1 do
      local ly = s2(math.pi * n / (2 * (H + 1)))
      local lx = (n % 2 == 1) and s2(math.pi * m / W) or s2(math.pi * (2 * m + 1) / (2 * W))
      out[#out + 1] = lx + ly
    end end
  elseif t == 4 then
    -- y periodic: cos (even under the flip, n = 0..3), sin (odd, n = 1..4)
    for n = 0, H // 2 - 1 do for m = 0, W - 1 do out[#out + 1] = s2(math.pi * n / H) + s2(math.pi * m / W) end end
    for n = 1, H // 2 do for m = 0, W - 1 do out[#out + 1] = s2(math.pi * n / H) + s2(math.pi * (2 * m + 1) / (2 * W)) end end
  else
    return nil
  end
  table.sort(out)
  return out
end

return Skin
