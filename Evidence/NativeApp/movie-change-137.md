# Movie Change 137

Changing a developed Movie's sound, discarding one of its clips or rebuilding it took 12 to 16 seconds for a full Super 8 or 16mm Film on a fast Mac.
It now takes 0.6 to 1.4 seconds.
The Movie a person gets is the same.

## What was slow

A changed Movie is assembled again from the same Developed Clips, which copies their compressed frames and takes well under a second.
Before that, every stored clip was decoded whole, and after it the whole new Movie was, to prove that they decode.
A full Super 8 Film therefore decoded its 200 seconds twice, about 7,000 pictures, for a change that makes no new picture.

## What changed

A clip and a Movie are still proven before a Movie is recorded or revealed; the proof is another one.

- A Developed Clip that is already revealed was decoded whole before it was revealed, under the SHA-256 its record keeps.
  Its file is hashed, and the same hash proves it.
  A clip that is not revealed yet, or whose hash differs, is decoded whole as before.
- The new Movie's picture is proven against its clips (`AssembledPicture`).
  Both are read as they are stored, side by side, and every frame must be the clip's own: the same bytes, the same decoder settings, in the same order, each at the time its clip plays it, starting at a key frame, with nothing before, between or after.
  Wherever that is not shown, for whatever reason, the whole picture is decoded as before and the decoder decides.
- The Movie's sound is decoded whole as before, live sound and built-in Soundtrack alike, because assembly cuts and repeats it.
  A silent Movie has no sound track, and one that has is refused as before.

Assembly itself is not changed, and nothing new is stored.
A Film's first Development is not changed either: it decodes each clip and the Movie whole.

Two details decide whether the comparison holds for real clips.

- It compares the times at which frames play, not the times stored with them.
  A clip's sound often ends a little after its picture, which leaves a gap at the cut, and the file stores the frames after a gap under other times than it plays them.
- Each clip may start one step of the Movie's clock, 1/600 of a second, away from where its length puts it, because assembly rounds each cut to that step.
  Within a clip no difference is allowed.

One more decides whether its end can be trusted.
AVFoundation's reader does not always say that it left a frame out.
Of a Movie of 30 frames cut off inside the last one, 185 to 189 of 200 plain reads on a Mac ended as completed with 29 frames and no error, in four runs, while a whole decode refused the file each time it was asked.
So the comparison counts the bytes it reads against the number the file lists, and a read that comes short proves nothing.
A Movie that lacks a frame of its clips is turned away at that frame without this; the count is for a Movie that lists a frame more than its clips have and is cut off inside it.

## Before and after

On an Apple M5 Pro with macOS 26.7.3 and Xcode 27.3, in optimized builds, on 26 December 2026.
The same benchmark was built against commit `b2741ac` and against the change, neither of them altered for the measurement.
One process made one change on its own copy of the Film; the two builds took turns and changed places each round, five runs each.
Two rows have ten: the rebuild, whose first five met a burst of other work, and the 20 different clips, whose two builds were too close to tell apart.
The recordings are synthetic, 1440 x 1080 HEVC at 30 frames a second with stereo sound, and every Film was developed by the build without the change.
Other work ran on the Mac at the same time, which is where the widest spreads come from.
"Decoded" is the number of pictures AVFoundation handed out, counted from outside the app, which a busy computer cannot move.

