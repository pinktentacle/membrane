-- membrane: the lowest modes of a symmetric matrix
--
-- The skin's operator is a symmetric matrix of up to 128 rows. Its modes
-- are found the way luthier finds a bar's: the matrix is reduced to
-- tridiagonal form by Householder reflections (tred2), then the
-- tridiagonal's eigenvalues by the implicit QL method (after tred2 and tql2
-- of EISPACK, by way of JAMA; our own Lua, copied from luthier's beam.lua).
-- Two changes for speed, since only the lowest few dozen modes are wanted:
--
--   * the matrix is held transposed, so the inner loops run along rows;
--   * QL finds the eigenvalues only (tql1, O(n^2)); the eigenvectors of the
--     wanted few come from inverse iteration on the tridiagonal (a solve
--     with partial pivoting, as LAPACK's dgttrf/dgtts2, Gram-Schmidt within
--     a cluster of equal or nearly equal eigenvalues), and are carried back
--     through the Householder transformation. Where tql2 rotated every
--     vector at every step (~3 n^3), this costs ~want * n^2.
--
-- pause(), if given, is called between rows of the reduction, so that a
-- solve run in a clock can let the rest of the script breathe.

local Eig = {}

local sqrt, abs, max = math.sqrt, math.abs, math.max

local function hypot(a, b)
  a, b = abs(a), abs(b)
  if a > b then local r = b / a return a * sqrt(1 + r * r) end
  if b > 0 then local r = a / b return b * sqrt(1 + r * r) end
  return 0
end

-- Householder reduction of the symmetric C (n x n, rows; overwritten) to
-- tridiagonal form. On return C[j] holds column j of the orthogonal Q with
-- Q' A Q = T, d the diagonal of T, e its subdiagonal (e[i] joins i-1 and i,
-- e[1] = 0).
local function tred2(C, d, e, n, pause)
  for j = 1, n do d[j] = C[j][n] end
  for i = n, 2, -1 do
    if pause then pause() end
    local scale, h = 0, 0
    for k = 1, i - 1 do scale = scale + abs(d[k]) end
    local Ci = C[i]
    if scale == 0 then
      e[i] = d[i - 1]
      for j = 1, i - 1 do
        local Cj = C[j]
        d[j] = Cj[i - 1]
        Cj[i] = 0
        Ci[j] = 0
      end
    else
      for k = 1, i - 1 do
        local dk = d[k] / scale
        d[k] = dk
        h = h + dk * dk
      end
      local f = d[i - 1]
      local g = sqrt(h)
      if f > 0 then g = -g end
      e[i] = scale * g
      h = h - f * g
      d[i - 1] = f - g
      for j = 1, i - 1 do e[j] = 0 end
      for j = 1, i - 1 do
        local Cj = C[j]
        f = d[j]
        Ci[j] = f
        g = e[j] + Cj[j] * f
        for k = j + 1, i - 1 do
          local c = Cj[k]
          g = g + c * d[k]
          e[k] = e[k] + c * f
        end
        e[j] = g
      end
      f = 0
      for j = 1, i - 1 do
        e[j] = e[j] / h
        f = f + e[j] * d[j]
      end
      local hh = f / (h + h)
      for j = 1, i - 1 do e[j] = e[j] - hh * d[j] end
      for j = 1, i - 1 do
        local Cj = C[j]
        f = d[j]
        g = e[j]
        for k = j, i - 1 do Cj[k] = Cj[k] - (f * e[k] + g * d[k]) end
        d[j] = Cj[i - 1]
        Cj[i] = 0
      end
    end
    d[i] = h
  end
  -- accumulate the transformations
  for i = 1, n - 1 do
    if pause and i % 8 == 0 then pause() end
    local Ci, Ci1 = C[i], C[i + 1]
    Ci[n] = Ci[i]
    Ci[i] = 1
    local h = d[i + 1]
    if h ~= 0 then
      for k = 1, i do d[k] = Ci1[k] / h end
      for j = 1, i do
        local Cj = C[j]
        local g = 0
        for k = 1, i do g = g + Ci1[k] * Cj[k] end
        for k = 1, i do Cj[k] = Cj[k] - g * d[k] end
      end
    end
    for k = 1, i do Ci1[k] = 0 end
  end
  for j = 1, n do
    local Cj = C[j]
    d[j] = Cj[n]
    Cj[n] = 0
  end
  C[n][n] = 1
  e[1] = 0
end

-- The implicit QL method on the tridiagonal (d, e as tred2 leaves them):
-- the eigenvalues, ascending, into d. e is destroyed.
local function tql1(d, e, n)
  for i = 2, n do e[i - 1] = e[i] end
  e[n] = 0
  local f, tst1 = 0, 0
  local eps = 2 ^ -52
  for l = 1, n do
    tst1 = max(tst1, abs(d[l]) + abs(e[l]))
    local m = l
    while m < n do
      if abs(e[m]) <= eps * tst1 then break end
      m = m + 1
    end
    if m > l then
      local iter = 0
      repeat
        iter = iter + 1
        local g = d[l]
        local p = (d[l + 1] - g) / (2 * e[l])
        local r = hypot(p, 1)
        if p < 0 then r = -r end
        d[l] = e[l] / (p + r)
        d[l + 1] = e[l] * (p + r)
        local dl1 = d[l + 1]
        local h = g - d[l]
        for i = l + 2, n do d[i] = d[i] - h end
        f = f + h
        p = d[m]
        local c, c2, c3 = 1, 1, 1
        local el1 = e[l + 1]
        local s, s2 = 0, 0
        for i = m - 1, l, -1 do
          c3 = c2
          c2 = c
          s2 = s
          g = c * e[i]
          h = c * p
          r = hypot(p, e[i])
          e[i + 1] = s * r
          s = e[i] / r
          c = p / r
          p = c * d[i] - s * g
          d[i + 1] = h + s * (c * g + s * d[i])
        end
        p = -s * s2 * c3 * el1 * e[l] / dl1
        e[l] = s * p
        d[l] = c * p
      until abs(e[l]) <= eps * tst1 or iter > 60
    end
    d[l] = d[l] + f
    e[l] = 0
  end
  local s = {}
  for i = 1, n do s[i] = d[i] end
  table.sort(s)
  for i = 1, n do d[i] = s[i] end
