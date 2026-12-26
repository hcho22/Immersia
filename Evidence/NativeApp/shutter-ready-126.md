# Shutter Ready 126

The shutter comes back as soon as a capture is safe on disk, and the save goes on behind it.
A photo used to hold the shutter for 79 ms and now holds it for less than 1 ms.
A 10-second clip held it for 1.4 s and a 60-second clip for 6.5 s, and each now holds it for less than 1 ms.
Up to ten captures can wait like this, and the next one waits for a save.
These are times on a fast Mac without the camera's own processing, and no iPhone has run this yet.
A stop at any step loses no capture, saves none twice and keeps them in order.

## What was slow

The shutter stayed off until a capture was committed to its Film.
The camera handed a photo or a clip over, the app decoded it whole, wrote the save's own record and copies, flushed each of them, and only then could the next one be taken.
A clip decodes in proportion to its length, so the wait grew with it.
[Capture save once 125](capture-save-once-125.md) made that save shorter and left the shutter waiting for all of it.

A capture is safe earlier than that.
Once it is flushed beside its recovery record it survives a stop, and the next start of the app saves it from there, as it always has.

## What changed

- The shutter comes back once a capture is on disk beside its record.
  A photo's file is checked to hold one whole picture first, and a clip's header to have one picture track, at most one sound track and no more frames than its Film has left.
- `CaptureSaveQueue` then decodes and commits the captures behind the shutter, one at a time, in the order taken.
- "Saved" still means committed, and the Journal, Development and "Film complete" at the end of a Film still go by the store.
- The shooting screen counts the captures waiting: exposures or time left, and whether the shutter can take another.
- An Instant keeps the old wait, since its print is made from the saved capture.

## The states of a capture

| State | On disk | The shutter | A stop here |
| --- | --- | --- | --- |
| 1. Asked | Its record, flushed | Off, or Stop for a clip | A record without a file is removed. A clip iOS had closed whole is saved. |
| 2. Taken by the camera | Its record and a file not yet flushed | Off | Saved if the file is whole. The shutter had not come back. |
| 3. Waiting | Its record and its file, flushed | **Free** | Saved at the next start, in its place in the order. |
| 4. Being checked | The same | Free | The same. |
| 5. Being committed | The same, and the save's own journal | Free | The save goes on from its journal, once: the Film keeps a receipt for each capture. |
| 6. Saved | On its Film. The staged file goes. | Free | A staged file still there is found saved already and removed. |

What each state change waits for:

- 1 to 2 is AVFoundation's callback, and the shutter allows only one capture in states 1 and 2.
- 2 to 3 is the flush. A capture that fails here goes to Held.
- 3 to 4 waits for the capture before it to be saved.
- 4 to 5 is the complete check, and 5 to 6 the commit. A failure in either goes to Held.

**Held.**
A failed capture or save stops everything behind it and takes the shutter away, except from a clip that is recording, which ends first.
Nothing on disk is touched, and the notice and Resume Camera are the ones there were.
Resume Camera, Done, Finish & Develop Early and the next start of the app all save what is on disk from the first capture on, in order.
Nothing taken later can overtake a capture that is still to be settled.

**Cancelled.**
Only Delete Film gets here, and a Group Film that is over for this phone, which deletes its Roll.
The save in progress ends, nothing after it is committed, and every staged file goes before the Film does.

**The order** is the time in each capture's record, which recovery sorts by.
A record's time is at least a millisecond after the one before it, so a clock set back between two captures does not swap them.

**The bound** is ten captures waiting, and one on an Instant.
The eleventh waits for a save, as every capture did before.
Memory holds one waiting capture at a time, since each is read again from disk as it is checked.
Storage holds no more than before either: the waiting files are the Film's own exposures, and the commit clones them.

## Which rules hold, and where

| Rule | Before | Now |
| --- | --- | --- |
| A record is flushed before the camera is asked | `capturePhoto`, `startMovie` | The same, in `CaptureSaveQueue.begin` |
| A capture's file is flushed | Before the commit | Before the shutter comes back |
| Its picture and sound decode to the end | A photo before its file was staged, a clip after | At the start of its save. A photo that fails stays on disk until recovery removes it and says so. A clip that fails stays, as before. |
| The hash of the checked bytes proves every later copy | From the check on | The same |
| The journal, the Trial's receipt, the Film's copy and the database, each flushed in this order | `TrialCoordinator` and `CaptureCommitJournal` | The same code, untouched |
| A capture is saved once | The Film's receipt for its id | The same |
| No Film passes its capacity | The store, and the shutter waiting for it | The store, and the Film with every capture waiting counted, which the backend checks before it opens a capture and which bounds a clip's length |
| The first saved capture uses the Trial | At its commit | At its commit |
| Development, Done and Finish & Develop Early wait for the save | One capture | All that wait |
| A Group Film's end | The camera closed with its capture saved | It waits for the captures of its Roll before it develops, sends or withdraws any |
| Delete Film cancels a capture not yet saved | One capture | All that wait |
| A sealed capture is never shown | No preview of it exists | The same. The files wait in the same private folder. |

