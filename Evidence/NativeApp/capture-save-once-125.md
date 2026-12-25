# Capture Save Once 125

A capture is now decoded once while it saves, not three times, and every later copy of it is proved by its SHA-256.
A photo saves 2.6 to 2.9 times faster and a clip 4.6 to 11.6 times faster, and the save of a 200 s clip peaks at 39 MB of memory in place of 563 MB.
The saved file, the recovery record, the order of every flush and the Trial's receipt are as they were.

## What was slow

The same bytes were proved from nothing three times.
`CapturedMediaFiles` decoded a capture as the camera handed it over.
`CaptureCommitJournal` then hashed, decoded and hashed it again before it made the pending copy, and did the same to that copy before the Film took it.
The pending copy and the Film's copy were each written from the whole file read into memory.
Two smaller costs came on top.
`Checksum` read a file in pieces of 1 MB through `FileHandle`, which autoreleases each piece, so a clip stayed in memory whole until its hash was finished.
The check of a clip asked the decoder for 32BGRA, so every frame was converted from the format it decodes to and then thrown away.

## What changed

- The complete check runs once, in `CapturedMediaFiles`, as a capture is staged or found again after a relaunch.
  [Shutter ready 126](shutter-ready-126.md) has since moved it behind the shutter, to the start of the save.
- The saved event carries the SHA-256 of the bytes that passed, and an event without one is still checked in full by the save.
- The pending copy and the Film's copy are made by `copyItem`, which clones where the volume can and writes every byte where it cannot.
- Both checks of a clip read the decoder's own 420v frames, and both hashing loops free each piece as they go.

Development, exports and Discard use the same hashing loop and the same check of a clip.

## Which checks run, and where

| Check | Before | Now |
| --- | --- | --- |
| The picture decodes to its end | Three times: handover, before the pending copy, on the pending copy | Once, at the handover or when found after a relaunch |
| A photo file holds one whole picture | The save's own two checks | The one check |
| A clip has one picture track, at most one sound track and fits what is left of its Film | The handover and, for the tracks, the save | The one check |
| A clip's sound decodes to its end | The save's own two checks | The one check |
| The pending copy holds the checked bytes | By hash, and decoded again | By hash as it is made, and by hash again before a Trial is consumed |
| The Film's copy holds the checked bytes | Written from the bytes just hashed | By hash, before it is flushed and moved into the Film |
| A capture replaced after its check is refused | Only when its bytes no longer decoded, or changed during one of the save's own checks | Always, whatever replaced it |
| A pending copy that changed keeps the Trial unused | Yes | Yes |

Every flush stays in its place: the staged file, the pending copy, its record, the Film's copy, then the database.
The two flushes fewer in the counts below were inside the atomic writes of two whole files that are now cloned.

Three answers differ, and no capture that used to be saved is refused.
A photo file with more than one picture is refused as it is handed over and not kept, where it used to be staged and then refused by the save at every retry.
A clip whose sound cannot be read is refused at the handover, with its recording kept, as a clip with a damaged picture already was; the save used to refuse it one step later.
A pending copy that changed is refused as changed (`mediaChangedDuringVerification`), where it could also be refused as unreadable (`invalidMedia`).

## How it was measured

The benchmark builds the packages of `9ad6934` and of this change side by side in release and saves through the app's own `TrialCoordinator` into a new store each time.
Old and new take turns in one process, in a new random order each round, after one round that is not counted.
The media are made for it: a 12 megapixel photo as a JPEG (3.9 MB) and a HEIC (2.7 MB), and 1440 x 1080 clips with sound at 30 frames a second.
The Mac has an M5 Pro and 24 GB of memory, and other builds and tests were running on it.
Times run from the camera's handover to the acknowledged save.

Two rounds were timed, and other work on the computer spread the first one wider.
The times are medians with the lowest and highest run, in milliseconds, from the second round; the last two columns are how many times faster each round found the save.

