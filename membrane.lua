-- membrane
-- a drum skin on the grid:
-- its sound and its picture
-- are its modes
--
-- grid: strike the skin
--   hold a key: a light
--   finger (harmonics)
-- K1 + grid: draw the frame
-- K2 the topology
-- K3 strike again, hold: roll
-- K1 + K2 the whole skin back
-- E1 page: skin, kac
-- E2 tension
-- E3 material
--
-- kac: two drums of another
--   shape, the same spectrum
--   K2 strikes the left one,
--   K3 the right one
--
-- midi: notes strike nodes

engine.name = "Membrane"

local Skin = include("lib/skin")
local Kac = include("lib/kac")
local Tone = include("lib/tone")
local View = include("lib/view")
local Splash = include("lib/splash")
local splash_t0 = nil      -- the opening plays until splash_t0 + Splash.DUR, or a key

local function splashing()
  return splash_t0 ~= nil and util.time() < splash_t0 + Splash.DUR
end
local function skip_splash()
  if splashing() then splash_t0 = nil; return true end
  return false
end

local g = grid.connect()
-- the grid's keys across and down: 8 x 8, 16 x 8 or 16 x 16
local function grid_size()
  local c, r = g.cols or 0, g.rows or 0
  return c > 0 and math.min(c, 16) or 16, r > 0 and math.min(r, 16) or 8
end
local m_in

local NSOUND = 40     -- modes heard: the engine's bank
local NSEE = 16       -- modes seen
local VIS_F1 = 1.25   -- the picture's fundamental (Hz): slow enough to follow
local VIS_SLOW = 8    -- and its decays, this many times longer than heard
local DISP = 1.5      -- picture height per unit of strike
local ZMAX = 4        -- heights are squeezed softly under this (node steps)
local HOLD = 0.15     -- a key held longer is a finger

local DATA = _path.data .. "membrane/"
local PAGES = { "skin", "kac" }
local page = 1
local ready = false
local k1 = false

local topo = 1
local mask = {}         -- [lattice index] true: frame
local M = nil           -- the skin's modes
local solving = false
local gen = 0
local solve_t0 = 0
local solve_ms = nil
local dirty_at = nil    -- a re-solve is due then
local shape_dirty = false

local fingers = {}      -- [lattice index] true
local held = {}         -- [key] = { t, i }
local last = { i = Skin.index(6, 3), v = 0.6 }
local roll_id = nil
local k3_down = false

local KD = nil          -- the kac pair
local kac_diff = 0

-- per mode of the bank: frequency, ring (s), fingers' damping (1/s)
local freq, ring, dampk = {}, {}, {}
-- the picture: one complex amplitude per mode seen
local zr, zi = {}, {}
local kz = { { zr = {}, zi = {} }, { zr = {}, zi = {} } }
local u = {}            -- displacement at each lattice node
local ku = { {}, {} }   -- displacement at each kac node
local flashes = {}
local kflash = { {}, {} }

local msg, msg_until = nil, 0
local gauge, gauge_until = nil, 0
local frame = 0
local last_t = 0

local function say(s, dur)
  msg = s
  msg_until = util.time() + (dur or 1.6)
end

local function show_gauge(left, right, v, label)
  gauge = { left, right, util.clamp(v, 0, 1), label }
  gauge_until = util.time() + 1.4
end

-- ------------------------------------------------------------------------
-- the bank

local function zeros(n)
  local t = {}
  for k = 1, n do t[k] = 0 end
  return t
end

-- the modes the bank plays now: the skin's, or the kac pair's
local function current_lam()
  if page == 2 then return KD and KD[1].lam or {} end
  return M and M.lam or {}
end

local function send_tune()
  local lam = current_lam()
  local F = Tone.F(params:get("tension"))
  local mat = params:get("material")
  local args = {}
  for k = 1, NSOUND do
    local l = lam[k]
    if l then
      freq[k] = F * math.sqrt(l)
      ring[k] = Tone.T60(freq[k], mat)
    else
      freq[k] = 1000
      ring[k] = 0.05
    end
    args[k] = freq[k]
    args[NSOUND + k] = ring[k]
  end
  engine.tune(table.unpack(args))
end

