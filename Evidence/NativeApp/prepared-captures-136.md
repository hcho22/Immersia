# Prepared Captures 136

Develop Film made a person wait while every capture was rendered and checked.
A full Disposable took 4.1 s on a fast Mac and a Super 8 Film of 72 clips took 48 s, and the Disposable took 8.3 s on that Mac's slow cores.
Immersia now prepares each saved capture while the person shoots, and the same taps take 0.15 s, 7.5 s and 0.4 s.
Nothing of it shows before the tap, and the developed files are the same.

## What was slow

Development did all of its work after the tap.
For each capture it rendered the original with its treatment, stored the result, and decoded the stored file whole before anything was revealed.
A Movie Film then joined its clips and decoded the whole Movie.
None of the work on a capture depends on the tap: the treatment follows from the Film and the capture's number, and an original never changes once it is saved.

## What changed

The captain chose on 2026-12-26 that this work may be done before the tap, unseen (ADR 0038).
`FilmProcessor.prepareNextCapture` develops one saved capture of a Roll or Movie Film through Development's own code, decodes the file whole, and keeps it under a name that says what it was made from and its own SHA-256.
Development takes such a file only where the original's SHA-256, the seed, the treatment version, the renderer and the file's own SHA-256 all match.
It then stores those bytes and does not decode them again; everything else it develops as before.
The app prepares the Film whose Film screen was opened last, one capture at a time and at low priority, whenever the camera is at rest, a Group Film's too (`DevelopmentPreparation`).
It prepares only with half a gigabyte more free than the low-storage warning's 2 GB, and a reading of less than 2 GB gives back everything prepared, for every Film.

An Instant Film and a Group Film's Rolls are not prepared, and joining a Movie's clips still waits for the tap.

## What the iPhone does now that it did not do before

All of this is work the tap did before, moved earlier; it was measured on the Mac named under "Before and after".

| For each capture | Processor time | Written, and kept until the tap |
| --- | --- | --- |
| Disposable photo | 0.19 to 0.20 s | 3.4 MB |
| 6×6 photo | 0.18 s | 3.0 MB |
| Super 8 clip of 2.8 s | 0.4 s | 2.8 MB |
| 16mm clip of 2.8 s | 0.4 to 0.5 s | 2.9 MB |

A full Disposable takes 5.1 s of processor time in all and keeps 92 MB beside 61 MB of originals until the tap.
A Super 8 Film of 72 clips takes 27 s and keeps 200 MB beside 268 MB.
After the tap the Film's folder is as large as before, since each prepared file is removed once Development has taken it.

The highest memory while preparing was 532 MB for a Disposable, 329 MB for a 6×6, 424 MB for a Super 8 and 787 MB for a 16mm.
Development itself reached 534 MB, 305 MB, 437 MB and 811 MB before, with the camera closed; preparing can reach it while the camera is open.

## Before and after

Everything here was measured on 2026-12-26 on an Apple M5 Pro with macOS 26.7.3 and Xcode 27.3, in optimized builds.
"Before" is the packages at `338d9cab`.
One benchmark was linked against the packages of each commit, neither of them edited, and it prepares at the low priority the app asks for.
Each run was a process of its own on its own copy of one Film, and the kinds of run took turns.
The photos are 12 megapixel HEIC pictures of about 2.3 MB, and the clips are synthetic, 1440 x 1080 HEVC at 30 frames a second with stereo sound, about 3.7 MB each.
The time is from the tap to the end of `FilmProcessor.develop`, which is when the Film's screen reveals it.
Times are medians with the lowest and highest run, of five runs where a number does not say otherwise.