| Change | Before, median (spread) | After, median (spread) | Times faster | Decoded before | after |
| --- | --- | --- | --- | --- | --- |
| Sound to Silent, 20 clips of 10 s | 12.2 s (11.8 to 20.7) | 0.84 s (0.73 to 1.63) | 14.5 | 7,179 | 0 |
| Sound back to live, 20 clips | 13.0 s (12.0 to 13.4) | 0.85 s (0.83 to 0.87) | 15.3 | 7,179 | 0 |
| Discard the first of 20 clips | 12.4 s (12.0 to 12.9) | 0.79 s (0.78 to 0.84) | 15.7 | 6,820 | 0 |
| Discard the middle of 20 clips | 12.6 s (12.0 to 12.9) | 0.79 s (0.78 to 0.79) | 16.0 | 6,820 | 0 |
| Discard the last of 20 clips | 12.7 s (12.2 to 12.9) | 0.79 s (0.78 to 0.80) | 16.0 | 6,820 | 0 |
| Rebuild after a relaunch, 20 clips | 13.4 s (11.9 to 20.1) | 0.74 s (0.72 to 1.98) | 18.2 | 7,179 | 0 |
| Sound to Silent, 1 clip of 200 s | 12.5 s (11.8 to 12.9) | 0.70 s (0.68 to 0.80) | 17.9 | 7,200 | 0 |
| Sound back to live, 1 clip | 12.6 s (12.1 to 12.9) | 0.76 s (0.76 to 0.80) | 16.5 | 7,200 | 0 |
| Sound to Silent, 72 clips of 2.8 s | 14.4 s (14.2 to 14.5) | 0.94 s (0.89 to 0.94) | 15.4 | 7,127 | 0 |
| Discard the middle of 72 clips | 14.3 s (13.9 to 14.4) | 1.00 s (0.96 to 1.03) | 14.3 | 7,028 | 0 |
| Sound to Silent, 200 clips of 1 s | 16.4 s (16.0 to 16.6) | 1.22 s (1.21 to 1.31) | 13.4 | 6,999 | 0 |
| Discard the first of 200 clips | 16.1 s (16.0 to 16.5) | 1.33 s (1.32 to 1.38) | 12.1 | 6,964 | 0 |
| Discard the middle of 200 clips | 15.8 s (15.3 to 16.3) | 1.40 s (1.34 to 1.50) | 11.3 | 6,964 | 0 |
| Discard the last of 200 clips | 15.5 s (14.8 to 15.9) | 1.37 s (1.34 to 1.46) | 11.3 | 6,964 | 0 |
| Sound to Silent, 16mm, 16 clips of 10 s | 14.2 s (14.2 to 14.5) | 0.62 s (0.62 to 0.63) | 22.9 | 7,663 | 0 |
| Discard the middle of 20 clips, an older silent Movie | 11.6 s (11.0 to 12.0) | 0.73 s (0.70 to 0.76) | 15.8 | 6,802 | 0 |
| Sound to Silent, 20 clips that repeat four recordings, their originals chosen to go and still there | 12.9 s (12.1 to 13.2) | 8.3 s (7.5 to 8.3) | 1.6 | 7,179 | 4,315 |
| The same with 20 different clips | 13.1 s (12.1 to 23.3) | 13.2 s (11.9 to 15.0) | 1.0 | 7,179 | 7,179 |
| A Film's first Development, 5 clips of 4 s | 5.6 s (5.5 to 6.9) | 5.4 s (5.2 to 6.6) | 1.0 | 1,664 | 1,664 |

The first Development in the last row still decodes everything, and is there to show that it did not change.
In every row both builds made the same Movie: the same decoded pictures at the same times, the same sound packets, color tags and length.

Where originals wait to go, the Movie and each clip are still decoded before they do.
A Film that repeats recordings gains because clips with the same bytes share a decode there.
A Film of 20 different clips gains nothing: both builds decode the same 7,179 pictures, and their times cannot be told apart.
Peak memory was the same within 4 MB for every changed Movie, 185 to 229 MB; with originals waiting it was 239 MB against 227 MB.

A Movie the comparison cannot prove is read first and then decoded, so it could take longer than before.
The proof alone was timed for that, five runs of each build, on the Movie of 20 clips and four others made from it.

| The Movie proven | Before, median (spread) | After, median (spread) |
| --- | --- | --- |
| As assembled | 6.3 s (5.7 to 6.6), accepted | 0.30 s (0.29 to 0.54), accepted |
| Two clips swapped | 6.0 s (5.6 to 8.0), accepted | 6.2 s (5.3 to 6.3), accepted |
| The last clip missing | 5.9 s (5.1 to 6.5), accepted | 6.1 s (5.4 to 14.7), accepted |
| A changed byte in a frame halfway | 3.1 s (2.9 to 3.3), refused | 3.3 s (2.8 to 5.5), refused |
| Cut off at three quarters | 0.08 s (0.06 to 0.08), refused | 0.08 s (0.06 to 0.08), refused |

