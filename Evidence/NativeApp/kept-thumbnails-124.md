# Kept Thumbnails for Prints 124

The Film screen and the Journal now read each print's thumbnail from a file, instead of making the whole print again on every visit.

## What was slow

- `RevealedPhoto` asked `FilmProcessor.photo` for the whole print and then reduced it to 600 pixels.
- A print with a saved edit is made by Core Image from its 12-megapixel master, one print at a time, and nothing of it was kept.
- So a Film's grid of 27 made 27 whole prints on every visit, and made all of them again after a Save of one edit in the Darkroom.
- An unedited print needs no Core Image, but its whole master, about 3.5 MB, was read and decoded for each thumbnail.

## The change

- `FilmProcessor.thumbnail` reads the kept file, or makes the thumbnail from the whole print as before and writes the file after the picture is shown.
- The file is `Thumbnails/<Film>/<print number>/<edition>-<hash of the saved edit>.jpg` under the store's folder.
  Another edit has another name, so an earlier edit's file can never show.
  The edition is `FilmRepository.thumbnailEdition`, raised when a thumbnail made by an earlier version should no longer show.
- The store names the file only after the checks it makes for the whole print: the Film exists, the print is revealed and not discarded, its saved edit is valid for its Camera, and its master is on disk.
  A sealed, discarded or deleted print throws the same error as before, and no file is read.
- The file is written inside a store transaction that makes those checks again, so a thumbnail still being made when its print is discarded, deleted or edited is not kept.
- Discard, Delete Film and the retirement of an event's picture add the thumbnail to the removals the store owes, in the transaction that removes the print.
  A stop between the two is settled at the next launch, as it is for the master.
- A Save removes the earlier edit's file.
  The new edit's name already keeps the old one from showing, so a stop there leaves at most one unread file, which goes when the print's next thumbnail is written or with the print.
- Recovery removes every thumbnail whose print has no master in the store.
- Nothing writes a master, a finished print, an export or a saved edit differently.

### Under the store's folder, not in Caches

- The store owes and settles removals by paths inside its own folder, so a thumbnail there leaves by the same mechanism as its master.
- iOS may empty Caches at any time, but never because a print was discarded, so Caches would not have helped the removal.
- The folder has the protection iOS gives the store's other files, since the app sets no other for any of them.
- The folder is left out of the device backup, as `Temporary` is, because a thumbnail can be made again.
  `Media` is in the backup, and stays there.
- The price is that iOS cannot reclaim the space, about 10.9 MB for 27 Disposable prints beside about 95 MB of masters.

### The format

Each format was compared with the thumbnail shown until now, over eight full-size prints each of the Disposable, the 6×6 and the Instant.
"Over 2.3" is the share of pixels whose CIE76 color difference is above 2.3, about where a careful eye begins to see one.

| Disposable, 600 pixels | Size | Write | Signal to noise | Largest step of 255 | Mean difference | Over 2.3 |
| --- | --- | --- | --- | --- | --- | --- |
| JPEG, quality 1 (chosen) | 403 KB | 3.2 ms | 48.1 dB | 7 | 0.49 | 0.001% |
| JPEG, quality 0.94 | 139 KB | 1.3 ms | 39.3 dB | 35 | 1.86 | 28.1% |
| HEIC, quality 0.97 | 202 KB | 18.5 ms | 41.4 dB | 27 | 1.54 | 16.9% |
| PNG | 481 KB | 9.4 ms | exact | 0 | 0 | 0 |

- The 6×6 gave 439 KB, 48.8 dB and 0.001%, and the Instant 253 KB, 50.0 dB and 0.036%.
- PNG is exact, but costs three times the writing for a difference nobody can see.
- A JPEG at quality 0.99 is no closer than at 0.94: 147 KB, 39.7 dB and 27.0% of a Disposable print's pixels over 2.3.
  Up to there ImageIO stores a thumbnail's colors at half its resolution, and at quality 1 it stores them in full.

### A file cut short

- ImageIO's thumbnail call reports success for a JPEG cut to half.
- `PrintThumbnail.read` therefore reads a file only when it ends with the JPEG's own end mark, and otherwise the thumbnail is made and written again.

## How it was measured

On an Apple silicon Mac shared with other work, a release build of a small program called the shipping packages at commit 9ad6934 and at the change, in turn.
Before, it did what `RevealedPhoto` did: the whole print, then the 600-pixel picture.
A simple edit is exposure, contrast and filtration, and a heavy one adds a crop, straightening, saturation and a vignette.
Each number is the median, with the lowest and highest in brackets, of five runs, or three where marked.

