# The Capture Zoom slides between the iPhone's lenses, on a dial and by a pinch, and while a clip records

On 2026-12-21 the captain asked for "scrolling zoom like native ios camera app for film that have zoom feature".
Under ADRs 0017 and 0020 the 6×6, the Super 8 and the 16mm offered Zoom Steps only: one for each lens the iPhone has, nothing between them, no pinch, and nothing while a clip records.

**The Zoom Dial.**
The Zoom Steps stay where they are, and a tap on one still goes to that step's own zoom.
A slide along them, or a hold on one, opens the Zoom Dial across the whole control strip, as the 6×6's Focus and Exposure sliders open there.
The strip and the Viewfinder area keep their size and place.
The dial is a ruler that slides under a fixed mark with the zoom above it; each doubling takes the same length, and a haptic tick marks each lens and each end.
It closes about a second after the finger lifts, and the lit step then reads the zoom in use, such as 1.7x.

**A pinch.**
Asked whether a pinch on the Viewfinder zooms as well, he chose both.
A pinch opens the same dial, so the zoom is always read in one place.

**How far it goes.**
He chose the reach of the iPhone's own Camera app.
Photos go from the widest step to five times the longest one and movie clips to three times, at most 15x, and never past what the phone's camera reports: 15x for a photo and 9x for a clip on an iPhone 13 Pro.
Past the longest lens the picture is enlarged from fewer of the sensor's pixels, as in the Camera app; the saved picture and clip keep their sizes.
An iPhone with one rear lens now shows its 1x step and has a dial, to 5x for photos and 3x for clips.

**While a clip records.**
He chose that the dial, the steps and the pinch stay on while a clip records.

**Which camera runs.**
With focus on Auto the rear lenses run as the one combined camera the iPhone offers, which changes lens by itself as the zoom passes it, without a pause and without ending a clip.
In the 6×6's Manual focus and the Super 8's Fixed focus the app runs the one lens the zoom calls for, because holding one focus position is a matter for one lens; the picture pauses briefly where the zoom passes from one lens to the next.
A clip cannot change camera, so one started on Fixed stays on its lens and zooms from that lens's own step upward.
Changing the focus switch while a clip records holds or frees the focus at once, and the camera is changed when the clip ends.
On an iPhone whose combined camera has no 4:3 movie size matching the wide lens's, clips use one lens at a time, with the same pauses.
In dim light or very close to the subject the combined camera may show 3x from its 1x lens, as the Camera app does.
Fusing pictures from two lenses stays off, so a photo is one lens's exposure, as before.

**What stands.**
The Disposable, the Instant and every front camera keep their single lens and get no zoom.
The zoom starts at 1x when the camera opens and on the return from the front camera.
Focus position, exposure bias and tap-to-focus carry on across every lens.
Development, the looks, their treatment versions, the output sizes and every saved Film are unchanged; nothing about zoom is stored with a Film or chosen at Load Film.

**What this supersedes.**
ADR 0017's "No step between these is offered, and neither is a pinch or any digital zoom" and "an iPhone with one rear lens shows no zoom control" no longer hold.
ADR 0017's "A step can be taken only between exposures, as a lens switch can" now holds only for the moment a photo is being taken and saved.
ADR 0020's "there is nothing between them and no pinch or digital zoom" and "A step is taken only between Recorded Clips, never while one records" no longer hold.
The rest of both ADRs stands, the steps' labels and the rule that a sensor-crop step appears only where the phone's camera reports one included.

The alternatives considered were a dial without a pinch, a reach that stops at the longest lens so that nothing is enlarged, and zooming only between clips.
The accepted costs are that a picture or clip taken past the longest lens is softer, that a zoom during a clip is in the Developed Movie as it was made, and that the two hand-focused settings keep a short pause at each lens.

Decided by the captain on 2026-12-21.
