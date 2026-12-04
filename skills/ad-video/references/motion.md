# Motion that reads as made by a motion designer

Most agent-made motion fails the same way: it is a slide deck that moves. The numbers below are
from motionmaxxing (github.com/Tejashmakwana/motionmaxxing, Apache-2.0): 53 professional motion
moments decoded frame by frame, 4,288 moves. Use them as defaults. Every render then goes through
a scripted look before a person sees it.

## Defaults (30 fps)

| What | Default |
|---|---|
| A move (translate, scale) | 12 frames (0.4 s); opacity 6 f, blur 7 f; median of all moves 10 f |
| Landing | decelerates (ease-out); 58% of landings |
| Leaving | accelerates (ease-in), ends at peak speed into the cut |
| Overshoot | under 9% of moves, late and slow; no bouncy springs by default |
| Arrival | by moving (offset, scale from oversize, blur decaying); opacity only as a 4-6 f helper |
| Nothing | grows from zero |
| Siblings | onsets 1-3 f apart, uneven; each move ~2x the gap, so tails overlap |
| Joins | hard cuts, on motion: shot A accelerates into the cut, shot B starts already moving; no crossfades between scenes |
| End | a resolved hold of 0.6-1.4 s |

## Tells that make it slop

Page chrome (a brand name in a corner, counters like "02 / 05", timecodes, progress bars, dials that
are not the product), a held left headline with a kicker, letter-by-letter typing, flat colour per
scene, a small card floating on a void, and fades everywhere.

## Genre: a person across years

- Pin the eyes to one point of the frame in every shot (a face-landmark pass, then scale and level);
  a hard cut on the beat then reads as a morph.
- Time accelerates: early years held, later years shorter, the drop runs fastest, then a long hold on
  today.
- One year numeral in a fixed place, tabular slots; a changed digit rolls (old leaves accelerating,
  new lands decelerating), clipped to its row.
- The pictures are the content, full frame; an app's UI is the establishing and the return shot. To
  enter a picture, push the camera into it until it fills the frame and cut to the same picture.
- A circular UI stays a circle when the brand says so: move the camera straight at it, never tilt.

## Gates (script them; quote the numbers)

| Gate | Pass |
|---|---|
| G0 | decodes, not blank, the picture moves |
| G2 | no run of more than 3 flat frames |
| G3 | end hold at most 1.4 s |
| Cuts | count them and measure each against the beat grid (±2 frames) |
| Fades | runs of 6+ frames of steady global change are dissolves: replace with cuts |

A frame-difference pass on a 72×128 grey copy of the film is enough for all five; it never judges
taste, only the tells.