| Film | Before | Nothing prepared | Half prepared | All prepared | Times faster, all prepared |
| --- | --- | --- | --- | --- | --- |
| Disposable, 9 photos | 1.45 s (1.44 to 1.46) | 1.45 s (1.42 to 1.46) | 0.87 s (0.86 to 0.87) | 0.05 s (0.05 to 0.05) | 28.4 |
| Disposable, 18 photos | 2.78 s (2.77 to 2.79) | 2.77 s (2.75 to 2.80) | 1.49 s (1.47 to 1.50) | 0.10 s (0.10 to 0.10) | 28.2 |
| Disposable, 27 photos | 4.09 s (4.06 to 4.14) | 4.09 s (4.04 to 4.12) | 2.25 s (2.24 to 2.26) | 0.15 s (0.15 to 0.15) | 27.0 |
| 6×6, 12 photos | 1.70 s (1.68 to 1.71) | 1.69 s (1.66 to 1.69) | 0.96 s (0.95 to 0.97) | 0.06 s (0.06 to 0.06) | 29.9 |
| Super 8, 12 clips | 8.43 s (8.25 to 8.65) | 8.51 s (8.24 to 8.58) | 4.84 s (4.76 to 5.18) | 1.40 s (1.36 to 1.43) | 6.0 |
| Super 8, 36 clips | 24.4 s (24.3 to 25.1) | 24.9 s (24.0 to 25.7) | 14.2 s (14.0 to 14.9) | 3.58 s (3.35 to 3.99) | 6.8 |
| Super 8, 72 clips | 48.2 s (47.9 to 48.5) | 47.7 s (47.6 to 47.8), 2 runs | 27.6 s (27.4 to 28.1) | 7.55 s (7.43 to 7.67) | 6.4 |
| Super 8, one clip of 200 s | 44.6 s (44.1 to 44.7), 3 runs | not run | not run | 6.85 s (6.60 to 6.92), 3 runs | 6.5 |
| 16mm, 12 clips | 11.5 s (10.8 to 11.7) | 11.4 s (10.9 to 11.8) | 7.08 s (6.53 to 7.20) | 1.80 s (1.53 to 1.88) | 6.4 |
| Disposable, 27 photos whose originals are removed | 4.69 s (4.52 to 4.71) | 4.14 s (4.05 to 4.33) | not run | 0.20 s (0.19 to 0.25) | 23.7 |
| Super 8, 12 clips whose originals are removed, 3 runs | 8.65 s (8.30 to 8.91) | not run | not run | 1.39 s (1.29 to 1.41) | 6.2 |
| On slow cores: Disposable, 27 photos | 8.32 s (7.53 to 8.52), 3 runs | 7.13 s (7.04 to 8.50), 3 runs | not run | 0.41 s (0.41 to 0.48), 3 runs | 20.1 |
| On slow cores: Super 8, 12 clips, 3 runs | 13.2 s (13.0 to 13.2) | not run | not run | 1.60 s (1.48 to 1.62) | 8.3 |

The slow cores are this Mac's efficiency cores (`taskpolicy -c background`), a stand-in for an older processor and not a measurement of an iPhone.

In one screen recording of each on the iPhone 17 simulator with iOS 27.2, the photos of a full Disposable were on the screen 4.47 s after the tap before, and 0.33 s after it with all 27 prepared.

What a busy computer cannot move was counted too:

| Film | What the tap develops, before | with all prepared | Video decodes the tap starts, before | with all prepared |
| --- | --- | --- | --- | --- |
| Disposable, 27 photos | 27 photos | 0 | 0 | 0 |
| Super 8, 12 clips | 12 clips | 0 | 74 | 2 |
| Super 8, 36 clips | 36 clips | 0 | 218 | 2 |
| Super 8, 72 clips | 72 clips | 0 | 434 | 2 |

The two that are left are the whole decode of the joined Movie, its picture and its sound.
With nothing prepared the tap develops and decodes exactly as much as before.

Every developed photo had the same bytes in all of these runs, before and after.
Developed Clips were compared frame by frame, since this Mac's encoder writes the same frames in two ways when it is busy (`clip-encoder-variance-102.md`).
Prepared clips differed from the ones of before as two runs of before differ from each other: never in a clip's first five frames, and about as often (47 of 157 clips, against 64 of 229 between two runs of before).

