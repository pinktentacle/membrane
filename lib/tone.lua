-- membrane: from modes to sound
--
-- Pitch. On a lattice of spacing h the wave equation u_tt = c^2 Lap u has
-- modes at omega_k = (c / h) sqrt(lambda_k), c = sqrt(T / sigma) for a skin
-- of tension T (N/m) and areal density sigma (kg/m^2). So
--   f_k = F sqrt(lambda_k),   F = sqrt(T / sigma) / (2 pi h),
-- never normalised to the fundamental: a smaller drum, or one closed on
-- itself, sounds where its own spectrum puts it. A key here is 3 cm of a
-- 0.25 mm mylar head (sigma 0.26): the whole 16 x 8 drum is 51 x 27 cm.
--
-- Losses. Air and the skin's own friction take the high modes faster:
--   T60_k = T0 / (1 + b f_k),
-- T0 and b from the material: a skin (T0 0.9 s, b 1/150 Hz) to a metal
-- sheet (T0 15 s, b 1/3000 Hz). The material sets the losses only; the
-- pitch is the tension's.
--
-- The strike. A mallet in contact for tau seconds pushes like a half-sine
-- pulse; its spectrum is flat at low frequency and falls as f^-2 past
-- ~0.56 / tau (here its smooth envelope, without the pulse's exact zeros).
-- Mode k answers the strike at node p in proportion to phi_k(p) (a mode
-- with a node line through p is not excited at all) times that spectrum.
--
-- A light finger. A finger resting at p is a small local damper r; to first
-- order it adds r phi_k(p)^2 to mode k's damping (the mode's energy at p):
-- the modes with a node line through p ring on, the rest die, as when a
-- string is touched for a harmonic.

local Tone = {}

Tone.SPACING = 0.03
Tone.SIGMA = 0.26
-- the strike's gain: a medium strike peaks at ~0.3 to 0.45 in its first
-- milliseconds, every mode in phase, and is ~0.05 rms over half a second
Tone.GAIN = 0.125
-- the finger's added damping (1/s) on a mode of average strength there
Tone.FINGER = 60

function Tone.F(tension)
  return math.sqrt(tension / Tone.SIGMA) / (2 * math.pi * Tone.SPACING)
end

function Tone.T60(f, material)
  local T0 = 0.9 * (15 / 0.9) ^ material
  local b = (1 / 150) * (150 / 3000) ^ material
  return T0 / (1 + b * f)
end

-- contact time (s) of a mallet of hardness 0 (felt) .. 1 (a hard stick)
function Tone.contact(h)
  return 0.006 * (0.0002 / 0.006) ^ h
end

function Tone.mallet(f, tau)
  local x = 1.78 * f * tau
  return 1 / math.sqrt(1 + x * x * x * x)
end

-- the stick's own click, louder the harder
function Tone.click(v, h)
  return v * 0.05 * (0.2 + h * h)
end

local NOTES = { "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B" }
function Tone.note(f)
  if not f or f <= 0 then return "" end
  local m = math.floor(69 + 12 * math.log(f / 440) / math.log(2) + 0.5)
  return NOTES[m % 12 + 1] .. math.floor(m / 12 - 1)
end

return Tone
