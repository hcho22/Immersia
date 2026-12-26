# Journal Store Reads at Launch and Refresh 122

Opening the app and every refresh of the Journal read each Film from the store several times over, and a launch also looked up every media file before the Journal could draw.
With 500 Films that held the Journal back for 546 ms on a Mac, and one refresh took 239 ms.
A Film is now decoded only when its stored record changed, only Films with a staging folder are asked for an unfinished save, and the walk for leftover media runs behind the Journal.
The same launch now takes 35 ms and the same refresh 2.4 ms.
In the app on a simulator, a whole launch with 500 Films went from 3.1 s to 2.0 s, and one with 50 Films from 1.5 s to 1.4 s.

## What was slow

A refresh runs after nearly every action and on every return to the app.

- Each refresh listed every Film twice on the main thread and once more on the Trial owner.
  Each of those three passes decoded a Film's whole record twice, the second time only to learn that it exists: six decodes a Film.
- Each pass also listed two staging folders for every Film, to find an unfinished save that almost never exists.
- A launch decoded every Film seven times before the Journal could draw.
- A launch also asked the file system for the attributes of every file in Media, to find what a stop between a file's move and its record leaves.
  That too almost never exists.

## What changed

- `FilmRepository` keeps each Film it decoded beside the stored bytes it came from.
  Every read still takes the stored bytes and compares all of them, so a change by any connection is always seen.
  The list keeps the store's own order.
- `FilmRepository.filmsWithStaging` lists the Staging folder once.
  The Journal and the Trial owner ask only those Films for an unfinished save.
- `FilmRepository.recover` ends by removing the empty staging folders of finished Films, which take no more saves.
  It uses `rmdir`, which refuses a folder that holds anything.
- `FilmRepository.removeLeftoverMedia` is the walk that was the last step of `recover`.
  It goes by names and holds no lock.
  What it finds is looked up again inside a write transaction before it is removed.
- `JournalModel` sets its Films only when they differ, and starts that walk once the Journal has drawn.

## What still holds, and where

| Check | Before | Now |
| --- | --- | --- |
| Owed deletions finish before the Journal draws | `recover`, first step | The same |
| Scratch files of an interrupted write or render go | `recover` | The same |
| An unfinished save is finished before the Journal draws | `TrialCoordinator.recoverSavedCaptures`, every Film | The same, every Film with a staging folder |
| Another connection's write is seen | Every read decodes the stored bytes | Every read compares the stored bytes |
| A staging folder that cannot be read is reported | `hasPendingCapture` for every Film | `filmsWithStaging` for the Staging folder, `hasPendingCapture` for each Film's own |
| A media file no Film names is removed | `recover`, inside one write transaction, before the Journal draws | `removeLeftoverMedia`, behind the Journal, after a second look inside a write transaction |
| A Media folder that cannot be read is reported | `recover` throws, and the Journal does not open at all | `removeLeftoverMedia` throws, and the open Journal shows an alert |

Every writer of Media moves its file and records it inside one write transaction, so the second look can never take a file just moved into place for a leftover.
No Developed Treatment, print, export, stored record or table changes, and an earlier build reads the store as before.

Four things differ for a person or a builder.

- A leftover media file goes a moment after the Journal draws, not before.
- The walk runs on the Trial owner, so a capture's commit or a new Film in the first moments after a launch can wait for the rest of it: 74 ms at 500 Films, 264 ms at 2,000.
  Before, everything waited for a walk that took three to four times as long.
  A save on another connection does not wait: 0.20 ms beside the walk, 0.29 ms alone.
- One Media folder that cannot be read no longer keeps the whole Journal closed.
  In the Group Films' own Journal the same failure is recorded where no screen shows it; before, it left Group Films unavailable without a word.
- A launch no longer makes a staging folder for every Film.
  A camera makes its own when it opens.

## How it was measured