Where the comparison does not hold, the medians differ by at most 0.3 seconds, which is less than the runs differ among themselves.
Nothing the app does makes the second or third Movie; they stand for a fault in assembly, which the transaction's list of clips does not see and the proof before did not either.

## On iOS

The same benchmark ran in an iOS 27.2 simulator, once for each build and change, to see whether iOS's own reader places frames and counts bytes as the Mac's does.
Twenty changes, a sound change, one back and three discards of Movies of 5, 20, 72 and 200 clips, decoded no picture there and took 0.1 to 1.4 s.
The build before made the five changes of the Movie of 5 clips, decoded 571 to 714 pictures for each, and made the same Movie each time.
An earlier run, before the comparison counted the bytes it reads, had both builds make the changes of 20 and 72 clips too: the same Movies, up to 7,179 pictures decoded before and none after, and a sound change of 20 clips took 1.0 s against 73 s.
A simulator decodes in software, so those times say nothing about an iPhone.

The Movie cut off inside its last frame was read there too: 200 of 200 reads ended as completed with that frame missing, so there the reader's status never told.

The simulator's decoder draws over a changed byte in a frame that the Mac's refuses.
So both builds accept such a Movie there, after decoding it whole, and a clip with such a byte is refused by its hash in place of the decoder.
`MovieChangeTests` first expected the refusal and failed there for that reason; it now requires that the decoder is asked, which holds on either.
Its other tests at the time and those of `OriginalRemovalTests` passed there; the test of the eight Movies and the one of the cut-off clip were added later and ran on a Mac only.

## What is still checked

| Check | Where it runs now |
| --- | --- |
| Each clip is on disk with its record's SHA-256 | Before assembly, and again inside the transaction that records the Movie, as before |
| Each clip decodes whole | Before it is revealed, as before; a change takes that decode by its hash |
| The Movie has one picture track with frames in it, a length above zero, and a sound track only where one was chosen | The Movie's proof, as before |
| The Movie's picture decodes whole | A frame-by-frame comparison with clips that do, or else a whole decode |
| The Movie's sound decodes whole | The Movie's proof, as before |
| The Movie did not change while it was proven, and the bytes recorded are the bytes proven | A hash at the start and the end of the proof, and one of the recorded bytes, as before |
| Every kept clip is in the Movie, in order, and no other | The transaction compares the lists, as before; the comparison now also shows it of the frames |
| Originals go only after their clip and the Movie were decoded whole (PRD 2.1 FR-08) | A change that finds originals chosen for removal and still there decodes each clip and the Movie first, as `movie-cleanup-120.md` has it |

## Bad conditions

Twenty clips of 10 s unless it says otherwise, on each build.

| Condition | Before and after |
| --- | --- |
| Background cores (`taskpolicy -c background`), 5 runs | Sound to Silent: 12.6 s (12.5 to 13.0) before, 1.69 s (1.42 to 1.93) after. Discard the middle clip: 12.5 s (12.2 to 26.0) before, 1.94 s (1.34 to 2.23) after |
| The process killed while the Movie is written, and while it is proven, in a sound change and in a discard | The same in both: no Movie is recorded, the kept clips are right, the discarded one is gone, no work folder is left after a relaunch, and Rebuild Movie makes the same Movie |
| The app leaves the screen while the Movie is written, and while it is proven | The same in both: a sound change stops within 0.03 s and Rebuild Movie finishes it; a discard is not stopped by leaving, and finishes |
| A second sound change during the first | The same in both: the second is refused while the first runs, and the first finishes |
| A discard during a sound change | The same in both: the sound change is cancelled, and the discard makes the Movie with the new sound choice |
| A clip damaged on disk after Development, 5 clips of 4 s | The same in both: refused with AVFoundation's "Cannot Decode", no Movie recorded, and a Movie is made once the damaged clip is the one discarded |
| A Movie with a changed byte in a frame, or cut off | Refused by both with the same error |
| A small volume with too little room for the new Movie, in two amounts, 5 clips of 4 s | The same in both: refused as out of space, the clips and the new sound choice kept, and the Movie made once there is space |
| A change stopped in one build and finished by the other, both ways | The same Movie, so going back to the build before is safe |