| A Film of 27 Disposable prints, its last thumbnail | Before | After | |
| --- | --- | --- | --- |
| Simple edits | 651 ms (646-656) | 11.9 ms (11.4-12.4) | 55 times |
| Heavy edits | 3,439 ms (3,325-3,447) | 11.7 ms (11.4-11.9) | 294 times |
| No edits | 46.5 ms (45.5-47.1) | 11.0 ms (10.9-11.4) | 4.2 times |
| Simple edits, after a Save of one of them | 664 ms (653-674) | 66.7 ms (56.9-69.9) | 10 times |
| Simple edits, slow cores, 3 runs | 1,411 ms (1,390-1,446) | 72.3 ms (63.8-77.6) | 20 times |

Counts and work do not depend on the machine's load:

| The same grid | Whole prints made | Instructions | Peak memory |
| --- | --- | --- | --- |
| Simple edits | 27, now 0 | 9,855 million, now 1,001 million | 153 MB, now 57 MB |
| Heavy edits | 27, now 0 | 49,395 million, now 988 million | 547 MB, now 58 MB |
| No edits | 27 masters read, now 0 | 6,437 million, now 924 million | 173 MB, now 59 MB |
| After a Save of one edit | 27, now 1 | 9,861 million, now 1,306 million | 153 MB, now 148 MB |

The first print of each of 500 edited Films, asked for at once, took 11,598 ms (11,579-11,702, 3 runs) before and 161 ms (161-166) after, 72 times less.
The Journal asks only for those near the screen, so there the gain is that of a few pictures at a time.

### In the app

Release builds of the app at commit 9ad6934 and at the change, each with the same time marks added, ran in turn on one iPhone 17 simulator with iOS 27.2 on the same Mac.
Times are in milliseconds from the tap to the last picture of the screen, medians of five runs, or three where marked.
The first of the five rounds ran while the simulator was still starting and the Mac was busy.

| Step | Before | After |
| --- | --- | --- |
| A Film of 27 simple edits opened | 1,932 (1,821-2,707) | 117 (115-138) |
| The same Film opened again | 1,913 (1,733-2,472) | 55 (50-77) |
| A Film of 27 heavy edits opened | 4,780 (4,580-4,997) | 118 (103-144) |
| The same Film opened again | 4,734 (4,405-4,840) | 67 (55-70) |
| A Film of 27 with no edits opened | 208 (192-237) | 126 (101-135) |
| The grid after a Darkroom Save, simple edits | 1,897 (1,817-1,963) | 280 (275-328) |
| The grid after a Darkroom Save, heavy edits | 4,838 (4,532-5,148) | 574 (529-723) |
| 500 edited Films, the Journal's circles in sight, 3 runs | 32,270 (31,184-32,445) | 174 (169-199) |
| 500 edited Films, back from a Film, 3 runs | 32,698 (32,191-33,024) | 91 (87-93) |
| Slow cores, a Film of 27 simple edits opened, 3 runs | 5,184 (3,914-5,519) | 436 (313-446) |
| Slow cores, the same Film opened again, 3 runs | 5,130 (3,374-5,265) | 224 (141-254) |

- Opening an edited Film makes 27 whole prints before and none after, and the Darkroom Save makes 29 before and 3 after.
- Peak memory while the Film of heavy edits opened fell from 383 MB (383-389) to 74 MB (70-76).
- Most of the Journal's gain comes from loading only the pictures near the screen (journal-pictures-near-123.md).
  With that alone its circles took 944 ms (871-954), and the kept thumbnails take the rest away.
- The fling through 500 Films of journal-pictures-near-123.md is compared with that change alone, three runs each.
  It no longer ends on empty circles when the Films are edited: 678 ms (639-788) became 0.
  Its processor time fell from 14,685 to 3,794 ms with no edits and rose from 3,853 to 4,386 ms with simple ones, most likely because pictures passed on the way used to be skipped while they waited and are now read at once.
  Its longest frame was 50 ms (50-52) against 41 (38-49) on the way down with simple edits, and no longer on the way back.

Screenshots taken 0.4 seconds after the tap show 27 spinners before and the pictures after.
Once both grids are still, the two screens differ below the status bar by at most 5 of 255 levels with simple edits, 7 with heavy ones and 5 with none, and by about half a level on average.

## Bad conditions