| One save | Before | Now | Second round | First round |
| --- | --- | --- | --- | --- |
| JPEG, photo 1 of 27 (9 runs) | 76.1 (74.8 to 80.1) | 28.7 (28.3 to 30.1) | 2.7 | 2.7 |
| JPEG, photo 14 of 27 (9 runs) | 78.4 (75.4 to 85.3) | 29.7 (28.2 to 34.3) | 2.6 | 2.7 |
| JPEG, photo 27 of 27 (9 runs) | 78.5 (77.0 to 84.7) | 30.7 (30.2 to 31.1) | 2.6 | 2.7 |
| HEIC, photo 1 of 27 (9 runs) | 289 (269 to 366) | 100 (94 to 109) | 2.9 | 2.9 |
| HEIC, photo 14 of 27 (9 runs) | 282 (271 to 300) | 98 (93 to 110) | 2.9 | 2.7 |
| HEIC, photo 27 of 27 (9 runs) | 285 (273 to 303) | 97 (93 to 111) | 2.9 | 2.7 |
| HEVC clip, 2 s (7 runs) | 237 (234 to 241) | 36.5 (35.4 to 39.4) | 6.5 | 5.1 |
| HEVC clip, 2 s, after 99 clips (7 runs) | 244 (235 to 247) | 39.4 (38.5 to 40.6) | 6.2 | 5.3 |
| HEVC clip, 2 s, after 198 clips (7 runs) | 244 (232 to 247) | 43.7 (40.1 to 49.9) | 5.6 | 5.2 |
| HEVC clip, 10 s (7 runs) | 1,043 (1,015 to 1,069) | 134 (130 to 139) | 7.8 | 6.4 |
| HEVC clip, 10 s, after 95 clips (7 runs) | 1,047 (1,003 to 1,191) | 135 (132 to 136) | 7.8 | 5.6 |
| H.264 clip, 10 s (7 runs) | 1,065 (971 to 1,107) | 209 (205 to 229) | 5.1 | 4.6 |
| HEVC clip, 60 s (5 runs) | 7,096 (5,867 to 8,157) | 712 (710 to 730) | 10.0 | 6.2 |
| H.264 clip, 60 s (5 runs) | 7,194 (7,122 to 7,265) | 1,184 (1,150 to 1,195) | 6.1 | 5.7 |
| HEVC clip, 200 s (5 runs) | 27,319 (27,057 to 27,842) | 2,350 (2,342 to 2,359) | 11.6 | 8.6 |

The 200 s clip took 20,465 ms (20,303 to 23,296) before the change in the first round and 2,378 ms (2,322 to 3,695) after it.
The time before the change moves with the other work the video decoder has, so the lower ratio is the one to count on.

The counts do not depend on how busy the computer is.

| One save | Decoded | Hashed | Written | Flushes |
| --- | --- | --- | --- | --- |
| JPEG of 3.9 MB, before | 3 pictures | 30.8 MB | 11.6 MB | 10 |
| JPEG of 3.9 MB, now | 1 picture | 15.4 MB | 3.9 MB | 8 |
| 10 s HEVC clip of 9.1 MB, before | 900 frames, sound twice | 72.7 MB | 18.2 MB | 9 |
| 10 s HEVC clip of 9.1 MB, now | 300 frames, sound once | 36.4 MB | 0 MB | 7 |
| 200 s HEVC clip of 180 MB, before | 18,000 frames, sound twice | 1,439 MB | 360 MB | 9 |
| 200 s HEVC clip of 180 MB, now | 6,000 frames, sound once | 719 MB | 0 MB | 7 |

The highest memory of one clip save is the median of three fresh processes, each about 4.4 MB before the save.

| Clip | Before | Now |
| --- | --- | --- |
| HEVC, 2 s, 1.8 MB | 18.8 MB (18.5 to 20.0) | 13.5 MB (13.4 to 13.5) |
| HEVC, 10 s, 9.1 MB | 47.7 MB (46.3 to 52.2) | 19.7 MB (19.6 to 19.7) |
| HEVC, 60 s, 54 MB | 185.8 MB (185.0 to 211.2) | 33.9 MB (33.4 to 38.0) |
| H.264, 60 s, 100 MB | 328.7 MB (328.3 to 328.7) | 39.0 MB (38.6 to 39.2) |
| HEVC, 200 s, 180 MB | 563.4 MB (563.2 to 591.2) | 38.5 MB (36.5 to 38.6) |