## Bad conditions

| Condition | What happened |
| --- | --- |
| Ten captures saved one after another with preparing running beside every save, five times | A photo's save took 3 ms (3 to 5) with it and 6 ms (3 to 9) without, and a clip's 4 ms (4 to 7) and 8 ms (4 to 11). The app starts none while a capture is taken or saved, so there only a photo already begun can meet a save |
| What the Journal and the Film screen read from the store on the main thread, over and over while captures are prepared, five times | A read took 0.16 ms while photos were prepared and 0.55 ms without, and 0.28 ms and 0.84 ms with clips; both are quicker beside other work, probably because an idle processor runs slower. The longest of about 1,300 took 0.4 ms and 1.6 ms with photos, and 0.6 ms and 1.4 ms with clips |
| Killed while preparing the 1st, 14th or 27th photo, or the 1st, 6th or 12th clip | Every capture prepared before it stayed, no half-made file was left after the next launch, and the tap developed the rest itself |
| Killed while the tap was developing the same ones | Development went on from there with the captures still prepared, and nothing was developed again |
| Six prepared files damaged: one bit changed, one cut in half, two swapped, one emptied, one missing | The tap developed exactly those six itself, and every photo had the same bytes as before |
| The iPhone fills up while a Film is shot, on a volume of 4 GB: 20 photos saved and prepared, then other files that left 34, 45 or 55 MB, then 7 more photos | All 7 were saved each time, as before. The reading as the app came back gave back the 20 prepared files, 68 MB. Without that, 0, 3 and 7 of the 7 were saved |
| The priority of the threads that hand the rendering to the graphics processor, read at each hand-over, two runs of each | All 240 for 6 photos and all 7,938 for 6 clips came from threads of kernel priority 20, the one of low-priority work. Started from a plain task of the main thread, which waits for each capture, all of them came from 37, since Swift lifts work to the priority of whoever waits for it |
| A finished photo opened every 50 ms by a thread as urgent as the main one while another Film's 27 photos are prepared, three runs of each | It took 56 ms (55 to 57) with it and 56 ms (56 to 59) without |
| A thread that waits for less urgent work, looked for by Xcode's Thread Performance Checker | On the Mac it looked at 12,577 waits while captures were prepared and reported none. In the simulator it reports one inside iOS's own image decoding, with no code of the app in it, in tests that prepare a capture and in tests that do not, as it did before |
| A Group Film's camera records while a personal Film has 6 captures to prepare | None is prepared until it rests, then all 6 |
| Space for two more photos only | Two photos were prepared, no half-made file was left, and with space again the tap developed the other 25 |
| 500 Films in the Journal | The store opened in 27 ms (25 to 29) at launch, and in 25 ms (23 to 26) before, 5 launches of each. A look that finds nothing to prepare took 1 ms. Only one Film is ever prepared |
| Nothing prepared, the most a person can lose | As fast as before within what the runs differ by, for every Film it was measured on in the table above |
| A tap after 2 of 3 clips, with the second being prepared | The tap took the first, waited for the second and developed only the third (`CapturePreparationTests`) |
| A tap 0.1 s after the first capture began being prepared, five runs of each in turn while the Mac was busier than for the table above | 4.45 s (4.27 to 4.60) for 27 photos and 5.26 s (5.00 to 5.44) before, and 4.17 s (4.12 to 4.48) for 6 clips and 4.44 s (4.25 to 4.70) before |
| Delete Film while a capture is prepared | The work stopped and nothing of the Film was left (`CapturePreparationTests`) |
| A Film shot before the update | It is prepared once its Film screen opens (`DevelopmentPreparationTests`) |
| An app or iOS update between the save and the tap | What the earlier build prepared is not taken, and the captures are prepared again or developed at the tap (`CapturePreparationTests`) |