- **Nothing kept yet.**
  The first visit costs what every visit did, plus the files: 674 ms (673-677) against 651 with simple edits, 3,405 (3,340-3,462) against 3,439 with heavy ones, and 57.7 (56.8-59.7) against 46.5 with none.
  Processor time for the first grid of simple edits rose from 961 to 1,298 ms, once for each print and edit.
  In the app the first opening of the Film was no slower: 1,670 ms (1,651-1,700) against 1,710 (1,696-1,760) with simple edits, 4,249 (4,240-4,644) against 4,780 with heavy ones, and 186 (171-214) against 208 with none.
  Its peak memory rose from 83 to 127 MB with simple edits and from 383 to 408 MB with heavy ones, while the files were written, and fell from 212 to 164 MB with none.
- **Save.**
  A Save took 42.8 ms (28.8-47.2) against 36.5 (28.9-46.8), within the spread of both, and an earlier ten runs of each gave 32.7 against 37.4.
- **Two screens asking for the same thumbnails, nothing kept.**
  Both show the same pictures, the last after 716 ms (713-724) against 694 (690-699), and one file is kept for each print.
- **The iPhone nearly full.**
  No thumbnail is written while the app warns of low storage, under 2,000,000,000 bytes free, so what is left goes to captures and Development.
  On a volume with 59 MB free the grid showed all 27 prints in 688 and 649 ms, against 689 and 646 before, and wrote nothing.
  A thumbnail that cannot be written for any other reason is still shown.
- **A stop between a Discard and the thumbnail's removal.**
  The process was killed at that point, which left 27 files for 26 prints, and the next launch's recovery left 26.
- **Launch.**
  Recovery on a store of 500 Films took 243 ms (238-244) against 230 (229-256) with one thumbnail each, and 281 (262-298) against 245 (217-247) with one for each of 9,750 prints.
- **Slow cores.**
  The Mac's background policy stands in for an old iPhone's slow cores and is not a measurement of one; its numbers are in the table above.

## The first print opened after the grid

The first edited print a person opened took longer once its grid came from files.
The first Core Image print of a process also starts Core Image, about 40 ms on the Mac and 200 ms in the simulator, and until now the grid had paid that before anyone opened a print.
`FilmProcessor.thumbnail` now makes one small print from the first kept thumbnail it reads, out of the way, whose only use is that start.

| First edited print opened after the grid | Mac, simple | App, simple | App, heavy |
| --- | --- | --- | --- |
| Before | 88 ms (79-103) | 205 ms (193-238) | 283 ms (253-296) |
| Kept thumbnails alone | 137 ms (124-236) | 404 ms (384-421) | 529 ms (476-566) |
| Kept thumbnails and that small print (shipped) | 97 ms (89-109) | 207 ms (195-240) | 294 ms (271-370) |

- The Mac's last rounds gave 115 ms (105-116) against 105 (77-107), so about 10 ms of the cost may remain, for the first print of a launch only.
- A person who opens a print before the small one is made waits for the rest of that start.
- The second print opened took 81 ms on the Mac both before and after.

## Tests

Each was run once against code it must reject and failed there, then ten rounds in a row with no retry.

- `KeptThumbnailTests` (FilmPersistence) holds the removals: Discard, Delete Film, a retired event picture, a Save, a stop before the removal, and recovery's sweep, which must leave every other thumbnail.
  It also holds that a sealed print has no file, that a thumbnail made before a Discard, a deletion or an edit is not kept, that a removal that fails does not fail a Save, and that the folder is out of the backup.
- `PrintThumbnailTests` (FilmRuntime) counts that a later visit reads the file and no master.
  It also holds that the kept picture looks like the print's own, that a damaged file is made again, that a full or unwritable store still shows the picture, and that a saved edit, a Discard and a deletion show at once.
- `testTheJournalReadsOnlyThePrintsNearTheScreenAndLetsTheRestGo` now holds that scrolling back reads the thumbnails and no master.

The packages' own suites (FilmPersistence 53 tests, FilmRuntime 97) and the two probes that depend on them passed, and so did the app's 192 hosted tests without the two StoreKit suites, the Journal's 9 screen tests and the 58 workflow tests of the harness.

## Not proven

- No iPhone was used, so its times, and how iOS protects the folder on a locked iPhone, are not known.
- The small print that starts Core Image is held by the measurement above and by no test.
- The pictures measured are synthetic, with a photograph's size and detail but not its subjects.