local function send_damp()
  for k = 1, NSOUND do dampk[k] = 0 end
  if page == 1 and M then
    for i in pairs(fingers) do
      local a = M.row[i]
      if a then
        for k = 1, #M.lam do
          local p = M.vec[k][a]
          dampk[k] = dampk[k] + Tone.FINGER * M.n * p * p
        end
      end
    end
  end
  engine.damp(table.unpack(dampk))
end

-- everything stops at once (before a retune)
local function choke()
  local t = {}
  for k = 1, NSOUND do t[k] = 400 end
  engine.damp(table.unpack(t))
  for k = 1, NSEE do zr[k], zi[k] = 0, 0 end
  for d = 1, 2 do
    for k in pairs(kz[d].zr) do kz[d].zr[k], kz[d].zi[k] = 0, 0 end
  end
end

-- ------------------------------------------------------------------------
-- strikes

local function flash(list, k)
  list[#list + 1] = { k = k, age = 0 }
end

-- the frame itself: a knock on the rim, no mode
local function knock(v)
  local a = zeros(NSOUND)
  a[#a + 1] = v * 0.12
  a[#a + 1] = 0.0004
  engine.strike(table.unpack(a))
end

local function strike_skin(i, v, again)
  if not again then last.i, last.v = i, v end
  local x, y = (i - 1) % 16 + 1, (i - 1) // 16 + 1
  flash(flashes, y * 18 + x + 1)
  if solving or not M then
    say("tuning...")
    return
  end
  local a = M.row[i]
  if not a then
    knock(v)
    return
  end
  local h = params:get("hardness")
  local tau = Tone.contact(h)
  local rn = math.sqrt(M.n)
  local amps = zeros(NSOUND)
  for k = 1, #M.lam do
    amps[k] = v * Tone.GAIN * rn * M.vec[k][a] * Tone.mallet(freq[k], tau)
    if k <= NSEE then zi[k] = zi[k] - amps[k] end
  end
  amps[NSOUND + 1] = Tone.click(v, h)
  amps[NSOUND + 2] = tau
  engine.strike(table.unpack(amps))
end

-- a node of a kac drum; k nil: every mode alike
local function strike_kac(d, k, v)
  if not KD then return end
  local D = KD[d]
  local amps = zeros(NSOUND)
  local h = params:get("hardness")
  local tau = Tone.contact(h)
  local Z = kz[d]
  if k then
    flash(kflash[d], k)
    local rn = math.sqrt(D.n)
    for m = 1, D.n do
      amps[m] = v * Tone.GAIN * rn * D.vec[m][k] * Tone.mallet(freq[m], tau)
    end
  else
    -- the same push to every mode: the two drums sound the same
    for m = 1, D.n do amps[m] = v * 0.045 end
  end
  for m = 1, D.n do Z.zi[m] = (Z.zi[m] or 0) - amps[m] end
  amps[NSOUND + 1] = Tone.click(v, h)
  amps[NSOUND + 2] = tau
  engine.strike(table.unpack(amps))
end

-- ------------------------------------------------------------------------
-- solving: in a clock, a breath now and then; a newer request wins

local function save_shape()
  util.make_dir(DATA)
  local f = io.open(DATA .. "shape.txt", "w")
  if not f then return end
  local s = {}
  for i = 1, Skin.N do s[i] = mask[i] and "1" or "0" end
  f:write(table.concat(s), "\n")
  f:close()
end

local function load_shape()
  local f = io.open(DATA .. "shape.txt", "r")
  if not f then return end
  local s = f:read("*l") or ""
  f:close()
  if #s >= Skin.N then
    for i = 1, Skin.N do mask[i] = s:sub(i, i) == "1" end
  end
end

local function start_solve()
  gen = gen + 1
  local my = gen
  solving = true
  dirty_at = nil
  solve_t0 = util.time()
  if page == 1 then choke() end
  clock.run(function()
    local slice = util.time()
    local function pause()
      if gen ~= my then error("superseded", 0) end
      if util.time() - slice > 0.012 then
        clock.sleep(0.004)
        slice = util.time()
        if gen ~= my then error("superseded", 0) end
      end
    end
    local ok, res = pcall(Skin.modes, topo, mask, NSOUND, pause)
    if gen ~= my then return end
    solving = false
    if not ok then
      print("membrane: solve: " .. tostring(res))
      return
    end
    M = res
    solve_ms = (util.time() - solve_t0) * 1000
    for k = 1, NSEE do zr[k], zi[k] = 0, 0 end
    if page == 1 then
      send_tune()
      send_damp()
    end
    if shape_dirty then
      save_shape()
      shape_dirty = false
    end
  end)
end

local function toggle_frame(i)
  mask[i] = not mask[i]
  fingers[i] = nil
  shape_dirty = true
  dirty_at = util.time() + 0.25
end

local function clear_frame()
  local any = false
  for i = 1, Skin.N do
    if mask[i] then any = true end
    mask[i] = false
  end
  if any then
    shape_dirty = true
    start_solve()
  end
  say("the whole skin")
end

-- ------------------------------------------------------------------------
-- pages

local function set_page(p)
  if p == page then return end
  page = p
  fingers = {}
  held = {}
  choke()
  clock.run(function()
    clock.sleep(0.06)
    send_tune()
    send_damp()
  end)
  if page == 2 then say("two drums, one spectrum", 2) else say(Skin.TOPOS[topo]) end
end

-- ------------------------------------------------------------------------
-- the picture's motion

local function advance(lam, n, Zr, Zi, damp, dt)
  if #lam == 0 then return end
  local l1 = lam[1]
  for k = 1, n do
    local re, im = Zr[k] or 0, Zi[k] or 0
    if re ~= 0 or im ~= 0 then
      -- slowed, but not so much that a gong would hang there for minutes
      local alpha = math.max(6.9078 / 25, (6.9078 / (ring[k] or 1) + (damp and damp[k] or 0)) / VIS_SLOW)
      local w = 2 * math.pi * VIS_F1 * math.sqrt(lam[k] / l1)
      local gk = math.exp(-alpha * dt)
      local c, s = math.cos(w * dt) * gk, math.sin(w * dt) * gk
      re, im = re * c - im * s, re * s + im * c
      if re * re + im * im < 1e-14 then re, im = 0, 0 end
      Zr[k], Zi[k] = re, im
    end
  end
end

local function soft(x)
  return x / (1 + math.abs(x) / ZMAX)
end

-- the skin's displacement, nodes and the display ring around them
local S = { z = {}, kind = {}, fingers = {}, flashes = flashes, rule = Skin.RULES[1], drawing = false }

local function shape_picture()
  local W = 16
  local n = M and M.n or 0
  local rn = math.sqrt(math.max(n, 1)) * DISP / Tone.GAIN
  for i = 1, Skin.N do u[i] = 0 end
  if M and not solving then
    for a = 1, n do
      local s = 0
      for k = 1, math.min(NSEE, #M.lam) do
        local re = zr[k]
        if re ~= 0 then s = s + re * M.vec[k][a] end
      end
      u[M.rows[a]] = s * rn
    end
  end
  local z, kind = S.z, S.kind
  local rule = Skin.RULES[topo]
  S.rule = rule
  S.drawing = k1
  for iy = 1, 8 do
    for ix = 1, 16 do
      local i = (iy - 1) * W + ix
      local k = iy * 18 + ix + 1
      z[k] = soft(u[i])
      kind[k] = mask[i] and 1 or 0
    end
  end
  -- the ring of edge points: 0 on a fixed edge, else halfway to the node
  -- the edge is glued to
  local function side(k, x, y, dx, dy, wraps)
    if not wraps then
      z[k], kind[k] = 0, 2
      return
    end
    local nx, ny = Skin.neighbour(topo, x, y, dx, dy)
    local i1, i2 = Skin.index(x, y), Skin.index(nx, ny)
    z[k] = soft(0.5 * (u[i1] + u[i2]))
    kind[k] = (mask[i1] and mask[i2]) and 1 or 0
  end
  for iy = 1, 8 do
    side(iy * 18 + 1, 1, iy, -1, 0, rule.x)
    side(iy * 18 + 18, 16, iy, 1, 0, rule.x)
  end
  for ix = 1, 16 do
    side(ix + 1, ix, 1, 0, -1, rule.y)
    side(9 * 18 + ix + 1, ix, 8, 0, 1, rule.y)
  end
  for _, c in ipairs({ { 1, 2, 19 }, { 18, 17, 36 }, { 163, 145, 164 }, { 180, 162, 179 } }) do
    if rule.x and rule.y then
      z[c[1]] = 0.5 * (z[c[2]] + z[c[3]])
      kind[c[1]] = (kind[c[2]] == 1 and kind[c[3]] == 1) and 1 or 0
    else
      z[c[1]], kind[c[1]] = 0, 2
    end
  end
  local fl = S.fingers
  for j = #fl, 1, -1 do fl[j] = nil end
  for i in pairs(fingers) do
    local x, y = (i - 1) % 16 + 1, (i - 1) // 16 + 1
    fl[#fl + 1] = y * 18 + x + 1
  end
end

local function kac_picture()
  for d = 1, 2 do
    local D = KD[d]
    local rn = math.sqrt(D.n) * DISP / Tone.GAIN
    local Z = kz[d]
    for a = 1, D.n do
      local s = 0
      for k = 1, D.n do
        local re = Z.zr[k]
        if re and re ~= 0 then s = s + re * D.vec[k][a] end
      end
      ku[d][a] = soft(s * rn)
    end
  end
end

local function age(list, dt)
  for j = #list, 1, -1 do
    list[j].age = list[j].age + dt
    if list[j].age > 0.35 then table.remove(list, j) end
  end
end

-- ------------------------------------------------------------------------
-- the screen

local function draw_msg(now)
  if gauge and now < gauge_until then
    local left, right, v, label = gauge[1], gauge[2], gauge[3], gauge[4]
    screen.level(0)
    screen.rect(10, 50, 108, 11)
    screen.fill()
    screen.level(5)
    screen.move(12, 58)
    screen.text(left)
    screen.move(116, 58)
    screen.text_right(right)
    local x0, x1 = 12 + screen.text_extents(left) + 4, 116 - screen.text_extents(right) - 4
    screen.level(3)
    screen.move(x0, 55.5)
    screen.line(x1, 55.5)
    screen.stroke()
    screen.level(15)
    screen.rect(math.floor(x0 + (x1 - x0) * v) - 1, 53, 3, 5)
    screen.fill()
    if label then
      screen.level(0)
      screen.rect(36, 41, 56, 9)
      screen.fill()
      screen.level(12)
      screen.move(64, 48)
      screen.text_center(label)
    end
  elseif (msg and now < msg_until) or (solving and page == 1) then
    local s = (solving and page == 1) and "tuning..." or msg
    local w = screen.text_extents(s) + 6
    -- on the kac page, at the top: the spectra are at the bottom
    local y = (page == 2) and 0 or 51
    screen.level(0)
    screen.rect(64 - w / 2, y, w, 9)
    screen.fill()
    screen.level((solving and page == 1) and (frame % 6 < 3 and 15 or 8) or 12)
    screen.move(64, y + 7)
    screen.text_center(s)
  end
end

local function draw_skin(now)
  View.skin(S)
  View.square(Skin.RULES[topo])
  screen.level(15)
  screen.move(5, 10)
  screen.text(Skin.TOPOS[topo])
  if M and M.lam[1] then
    local f1 = Tone.F(params:get("tension")) * math.sqrt(M.lam[1])
    screen.level(8)
    screen.move(123, 10)
    screen.text_right(math.floor(f1 + 0.5) .. " Hz " .. Tone.note(f1))
  elseif M then
    screen.level(4)
    screen.move(123, 10)
    screen.text_right("no skin")
  end
  if k1 then
    screen.level(0)
    screen.rect(30, 51, 68, 9)
    screen.fill()
    screen.level(12)
    screen.move(64, 58)
    screen.text_center("draw the frame")
  end
end

local function draw_kac(now)
  for d = 1, 2 do View.kac_drum(KD[d], View.kac_cam[d], ku[d], kflash[d]) end
  -- the spectra, each line as loud as its mode now
  local a1, a2 = {}, {}
  for k = 1, KD[1].n do
    local z1 = math.sqrt((kz[1].zr[k] or 0) ^ 2 + (kz[1].zi[k] or 0) ^ 2)
    local z2 = math.sqrt((kz[2].zr[k] or 0) ^ 2 + (kz[2].zi[k] or 0) ^ 2)
    a1[k], a2[k] = z1 / 0.03, z2 / 0.03
  end
  View.spectra(KD[1].lam, a1, a2, 53)
  if not (msg and now < msg_until) then
    screen.level(10)
    screen.move(2, 7)
    screen.text("drum 1")
    screen.move(126, 7)
    screen.text_right("drum 2")
    screen.level(4)
    screen.move(64, 7)
    screen.text_center(string.format("diff %.0e", kac_diff))
  end
end

function redraw()
  if splashing() then
    Splash.draw(util.time() - splash_t0)
    screen.update()
    return
  end
  screen.clear()
  screen.aa(0)
  screen.font_face(1)
  screen.font_size(8)
  local now = util.time()
  if page == 1 then draw_skin(now) elseif KD then draw_kac(now) end
  draw_msg(now)
  screen.update()
end

-- ------------------------------------------------------------------------
-- the grid: |u| at each node, the frame dark, fingers bright. The skin is
-- sixteen nodes by eight on any grid: a key has two of them side by side on
-- 64 keys, a node has two keys on 256. Kac's drums lie side by side; on 256
-- keys one above the other, two keys a node; on 64 the one struck last (K2,
-- K3) is there.
local kac_shown = 1

-- the nodes under a key of the skin: one, or two
local function nodes_at(x, y)
  local cols, rows = grid_size()
  local row = (y - 1) * Skin.H // rows + 1
  if cols < Skin.W then return Skin.index(2 * x - 1, row), Skin.index(2 * x, row) end
  return Skin.index(x, row)
end

-- the drum and the node under a key of Kac's page
local function kac_at(x, y)
  local cols, rows = grid_size()
  local d, gx, gy = (x <= 8) and 1 or 2, x, y
  if cols < Skin.W then
    d = kac_shown
    gx = x + 8 * (d - 1)
  elseif rows > 8 then
    d = (y <= 8) and 1 or 2
    gx, gy = (x - 1) // 2 + 1 + 8 * (d - 1), (y - 1) % 8 + 1
  end
  return d, KD[d].key[gx .. "," .. gy]
end

local function grid_redraw()
  if not g or not g.device then return end
  g:all(0)
  local cols, rows = grid_size()
  if splashing() then
    -- the opening: the same two modes ringing, fading out with it
    local t = util.time() - splash_t0
    local f = util.clamp(Splash.DUR - t, 0, 1)
    for y = 1, rows do
      for x = 1, cols do
        local u = math.abs(Splash.skin((x - 0.5) / cols, (y - 0.5) / rows, t))
        g:led(x, y, math.floor((1 + 6 * u) * f))
      end
    end
  elseif page == 1 then
    local function light(i)
      if fingers[i] then return 15 end
      if mask[i] then return k1 and 4 or 0 end
      return 2 + math.min(13, math.floor(math.abs(u[i]) * 4))
    end
    for y = 1, rows do
      for x = 1, cols do
        local i, j = nodes_at(x, y)
        g:led(x, y, math.max(light(i), j and light(j) or 0))
      end
    end
  elseif KD then
    for y = 1, rows do
      for x = 1, cols do
        local d, k = kac_at(x, y)
        if k then g:led(x, y, 2 + math.min(13, math.floor(math.abs(ku[d][k] or 0) * 4))) end
      end
    end
  end
  g:refresh()
end

local function grid_vel()
  return util.clamp(params:get("grid_vel") * (0.94 + math.random() * 0.12), 0, 1)
end

local function grid_key(x, y, z)
  -- a press that ends the opening does nothing else; its release finds
  -- nothing held
  if z == 1 and skip_splash() then return end
  local key = x .. "," .. y
  if z == 1 then
    if page == 1 then
      local i, j = nodes_at(x, y)
      if k1 then
        -- two nodes under the key: both become the same
        if j and mask[j] == mask[i] then toggle_frame(j) end
        toggle_frame(i)
        return
      end
      -- of two nodes, the one the frame has not taken
      if j and mask[i] and not mask[j] then i = j end
      strike_skin(i, grid_vel())
      held[key] = { t = util.time(), i = i }
    elseif KD then
      local d, k = kac_at(x, y)
      if k then
        strike_kac(d, k, grid_vel())
      else
        knock(grid_vel())
      end
    end
  else
    local h = held[key]
    held[key] = nil
    if h and fingers[h.i] then
      fingers[h.i] = nil
      send_damp()
    end
  end
end

-- a key held past HOLD becomes a finger resting on the skin
local function promote_fingers(now)
  if page ~= 1 or k1 then return end
  local changed = false
  for _, h in pairs(held) do
    if not fingers[h.i] and now - h.t > HOLD and M and M.row[h.i] then
      fingers[h.i] = true
      changed = true
    end
  end
  if changed then send_damp() end
end

-- ------------------------------------------------------------------------
-- MIDI: a note strikes a node (0..127 across the lattice, row by row; on
-- the kac page, below 64 the left drum, from 64 the right), velocity its
-- strength. CC 1 tension, CC 2 material, CC 3 hardness.

local function midi_event(data)
  local m = midi.to_msg(data)
  if params:get("midi_ch") > 1 and m.ch and m.ch ~= params:get("midi_ch") - 1 then return end
  if m.type == "note_on" and m.vel > 0 then
    local v = m.vel / 127
    if page == 1 then
      strike_skin(m.note % Skin.N + 1, v)
    elseif KD then
      local d = (m.note < 64) and 1 or 2
      strike_kac(d, m.note % KD[d].n + 1, v)
    end
  elseif m.type == "cc" then
    if m.cc == 1 then params:set("tension", util.linexp(0, 127, 100, 10000, m.val))
    elseif m.cc == 2 then params:set("material", m.val / 127)
    elseif m.cc == 3 then params:set("hardness", m.val / 127) end
  end
end

-- ------------------------------------------------------------------------
-- controls

local function material_name(v)
  if v < 0.15 then return "calfskin" elseif v < 0.35 then return "mylar"
  elseif v < 0.55 then return "parchment, tight" elseif v < 0.75 then return "brass foil"
  elseif v < 0.9 then return "bronze" end
  return "steel"
end

function enc(n, d)
  if skip_splash() then return end
  if n == 1 then
    set_page(util.clamp(page + (d > 0 and 1 or -1), 1, #PAGES))
  elseif n == 2 then
    params:delta("tension", d)
    local t = params:get("tension")
    show_gauge("slack", "tight", math.log(t / 100) / math.log(100), math.floor(t + 0.5) .. " N/m")
  elseif n == 3 then
    params:delta("material", d)
    local v = params:get("material")
    show_gauge("skin", "metal", v, material_name(v))
  end
end

local function roll()
  local hand = 1
  clock.sleep(0.2)
  while k3_down do
    -- two hands, much softer than the stroke, never quite even: fifteen
    -- strokes a second pile up in the modes (at 0.75 a roll measured a
    -- mean of 0.24 on the meter, a single stroke 0.03-0.05)
    local v = util.clamp(last.v * 0.35 * (hand == 1 and 1 or 0.88) * (0.92 + math.random() * 0.16), 0.03, 1)
    local ok, err = pcall(strike_skin, last.i, v, true)
    if not ok then print("membrane: roll: " .. tostring(err)) end
    hand = -hand
    clock.sleep(1 / 15)
  end
end

function key(n, z)
  if n == 1 then
    k1 = z == 1
    return
  end
  -- a press that ends the opening does nothing else (K3's release then
  -- has no roll to stop)
  if z == 1 and skip_splash() then return end
  if page == 2 then
    if z == 1 then
      kac_shown = n == 2 and 1 or 2
      strike_kac(kac_shown, nil, 0.7)
    end
    return
  end
  if n == 2 then
    if z == 1 then
      if k1 then
        clear_frame()
      else
        params:set("topology", topo % #Skin.TOPOS + 1)
      end
    end
  else
    if z == 1 then
      k3_down = true
      strike_skin(last.i, last.v, true)
      if roll_id then clock.cancel(roll_id) end
      roll_id = clock.run(function()
        local ok, err = pcall(roll)
        if not ok then print("membrane: roll: " .. tostring(err)) end
      end)
    else
      k3_down = false
    end
  end
end

-- ------------------------------------------------------------------------
-- params, the clock, init

local function add_params()
  params:add_separator("membrane_skin", "membrane")
  params:add_control("tension", "tension",
    controlspec.new(100, 10000, "exp", 0, 800, "N/m"))
  params:set_action("tension", function()
    if ready then send_tune() end
  end)
  params:add_control("material", "material",
    controlspec.new(0, 1, "lin", 0.01, 0.2), function(p) return material_name(p:get()) end)
  params:set_action("material", function()
    if ready then send_tune() end
  end)
  params:add_control("hardness", "mallet hardness",
    controlspec.new(0, 1, "lin", 0.01, 0.5), function(p)
      return string.format("%.1f ms", Tone.contact(p:get()) * 1000)
    end)
  params:add_option("topology", "topology", Skin.TOPOS, 1)
  params:set_action("topology", function(v)
    topo = v
    if ready then
      start_solve()
      if page == 1 then say(Skin.TOPOS[v]) end
    end
  end)
  params:add_control("grid_vel", "grid strike", controlspec.new(0.05, 1, "lin", 0.01, 0.6))
  params:add_control("level", "level", controlspec.new(0, 1.5, "lin", 0.01, 1))
  params:set_action("level", function(v) engine.level(v) end)

  params:add_separator("membrane_midi", "midi")
  params:add_number("midi_in", "midi in", 1, 16, 1)
  params:set_action("midi_in", function(v)
    m_in = midi.connect(v)
    m_in.event = midi_event
  end)
  params:add_option("midi_ch", "channel", { "all", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16" }, 1)
end

local function tick()
  local now = util.time()
  local dt = math.min(0.2, now - last_t)
  last_t = now
  frame = frame + 1
  if dirty_at and now >= dirty_at and not k1 then start_solve() end
  if dirty_at and now >= dirty_at + 1.5 then start_solve() end
  promote_fingers(now)
  if page == 1 then
    if M then advance(M.lam, math.min(NSEE, #M.lam), zr, zi, dampk, dt) end
    shape_picture()
  elseif KD then
    for d = 1, 2 do advance(KD[d].lam, KD[d].n, kz[d].zr, kz[d].zi, nil, dt) end
    kac_picture()
  end
  age(flashes, dt)
  age(kflash[1], dt)
  age(kflash[2], dt)
  redraw()
  grid_redraw()
end

-- the clock: the picture and the grid; a mistake is said, not left to stop
-- the skin
local function life()
  while true do
    -- faster while the opening plays, so that it moves smoothly
    clock.sleep(splashing() and 1 / 30 or 1 / 20)
    local ok, err = pcall(tick)
    if not ok then print("membrane: " .. tostring(err)) end
  end
end

function init()
  for i = 1, Skin.N do mask[i] = false end
  add_params()
  util.make_dir(DATA)
  load_shape()
  if util.file_exists(DATA .. "state.pset") then params:read(DATA .. "state.pset") end
  params:bang()
  topo = params:get("topology")
  KD = { Kac.build(1, NSOUND), Kac.build(2, NSOUND) }
  kac_diff = Kac.compare(KD[1], KD[2])
  View.kac_cam = View.kac_cams(KD)
  for d = 1, 2 do
    for k = 1, KD[d].n do kz[d].zr[k], kz[d].zi[k], ku[d][k] = 0, 0, 0 end
  end
  for k = 1, NSEE do zr[k], zi[k] = 0, 0 end
  for i = 1, Skin.N do u[i] = 0 end
  -- the flat skin, before the first tick: norns calls redraw() right
  -- after init, and the picture reads S.z
  shape_picture()
  m_in = midi.connect(params:get("midi_in"))
  m_in.event = midi_event
  g.key = grid_key
  last_t = util.time()
  ready = true
  -- the opening starts once Kac's drums are built, so it plays whole
  splash_t0 = util.time()
  start_solve()
  clock.run(life)
  say("strike the skin", Splash.DUR + 2.5)
end

function cleanup()
  util.make_dir(DATA)
  save_shape()
  params:write(DATA .. "state.pset")
end
