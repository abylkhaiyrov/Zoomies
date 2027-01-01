# Where the built-in runners come from

The cat, the dog and the horse are pixel silhouettes drawn on a 36 px grid (and again on an 18 px grid for non-Retina
displays). The poses of the dog and horse run cycles follow the chronophotographs of Eadweard Muybridge, which are in
the public domain:

- Horse: [The Horse in Motion, "Sallie Gardner" (1878)](https://commons.wikimedia.org/wiki/File:The_Horse_in_Motion_high_res.jpg), Library of Congress.
- Dog: [Animal Locomotion, plate 707, "Dog Dread galloping" (1887)](https://commons.wikimedia.org/wiki/Category:Dog_Dread_galloping).

The cat cycle is drawn from scratch and does not use a photograph.

## How the dog and horse frames were made

1. One full stride was picked from each series (8 phases: push, gather, swing, flight).
2. The silhouettes were cut out of the photographs, scaled with one factor per animal so that the proportions do not
   change from frame to frame, and aligned on the torso and a common ground line.
3. Every frame was then edited by hand on the pixel grid: the rider and the ground were removed, the legs were given one
   thickness and separated by a gap, and the heads, ears and tails were redrawn so that each animal is recognisable in
   every frame. The resting poses and all @1x frames are drawn by hand.

The first dog frame and frames 5 and 6 of the horse were redrawn later: the dog silhouette is now as large as in the
other frames, and the horse legs have the same thickness in every frame. The tail that was missing from those two frames,
and from frames 4 to 6 at @1x, was drawn in.

## How the cat frames were made

The cat runs in a rotary gallop, facing right. Every frame has two front and two hind legs, a head with two ears and a
thin tail that never reaches the ground:

| Frame | Front legs | Hind legs |
| ----- | ---------- | --------- |
| 0 | stretched forward in flight, the near one about to land | pushed back, apart |
| 1 | the near leg lands, the far one reaches | the near one swings forward, the far one is tucked |
| 2 | the far leg lands | both swing forward, apart |
| 3 | both on the ground | the far one lands, the near one is tucked |
| 4 | the near one lifts | the near one lands ahead of the far one |
| 5 | the near one swings forward | both push, apart |
| 6 | both swing forward | the far one leaves the ground |
| 7 | stretched forward in flight | pushed back, apart |

The hind paws are at least 2 px apart in every @2x frame. The body stays nearly level: the line of the back between 40 %
and 60 % of the width moves by 1 px at @2x (the limit is 3 px), and the test `CatBackLineTest` in `scripts/tests/`
fails if it grows. The @1x frames are not a reduced copy of the @2x bitmaps: the torso, head and tail are drawn
directly on the 18 px grid with their own line widths, and the legs are drawn pixel by pixel.

The result is stored as text, one grid per frame, in `art/runners/<id>/`; `scripts/build-runners.py` turns it into PNG
files and `scripts/build-website-data.py` writes `website/runner-data.js`. The photographs themselves are not part of
the repository.