Nothing measured got slower by more than the runs differ among themselves.
A damaged clip is now hashed before it is decoded, which was not timed on its own; a change hashes every clip in the 0.6 to 1.4 seconds it takes.

## What holds it

- `MovieChangeTests` (FilmRuntime) counts the decodes of a sound change, of a change back and of discarding the middle, first and last clip: none but the new Movie's sound.
  It requires a first Development to decode each clip and the Movie.
  It stops a discard at each file its proof reads: no Movie is recorded, the discarded clip stays gone, and the next Development makes the Movie.
  It changes a clip on disk, and requires the refusal it had before.
  It hands the proof Movies that are not their clips' (two clips swapped, a clip missing or twice, a frame missing, twice or late, a byte of a frame changed, a clip without a proof) and requires a whole decode of each.
  A Movie that ends early and one with its sound overwritten must be refused where the decoder meets the damage.
  It also hands the proof eight Movies that do hold every frame of their clips, each in a way that one part of the comparison alone turns away, and requires a whole decode of each (the table below).
- `MediaReadFailureTests` (FilmPersistence) reads a clip cut off inside its last frame ten times, and requires each read to say that it came short.
- `OriginalRemovalTests` (FilmRuntime) requires a change that finds originals waiting to go to decode the Movie and each clip before they do.

Each part of the comparison was taken out in turn, and the tests failed each time.

| Part of the comparison | What fails without it |
| --- | --- |
| The same bytes in each frame | A Movie with a changed byte in a frame |
| Each frame at its clip's time | A Movie with a frame late |
| The same decoder settings | A Movie with one byte of its H.264 settings changed |
| H.264 | A Movie of ProRes clips |
| A clip starts at a key frame | A Movie of a clip whose first frame was cut away |
| The same key frame marks | A Movie with another frame marked as a key frame |
| The same frames shown | A Movie that keeps a clip's first frame but hides it |
| Each clip where the last one ends | A Movie whose second clip plays 3/600 of a second late |
| Nothing after the last clip | A Movie with a frame more, in the time of the last one |
| The Movie ends with its last clip | A Movie whose last frame is held for a second |
| The bytes read against those listed, or the reader's status in their place | The clip cut off inside its last frame |

One line has no Movie of its own: the comparison takes only samples that hold a single frame, and AVFoundation's reader handed out no other kind here.
A Mac's decoder refuses the Movies with a byte of a frame or of the settings changed and the clip cut off, so those parts keep an unplayable Movie from being recorded.
It decodes the others whole, so the other parts keep a changed Movie the same as its clips.

The tests also failed against each of these: the whole decodes put back, an unrevealed clip taken for proven, a clip's hash not compared, clips without a proof accepted, the sound not decoded, stored times compared, no step allowed at a cut, a stop taken for a difference, a first Development's Movie only compared, and originals removed on the clips' hashes.
Counts hold the tests, never a clock.

## What is not proven

- No physical iPhone was used, so the time and the memory on one are not known.
  Background cores stand in for a slow processor, not for an old iPhone's video decoder.
- A power cut was not tried, only the end of the process.
- A hash proves that a clip's bytes are the ones Development decoded, not that a later iOS can still play them.
  The decode at each change did ask that of the iOS it ran on.
- The system's sound decoder does not always give the same answer for the same damaged file.
  Asked 240 times about 12 Movies whose table of sound packet sizes was damaged, the proof before accepted 50 times and this one 39.
  Both decode the sound alike, and this change alters nothing there.
- Two things about cuts were seen and are as they were, since assembly is not changed.
  Rounding each cut to 1/600 of a second adds up, to at most a third of a second over 200 clips.
  Where a clip's sound ends after its picture, the Movie has no picture until the next clip starts, up to one frame of the Film.
  In the simulator's player each such cut was black for 45 ms, five of five in a Movie of six clips, and a Movie of the same clips without the gaps had none.