## How it was measured

The camera itself does not run on a Mac or in the simulator, so a benchmark drives the shipping `CaptureSaveQueue`, `TrialCoordinator` and stores in the calls and the order that `AVFoundationCaptureBackend` makes.
It measures from the capture handed over until the shooting screen reads that the shutter is free.
"Today" is commit 9ad6934, "checked once" is commit 2bdd9cd, which this change starts from, and "now" is this change.
All three were built in release and ran in one process on an M5 Pro Mac, in a new random order each round and on a new store each time, after one round to warm up.
Photos are 12 MP JPEGs of 3.9 MB, and clips are HEVC at 1440 x 1080 and 30 frames a second with sound.
Times are medians with the lowest and the highest in brackets.

From a capture handed over until the shutter is free, for each capture, with no pause before the next one:

| Workload | Today | Checked once | Now | Captures measured of each |
| --- | --- | --- | --- | --- |
| 10 photos | 79.1 ms [75.4 to 80.8] | 29.9 ms [28.7 to 31.0] | 0.75 ms [0.67 to 20.6] | 50 |
| 27 photos, a full Film | 79.0 ms [74.9 to 82.2] | 30.0 ms [28.2 to 31.4] | 28.2 ms [0.67 to 38.4] | 135 |
| 8 clips of 2 s | 260.5 ms [232.4 to 301.5] | 36.6 ms [34.6 to 40.8] | 0.53 ms [0.43 to 0.79] | 40 |
| 5 clips of 10 s | 1,374 ms [1,018 to 1,564] | 134 ms [132 to 137] | 0.61 ms [0.54 to 0.80] | 25 |
| 3 clips of 60 s | 6,492 ms [5,657 to 12,765] | 729 ms [706 to 752] | 0.91 ms [0.73 to 1.93] | 15 |
| 1 clip of 200 s, a full Film | 25,469 ms [24,726 to 27,243] | 2,346 ms [2,339 to 2,358] | 0.86 ms [0.83 to 0.89] | 5 |

The highest time in the first row is the tenth photo, which fills the last of the ten places and waits for the save under way.
The full Film of 27 photos is the same bound at work.
Photos taken faster than they save fill the ten places, and from there each one waits for a save, as in the commit before.
Nobody presses a shutter 27 times with no pause at all, and this row shows what happens if they do.

From the first capture handed over until all are saved, medians of five runs:

| Workload | Today | Checked once | Now |
| --- | --- | --- | --- |
| 10 photos | 793 ms | 304 ms | 296 ms |
| 27 photos | 2,134 ms | 817 ms | 792 ms |
| 8 clips of 2 s | 2,101 ms | 303 ms | 309 ms |
| 5 clips of 10 s | 6,791 ms | 679 ms | 679 ms |
| 3 clips of 60 s | 19,375 ms | 2,193 ms | 2,200 ms |
| 1 clip of 200 s | 25,483 ms | 2,361 ms | 2,361 ms |

So the saves take as long as in the commit before, within the spread of the runs.
Peak memory is level for photos, at 131 MB in all three.
For clips it is a little higher than today: 68 MB against 60 for the five of 10 seconds and 401 MB against 385 for the one of 200 seconds, where the commit before took 64 and 402 MB.

What is done before the shutter is free, counted for one capture, which the load on a Mac cannot move:

| | Today | Checked once | Now |
| --- | --- | --- | --- |
| A photo: decodes | 3 | 1 | 0 |
| A photo: hashed, read, written | 30.8, 23.2, 11.6 MB | 15.4, 11.6, 3.9 MB | 0, 0, 3.9 MB |
| A photo: flushes | 11 | 9 | 2 |
| A 2-second clip: frames decoded | 180 | 60 | 0 |
| A 2-second clip: hashed, read, written | 14.8, 16.9, 3.7 MB | 7.4, 9.3, 0 MB | 0, 0.01, 0 MB |
| A 2-second clip: flushes | 10 | 8 | 1 |

A capture's recovery record is flushed before the camera is asked, as before, and is in none of these counts.

## Bad conditions

Each ran on the same benchmark with real files, stores and processes.
The Trial's receipt was a file and never the Keychain.

- **No pause.**
  Ten photos and eight clips in a row are the first and third rows above.
- **The last captures of a Film with others waiting.**
  Photos 24 to 27 were taken with four captures waiting, the 28th was refused, and 27 were saved.
  With two clips waiting the next could last 30 frames, all that was left, and the Film ended at 6,000 of 6,000 frames.