A clip that stops being prepared, because the shutter was tapped or the app left, starts again from its beginning, so a long clip can cost more work than Development would have.
The one of 200 s took 34 s to prepare on this Mac.
A capture that cannot be prepared is not tried again until something changes: the next save, the Film screen opening, or the app coming back.
Free space is read as the app comes to the screen, as the camera opens, and after each save, one that failed too.
So one capture can still fail where it would have been saved before: the first one taken after about 2 GB of space went since the reading before it, with the camera open all that time.
That failure makes the reading that gives the space back, so the next one has it.
Preparing gives way to a Group Film's camera but not to its Development, which has a processor of its own, so one capture of each can be rendered at once.

## What is still checked

Every check from before still runs, each on the same bytes as before; one of them now runs earlier.

- An original's SHA-256 is still on its record, and what is prepared from it is bound to that hash.
- The seed and the treatment version are still assigned and stored when Development starts, and a prepared file is taken only where they are the ones it was made with.
- A developed file is still decoded whole before its hash counts as proof.
  For a prepared capture that decode is the one made as it was prepared, and the hash of the bytes decoded then is checked again on the bytes read at the tap.
- The store still writes a developed file whole or not at all, and still hashes every stored file against its proof in the transaction that reveals the Film.
- The Movie is still joined, checked against its clips and decoded whole after the tap.
- An original still goes only after its developed file is revealed, on disk with its recorded hash, and proved by a whole decode.
  For a photo that proof is now the one the same Development holds, as it already was for a clip.
- Whether a Film may be shot, and the Trial, are decided where they were; preparing reads neither and writes nothing to the store.

## What removes a prepared file

| What happens | What removes it | The test that holds it |
| --- | --- | --- |
| Development takes it | `DevelopmentWorker.run`, once the store has the capture | `CapturePreparationTests`, the first test |
| Development does not take it, or the capture was prepared twice | `DevelopmentWorker.run`, all of the Film's as it is revealed | `CapturePreparationTests`, the test of files that are not what Development would make |
| Delete Film, also while a capture is being prepared | `FilmProcessor.deleteFilm`, which stops the work and waits for it first | `CapturePreparationTests`, the Delete Film test |
| Delete Film cut off by an exit | `FilmRepository.recover` at the next launch, since the Film is gone | `PrivacyRecoveryTests`, the test of prepared captures |
| The app is ended while a file is half made | `FilmRepository.recover` at the next launch | the same test |
| The app is ended after the reveal and before the removal | `FilmRepository.recover` at the next launch, since the Film is developed | the same test |
| The app leaves the screen | the capture in progress is stopped and its half-made file removed, a photo whose rendering ends later is not kept, and finished ones stay | `CapturePreparationTests`, the two tests of leaving the app |
| The iPhone runs low on space | `FilmProcessor.removePreparedCaptures`, on each reading of less than 2 GB free, for every Film | `CapturePreparationTests`, the test of giving space back, and `DevelopmentPreparationTests`, which holds when the app calls it |

A Group Film's Rolls and the Instant have no prepared files, and a capture can be discarded only once it is revealed, when none is left.

The packages were broken in 27 ways, one at a time, in what Development may take, in which Films are prepared, at which priority, in what stops the work and in what removes a file, and each time the test that owns it failed.
The app was broken in four, several of its conditions at once, and each time the tests that hold them failed.

## What is not proven

No iPhone was measured.
Only a real one can show:

- how much a capture prepared beside a running camera adds to the shutter's delay, and whether the camera's own memory and a 12 megapixel render fit together on the oldest iPhone;
- how warm the iPhone gets, how much battery a full Roll or Movie costs, and how often heat or Low Power Mode holds the work back;
- that iOS's default file protection covers the prepared files as it does the originals beside them;
- how long the tap takes there, before and after.

Joining the clips of a Movie Film still waits for the tap, and is most of what is left there.