end

-- Inverse iteration on the tridiagonal (a diagonal, b[i] joining i-1 and
-- i): the eigenvectors for lam[1..want] (ascending), unit length.
local function tinvit(a, b, n, lam, want)
  local norm = 0
  for i = 1, n do
    norm = max(norm, abs(a[i]) + abs(b[i] or 0) + abs(b[i + 1] or 0))
  end
  if norm == 0 then norm = 1 end
  local eps3 = norm * 2 ^ -50
  local ctol = norm * 1e-4
  local D, DL, DU, DU2, piv = {}, {}, {}, {}, {}
  local ys = {}
  local cstart = 1
  for j = 1, want do
    local mu = lam[j]
    if j > 1 and mu - lam[j - 1] > ctol then cstart = j end
    -- factor T - mu I = P L U
    for i = 1, n do D[i] = a[i] - mu end
    for i = 1, n - 1 do
      DL[i] = b[i + 1]
      DU[i] = b[i + 1]
      DU2[i] = 0
      piv[i] = false
    end
    for i = 1, n - 1 do
      if abs(D[i]) >= abs(DL[i]) then
        if D[i] ~= 0 then
          local fact = DL[i] / D[i]
          DL[i] = fact
          D[i + 1] = D[i + 1] - fact * DU[i]
        end
      else
        local fact = D[i] / DL[i]
        D[i] = DL[i]
        DL[i] = fact
        local temp = DU[i]
        DU[i] = D[i + 1]
        D[i + 1] = temp - fact * D[i + 1]
        if i < n - 1 then
          DU2[i] = DU[i + 1]
          DU[i + 1] = -fact * DU[i + 1]
        end
        piv[i] = true
      end
    end
    for i = 1, n do
      if abs(D[i]) < eps3 then D[i] = (D[i] < 0) and -eps3 or eps3 end
    end
    local y = {}
    for i = 1, n do y[i] = 1 + 0.5 * math.sin(i * 1.618 + j * 2.399) end
    for it = 1, 4 do
      for i = 1, n - 1 do
        if piv[i] then
          local t = y[i] - DL[i] * y[i + 1]
          y[i] = y[i + 1]
          y[i + 1] = t
        else
          y[i + 1] = y[i + 1] - DL[i] * y[i]
        end
      end
      y[n] = y[n] / D[n]
      if n > 1 then y[n - 1] = (y[n - 1] - DU[n - 1] * y[n]) / D[n - 1] end
      for i = n - 2, 1, -1 do
        y[i] = (y[i] - DU[i] * y[i + 1] - DU2[i] * y[i + 2]) / D[i]
      end
      -- scale first: the solve may have grown it a great deal
      local big = 0
      for i = 1, n do big = max(big, abs(y[i])) end
      if big > 0 then for i = 1, n do y[i] = y[i] / big end end
      for k = cstart, j - 1 do
        local yk = ys[k]
        local dot = 0
        for i = 1, n do dot = dot + y[i] * yk[i] end
        for i = 1, n do y[i] = y[i] - dot * yk[i] end
      end
      local s = 0
      for i = 1, n do s = s + y[i] * y[i] end
      s = sqrt(s)
      if s < 1e-12 then
        -- the start fell into the cluster's span: start again elsewhere
        for i = 1, n do y[i] = math.sin(i * (3.1 + it) + j * 0.7) end
      else
        for i = 1, n do y[i] = y[i] / s end
      end
    end
    ys[j] = y
  end
  return ys
end

-- The lowest `want` eigenpairs of the symmetric A (n x n rows; A is used
-- as working storage and destroyed). Returns lam (ascending) and vec, vec[j]
-- the unit eigenvector of lam[j] as an array of n.
function Eig.lowest(A, n, want, pause)
  want = math.min(want, n)
  if n == 0 or want <= 0 then return {}, {} end
  local d, e = {}, {}
  tred2(A, d, e, n, pause)
  local a, b = {}, {}
  for i = 1, n do
    a[i] = d[i]
    b[i] = e[i]
  end
  tql1(d, e, n)
  if pause then pause() end
  local ys = tinvit(a, b, n, d, want)
  if pause then pause() end
  local lam, vec = {}, {}
  for j = 1, want do
    lam[j] = d[j]
    local y = ys[j]
    local x = {}
    for k = 1, n do x[k] = 0 end
    for i = 1, n do
      local yi = y[i]
      if yi ~= 0 then
        local Ci = A[i]
        for k = 1, n do x[k] = x[k] + yi * Ci[k] end
      end
    end
    vec[j] = x
    if pause and j % 8 == 0 then pause() end
  end
  return lam, vec
end

return Eig