- **A stop at every step, then the next start.**
  With three captures taken the process was ended at each of the eight steps of the first save and seven of the second, for photos and for clips.
  All three captures were on the Film after the next start, once each, in order and whole, in all 30 stops, and the first of them had used the Trial, with its date.
- **A stop at any moment.**
  The process was ended from outside at 60 random moments in a row of six photos, and at 60 in a row of six clips, with two or more captures on disk in 52 and 48 of them.
  336 photos had freed the shutter and 338 were on their Films after the next start.
  340 clips had freed it and 343 were on their Films.
  The other five had reached the disk before the stop but not the shutter.
- **The app leaving the screen with captures waiting.**
  The camera stops, the captures waiting are saved and the shutter stays off until the camera runs again, which `CaptureSaveQueueTests` holds.
- **The disk full on the second of three.**
  One capture was saved, two were kept, the shutter waited and the usual notice was told, for photos and for clips.
  With space again the retry saved the three in order.
- **The disk full as a photo is handed over, with two waiting.**
  The two waiting were saved, nothing of the third was left, the shutter waited and the failure was told.
- **A damaged capture in the middle of three.**
  A photo that does not decode was removed and told, and the two around it were saved.
  A clip that does not decode was kept with the one behind it, the one before it was saved, and it was told.
- **Delete Film at 20 moments with five captures taken.**
  Between none and all five had been saved, and nothing of the Film was left in any of the 20, for photos and for clips.
- **Slow cores.**
  On the efficiency cores alone (`taskpolicy -c background`) a photo held the shutter for 168 ms [128 to 187] and now holds it for 2.0 ms [1.1 to 44.7], over five runs of ten photos.
  A 2-second clip held it for 345 ms [293 to 435] and now for 1.8 ms [1.2 to 2.8], and a 10-second clip for 1,506 ms [1,306 to 1,590] and now for 2.1 ms [1.5 to 2.7], over three runs each.
  Ten photos were all saved after 0.79 s instead of 1.70 s, and five 10-second clips after 1.06 s instead of 7.49 s.

## Tests

- `CaptureSaveQueueTests` (NativeAdapters) holds the rules on real files: the shutter free with nothing decoded or committed, the order through a clock set back, the capacity with captures waiting, the bound, a failed save, a failed save under a recording clip, a damaged photo, a damaged clip, leaving the app, finishing and Delete Film.
- `CaptureSaveQueueIntegrationTests` (FilmRuntime) stops the save at each of its steps with captures waiting, then opens the store again as the next start of the app does.
- `CaptureOperationTests`, `CapturedMediaFileTests`, `CaptureRecoveryIntegrationTests` and `TrialIntegrationTests` keep the intents they had, on the new calls.
- `CaptureControllerIntegrationTests` holds what the shooting screen counts and offers, and `GroupFilmsTests` a withdrawal and a send with a picture waiting.

The package tests ran with Xcode 27.3 on the Mac: NativeAdapters, FilmRuntime, and the TrialCommitStudy and DevelopmentProcessExit probes, with no failure.
The hosted tests ran whole on an iPhone 17 Pro simulator with iOS 27.2, without the two StoreKit suites, and so did the shooting screen's screen tests, the harness classes that take captures, and the ExportPrivacyHarness recovery tests, with no failure.

Each new and edited test failed once against a copy of the code with its rule broken, in 28 breaks of the packages, three of the app and one of the ExportPrivacyHarness.
Each then passed ten rounds in a row.

One of the first ten rounds of `CaptureSaveQueueTests` had failed.
CoreVideo refused a buffer to the encoder that writes the fixture's clip, after 4 of its 17 frames and before any code of the app ran, on a Mac at a load of 33.
The fixture drops CoreVideo's code, so the reason is not known, and 5,000 of the same clips written since, 4,000 of them eight at a time, had no refusal.
The class wrote that clip before every test, and most of its tests read none.
It writes it once now, and ten new rounds passed.

## What is not proven

No iPhone ran this.
Only a real one can show:

- How soon the shutter comes back after the press, since the camera's own processing before it hands a photo over is not in any number here.
- That a clip records without dropped frames while the one before it decodes, above all on an iPhone 11.
- The Disposable's fixed exposure and flash when one photo follows another at once.
- The microphone leaving and joining between two clips recorded with no pause.
- How iOS treats a decode that is under way when the app leaves the screen, and how much time it gives the captures waiting before it stops the app. A stop loses none, which the runs above show, and a decode that iOS interrupts holds the shutter until Resume Camera.
- Heat over a full Film of captures taken with no pause.

The efficiency cores of a Mac stand in for an old iPhone and are no measurement of one.

Two limits are older than this change and stay.
A clip that does not decode keeps its Film waiting until the Film is deleted, and at the next start the recovery of other Films' captures stops at the first Film whose recovery fails.
ImageIO on a Mac decodes a photo whose picture data is overwritten or cut off, to a picture of what is left, so the complete check of a photo refuses less than its name says, before this change and after.
