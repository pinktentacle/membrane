# membrane

![the opening](screenshots/opening.png)

A drum skin stretched over the grid, one key to a point of the skin. Strike
it and it rings with its own modes, the patterns it can vibrate in, each at
its own pitch; the screen shows the same modes moving, slowed down so the
eye can follow them. Draw a new frame with K1 held and the drum is solved
again: its pitches and its shapes change together. Glue its edges together
instead of fixing them, and the same skin becomes a torus, a Möbius band, a
Klein bottle, a projective plane, each with its own spectrum. And on the
second page, two drums of different shapes that sound exactly the same.

## Install

- **distaff**: open the scripts store (the bag button, top right), find it on the *made for
  distaff* shelf, press **get**, then **restart** when the page asks.
- **norns**: in maiden, `;install https://github.com/pinktentacle/membrane`,
  then SYSTEM > RESTART once so its engine is loaded.

## Play

| | |
|---|---|
| grid | strike the skin there (harder with *grid strike*) |
| grid, held | a light finger resting on the skin |
| K1 + grid | draw the frame: a key becomes frame, or skin again |
| K1 + K2 | the whole skin back |
| K2 | the next topology: drum, torus, Möbius band, Klein bottle, projective plane |
| K3 | strike the last point again; hold it for a roll |
| E1 | page: the skin, Kac's drums |
| E2 | the tension |
| E3 | the material, from skin to metal |

On the screen the skin is drawn as a mesh seen in perspective, moving as
it rings. The name of the topology is at the top left, and at the top right
the pitch of the fundamental, in Hz and as a note.

![the drum ringing after a strike, its fundamental at 116 Hz](screenshots/drum.png)

**Kac's drums**, the second page: the left half of the grid is one drum,
the right half the other. K2 strikes the left one, K3 the right one,
both with the same push to every mode: they sound the same. The grid
strikes either at a point (on a grid of 64, the one K2 or K3 struck
last; on a grid of 256 they lie one above the other). Below them, their
two spectra, one line per mode, the left drum's up and the right drum's
down: the lines meet.

On the screen, the two shapes are drawn as meshes, drum 1 on the left and
drum 2 on the right. Under them each tick is one mode's frequency, and a
tick is brighter while its mode rings. The number between the titles, diff,
is how far apart the two spectra are; it is about zero.

![Kac's drums: two shapes, one spectrum; the ticks are their shared frequencies, and diff how far apart the two spectra are](screenshots/kac.png)

## How it sounds

**The skin** is a lattice of 16 x 8 points, one per key of a grid of 128 (on
a grid of 64 a key holds two points, on one of 256 a point has two keys),
each pulled by its four neighbours (the five-point Laplacian). Its modes
are the eigenvectors of that operator, its pitches the square roots of the
eigenvalues: f = F sqrt(lambda), with F from the tension and the skin's
weight (a point is 3 cm of a thin mylar head). Nothing is normalised to the
fundamental, so a smaller drum, or one closed on itself, sounds where its
spectrum puts it. The lowest 40 modes sound, the lowest 16 are drawn. A
lattice only has as many modes as points, and the top of its spectrum is
the lattice's, not a membrane's; the lowest 40 of 128 are close to a real
skin's.

**The frame.** With K1 held, the grid draws: a key pressed becomes frame,
fixed, or skin again. When K1 is let go the drum is solved again, the
lowest modes of a symmetric matrix of up to 128 rows, in the background
("tuning..." on the screen, a moment), and the new drum
rings with its new pitches. A drum cut in two rings as two drums. The
frame is kept for next time. Striking the frame knocks on the rim.

**The topologies.** A drum's edges are fixed to its rim. Glue them instead,
and the skin is a closed surface or a band, drawn on the edges of the
screen in the usual notation for gluing a square: a hatched edge is fixed,
edges with the same arrows are glued, arrows the same way plainly, arrows
opposite with a twist.

- **drum**: all four edges fixed.
- **torus**: left glued to right, top to bottom.
- **Möbius band**: left glued to right with a twist; top and bottom fixed.
- **Klein bottle**: left to right with a twist, top to bottom plainly.
- **projective plane**: both pairs with a twist.

In the picture, the Klein bottle has double arrows on the top and bottom
edges, pointing the same way: those edges are glued plainly. The single
arrows on the left and right edges point opposite ways: those are glued with
a twist.

![the same skin with its edges glued into a Klein bottle: the arrows say which edges meet, and which way round](screenshots/klein.png)

A closed surface can also move all at once, a mode at zero frequency that
is left out. The torus and the drum happen to start within 14 cents of each
other here (the lattice is twice as wide as it is tall), the Klein bottle
and the projective plane on the torus's note too; the Möbius band starts
a tone lower. Above the fundamental they part: a twist keeps only some of
the torus's modes and brings in others.

**Losses.** Every mode dies away, the high ones sooner: T60 = T0 / (1 + b f),
from a skin (T0 0.9 s, b 1/150 Hz) to a sheet of metal (15 s, 1/3000 Hz).

**The strike.** A mallet in contact for six milliseconds (soft) down to
a fifth of one (hard) pushes on the skin at one point; each mode answers in
proportion to its shape there, times the mallet's spectrum. A mode with a
node line through the point is not excited at all: strike the centre and
the fundamental is strong, strike near the rim and the drum turns bright.
Each mode is heard with the sign of its net push on the air.

**A light finger.** A key held longer than a moment is a finger resting on
the skin. It damps each mode in proportion to that mode's energy under it:
the modes with a node line under the finger ring on, the rest die, as when
a string is touched for a harmonic.

**Kac's drums.** "Can one hear the shape of a drum?" (Kac, 1966): does the
spectrum alone give the shape? No: Gordon, Webb and Wolpert found two
different drums with the same spectrum in 1992. Each is made of seven
copies of a right triangle, unfolded across its edges by two different
rules, and a proof by transplantation carries any mode of one to a mode of
the other at the same pitch. Here the triangles are half-squares with legs
of three lattice steps, and since each unfolding is a reflection along a
line of the lattice, the proof still holds point by point: the two lattice
drums, 19 points each, have the same 19 eigenvalues. The script solves
both and shows how far apart their spectra are (to rounding, ~3e-15).
Struck the same way in every mode they are the same sound; struck at a
point they differ, because their modes have different shapes. What you
cannot hear is the shape.

**The picture** is the same sum of modes, each with its strike's amplitude
and its decay, played slowly: the fundamental about once a second, the
decays eight times longer. The fixed cells are drawn as the frame, the
fingers marked. On the grid, brightness is how far each point of the skin
is moving.

**MIDI**: a note strikes a point, 0 to 127 across the lattice row by row
(on Kac's page, below 64 the left drum, from 64 the right one), the
velocity its strength. CC 1 the tension, CC 2 the material, CC 3 the mallet.

## Parameters

- **membrane**: tension, material, mallet hardness, topology, grid strike,
  level
- **midi**: device, channel

## Licence

MIT. The engine and the eigen solver are this script's own.