The benchmark builds the packages of commit `9ad6934` and of this change into one optimized program, side by side, and lets them take turns over copies of one Journal.
It repeats the store's work of `JournalModel` and `JournalLauncher` in their order and on the same threads.
Each side got one added line, a count of Films decoded.
The Journals are synthetic, in the store's own schema: of every ten Films four Disposables, two Instants, two 6×6, one Super 8 and one 16mm, all finished but the newest three, each with the empty staging folder its first save leaves.
500 Films hold 12,158 captures and 18,504 media files.
The Mac was shared with other work, with a load average of 3 to 4, and up to 41 for the cold store, so the ratios say more than the milliseconds.
Numbers are medians in milliseconds with the lowest and highest in brackets, of nine runs, or five at 2,000 Films, with slow cores and with a cold store.

### Launch, until the Journal can draw

| Films | Before | After | Ratio | Main thread, whole launch | Films decoded, whole launch |
| --- | --- | --- | --- | --- | --- |
| 0 | 0.75 [0.70-0.97] | 0.77 [0.70-0.92] | 1.0x | 0.73 to 0.75 | 0 and 0 |
| 50 | 55.4 [50.8-61.4] | 5.12 [4.67-5.57] | 10.8x | 48.4 to 4.79 | 550 to 53 |
| 500 | 546 [538-639] | 34.5 [34.3-37.0] | 15.8x | 493 to 34.6 | 5,500 to 503 |
| 2,000 | 2,244 [2,182-2,285] | 123 [120-127] | 18.3x | 1,960 to 125 | 22,000 to 2,003 |

What is left is one decode a Film.
The walk behind the Journal then takes 5.87 ms at 50 Films, 73.6 at 500 and 264 at 2,000, off the main thread.
The first launch after the update also removes the empty staging folders earlier launches made: 16.5 ms once at 50 Films, 136 at 500 and 514 at 2,000, each still under the launch before.

### Refresh

| Films | What changed | Whole refresh before | After | Ratio | One of its two lists on the main thread | Films decoded | Statements |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 50 | Nothing | 23.5 [22.2-33.9] | 0.66 [0.57-1.79] | 35.6x | 8.27 to 0.26 | 300 to 0 | 154 to 21 |
| 50 | One Film | 23.4 [22.0-43.4] | 0.84 [0.72-1.99] | 27.8x | 8.03 to 0.49 | 300 to 1 | 154 to 22 |
| 500 | Nothing | 237 [220-256] | 1.56 [1.49-1.87] | 151x | 82.0 to 0.91 | 3,000 to 0 | 1,504 to 21 |
| 500 | One Film | 239 [225-241] | 2.41 [2.26-2.77] | 99.0x | 82.8 to 1.85 | 3,000 to 1 | 1,504 to 22 |
| 2,000 | Nothing | 963 [952-994] | 5.39 [5.28-6.04] | 179x | 348 to 2.98 | 12,000 to 0 | 6,004 to 21 |
| 2,000 | One Film | 969 [959-1,004] | 9.01 [8.89-10.8] | 108x | 326 to 6.87 | 12,000 to 1 | 6,004 to 22 |

The one Film was changed by another connection between two refreshes, and every run checked that the refresh showed the change.

### Bad conditions

| Condition | Launch before and after | Refresh with one Film changed, before and after |
| --- | --- | --- |
| Slow cores, 50 Films | 450 [183-515] to 20.1 [11.3-25.1], 22.4x | 106 [91.2-337] to 3.70 [2.49-14.0], 28.5x |
| Slow cores, 500 Films | 3,127 [2,657-3,444] to 144 [139-429], 21.7x | 1,407 [1,255-1,532] to 11.4 [8.56-11.9], 124x |
| Trial started and unused, 50 Films | 52.1 [51.0-63.2] to 4.85 [4.54-5.25], 10.7x | 24.6 [24.3-27.3] to 0.83 [0.81-1.10], 29.7x |
| Trial started and unused, 500 Films | 530 [519-562] to 32.0 [30.1-33.1], 16.6x | 259 [249-275] to 3.28 [3.14-5.03], 79.0x |
| Cold store, 50 Films | 149 [124-180] to 22.0 [19.8-27.5], 6.7x | Not measured |
| Cold store, 500 Films | 1,346 [946-1,783] to 102 [81.9-125], 13.2x | Not measured |

Slow cores are the Mac's efficiency cores (`taskpolicy -c background`).
There the walk behind the Journal took 367 ms at 500 Films.
A cold store is a disk image detached and attached again before each launch, with a new process each time.
It is the one condition with a gain under ten times, at 50 Films, since reading the file system's own records for the first time is what is left.
The walk behind the Journal then took 36.4 ms at 50 Films and 301 at 500.