A photo's save was not measured in a process of its own; in the shared one its peak was the same before and after, about 127 MB for a JPEG and 147 MB for a HEIC.

## Bad conditions

- Slow cores (`taskpolicy -c background`): a JPEG goes from 142 to 59 ms at photo 1 and from 149 to 61 ms at photo 27 (2.4 times), a HEIC from 492 to 167 ms (3.0 times), a 2 s clip from 275 to 50 ms (5.5 times), a 2 s clip after 198 others from 297 to 68 ms (4.4 times) and a 10 s clip from 1,116 to 168 ms (6.6 times).
- A volume without clones (HFS+): `copyItem` writes every byte, 11.6 MB for a JPEG as before, and the save is still 2.1 to 2.3 times faster for a JPEG, 2.7 to 2.9 times for a HEIC and 4.7 to 8.1 times for a clip.
- Eight files, four photos and four clips, each whole, empty, cut off at 60% and with its header or 256 KB of its picture lost: every answer is the one given before.
- A photo and a clip replaced between their check and their save: both refused.
- A stop at each of the save's seven steps, for a photo and a clip, on both kinds of volume: a relaunch saves the capture once and whole, and Delete Film instead leaves nothing.
- Delete Film at 20 moments of a save, for a photo and a clip: nothing left behind, before and now.

No condition measured got slower.
One step inside a save did, on the volume without clones, where the Film's copy is now read back and hashed after it is written: placing it went from 4.4 to 5.1 ms for a JPEG and from 2.4 to 4.4 ms for a 2 s clip, in saves that are 45 ms and 235 ms shorter.

## Tests

New tests, each run once against code it has to refuse:

| Test | What was broken | What the test then said |
| --- | --- | --- |
| `testASaveDecodesOnlyACaptureNobodyHasChecked` | The save decodes a checked capture again | The save failed with `invalidMedia` |
| `testACaptureReplacedAfterItsCheckIsRefused` | The pending copy is not proved by its hash | The Trial was consumed and the copy stayed |
| `testACopyLeftByAStoppedSaveIsReplaced` | The copy a stopped save left is kept | The copy failed because the file exists |
| `testAFileThatIsNotTheCheckedOneNeverBecomesACapture` | The Film's copy is not proved by its hash | The other file was saved as a capture |
| `testHashingALongClipDoesNotKeepItInMemory`, one in each package | No pool in the hashing loop | 66 and 67 MB held, where 16 MB is the limit |
| `testAPhotoFileHoldingTwoPicturesIsNeverStaged` | The one check does not count the pictures | The file was staged |
| `testAClipWhosePictureIsWholeAndSoundIsCutOffIsNotSaved` | The one check does not read the sound | The clip was saved |
| `testASavedCaptureCarriesTheHashOfItsStagedFile` | The event carries no hash | No hash where one was expected |

Five earlier tests changed.
Two in `CapturedMediaFileTests` and one in `CaptureBackendRecoveryTests` now also expect the hash of a recovered capture, and fail without it.
`ProductionProcessExitTests` hands its photo over with a hash, and fails when that hash is wrong.
`testCorruptPreparedMediaFailsClosedAndRemainsForInspection` expects the refusal by hash, and fails when the pending copy is not proved, since the Trial is then consumed.
The other edits to `CapturedMediaFileTests` only name the event's new value in a pattern.

On a Mac: `FilmPersistence` 45 tests, `NativeAdapters` 90, `FilmRuntime` 90, with Development, exports and Discard among them, and the probes `TrialCommitStudy` 17 and `DevelopmentProcessExit` 3.
On an iOS 27.2 simulator: the export and privacy harness, the receipt scenarios, and the app's hosted tests without its two StoreKit suites, 190 of them.
All pass, and each new or edited test passed ten times in a row.

## What is not proven

No iPhone took part.
The slow cores are a Mac's efficiency cores, a stand-in for an old iPhone and not a measurement of one.
The gain from reading 420v frames is in the video decoder, and an iPhone's differs from a Mac's.
The simulator has no camera, so a clip that AVFoundation recorded on an iPhone has not been cloned here.
Process exits stand in for a stop; no power was cut.
A JPEG cut off after 60% of its bytes was accepted before this change and still is, since ImageIO reports it as complete.
