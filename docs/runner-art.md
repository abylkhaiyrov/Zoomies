# Where the built-in runners come from

The cat, the dog and the horse are pixel silhouettes drawn on a 36 px grid (and again on an 18 px grid for non-Retina
displays). The poses of the run cycles follow the chronophotographs of Eadweard Muybridge, which are in the public
domain:

- Horse: [The Horse in Motion, "Sallie Gardner" (1878)](https://commons.wikimedia.org/wiki/File:The_Horse_in_Motion_high_res.jpg), Library of Congress.
- Cat: [Animal Locomotion, plate 719, "Cat galloping" (1887)](https://commons.wikimedia.org/wiki/Category:Plate_719_%27Cat_galloping%27_by_Eadweard_Muybridge).
- Dog: [Animal Locomotion, plate 707, "Dog Dread galloping" (1887)](https://commons.wikimedia.org/wiki/Category:Dog_Dread_galloping).

## How the frames were made

1. One full stride was picked from each series (8 phases: push, gather, swing, flight).
2. The silhouettes were cut out of the photographs, scaled with one factor per animal so that the proportions do not
   change from frame to frame, and aligned on the torso and a common ground line.
3. Every frame was then edited by hand on the pixel grid: the rider and the ground were removed, the legs were given one
   thickness and separated by a gap, and the heads, ears and tails were redrawn so that each animal is recognisable in
   every frame. The resting poses and all @1x frames are drawn by hand.

The result is stored as text, one grid per frame, in `art/runners/<id>/`; `scripts/build-runners.py` turns it into PNG
files. The photographs themselves are not part of the repository.