Memory did not grow, although each connection now keeps its decoded Films: a launch and a refresh took 4.8 MB against 5.7 at 50 Films and 10.2 against 16.8 at 500, three fresh processes each.

One launch over a Journal in every bad state at once gave the same Films in the same order, the same finished save, the same Trial state and the same files on both sides.
It held an unfinished save on the Trial's own Film, a save record without its picture, unnamed files in three places in Media, scratch files, a deletion still owed, three Films as an older build stored them, and a rename and a deletion by another connection between two refreshes.

### In the app

Two Release builds of the app, one of each version, with the same time marks added and never committed, launched in turns on an iPhone 17 Pro simulator with iOS 27.2.
Medians of seven launches each, a new process every time, in milliseconds.

| Films | Step | Before | After | Ratio |
| --- | --- | --- | --- | --- |
| 50 | From opening the store to the Journal handed to its view | 124 [122-137] | 26.1 [25.3-40.9] | 4.7x |
| 50 | `JournalModel.init`, on the main thread | 91.3 [90.6-96.0] | 12.8 [12.5-14.8] | 7.1x |
| 50 | From the process starting to the Journal's first frame | 1,512 [1,494-1,519] | 1,419 [1,378-1,432] | 1.1x |
| 500 | From opening the store to the Journal handed to its view | 1,146 [1,106-1,346] | 72.9 [60.5-76.8] | 15.7x |
| 500 | `JournalModel.init`, on the main thread | 868 [828-1,071] | 56.6 [43.0-59.7] | 15.3x |
| 500 | From the process starting to the Journal's first frame | 3,083 [2,995-3,293] | 2,047 [1,996-2,314] | 1.5x |

So a person with 50 Films waits about 0.1 s less for the Journal and one with 500 Films about 1 s less.
The app takes about 1.1 s to start before it opens the store, and at 500 Films the Journal's first drawing takes most of the second that is left; this change touches neither.
At 50 Films the store's part gains less than on the Mac, since what the app does beside the store's reads is most of the 26 ms left.
The walk behind the Journal took 22.5 ms at 50 Films and 150 at 500, once 798.
The first launch after the update took 40.2 ms from opening the store at 50 Films, against 145 for the same first launch before the change, and 184 against 1,257 at 500.
The Journal's screenshots of the two builds are the same file, byte for byte, at both sizes.

## What the tests hold

`JournalStoreReadTests` (`FilmPersistence`):

- An unchanged Film is not decoded again, another connection's rename and deletion show at the next read, and a deleted Film's decoded copy goes.
- Films loaded at one instant keep the store's order.
- A launch removes the empty staging folder of a finished Film only, never one with a save in it or one a camera may still write to.
- A staging folder that cannot be read is still an error at each of its three levels.
- A save in the middle of the walk keeps its file and does not wait.

`CaptureRecoveryIntegrationTests` (`FilmRuntime`) holds that a launch finishes the save left and looks into no other Film.
`JournalIntegrationTests` (the app) holds that a leftover goes behind the Journal with every saved capture kept, that a Media folder that cannot be read is reported over an open Journal, and that a staging folder that cannot be read holds every Film and alerts.
`PrivacyRecoveryTests` and `FilmPersistenceTests` now ask `removeLeftoverMedia` for what `recover` did.
Each of these tests was seen to fail with its rule broken, then passed ten rounds in a row.
The store's 48 tests, the runtime's 88, the app's 193 hosted tests without the two suites that need iOS 26.2, and seven screen tests of the workflow harness (finish early, develop, discard, delete, reopen) passed.

## What is not shown

- No iPhone was measured.
  Slow cores on a Mac stand in for an old iPhone and are no measurement of one.
- A save during the walk was timed for another connection, not for the Trial owner, whose wait is the walk's own length.
- The Group Films' second Journal takes the same path and was not timed apart.
- A decoded copy of a deleted Film, its title and dates but no picture, can stay in the memory of a connection that does not list Films until the app ends.
  The Journal's own goes at its next refresh.
