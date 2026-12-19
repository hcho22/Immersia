# ui-text Margin 097

The ui-text part of Native validation, which runs `ContentSizeTests` alone, came within 9 minutes of its 110-minute limit on CI.
This record names where the part's time went, what grew, what changed and what is still not shown.
Every CI number is read from GitHub's job times, the jobs' logs and the activity logs in the result bundles the part keeps.
GitHub's Macs here are Apple silicon virtual machines with 3 CPUs and 7 GB (record 075).

## How long the part took

The part's successful runs took 59 to 64 minutes at the end of October, 56 to 81 in November (one took 91) and 69 to 84 from 2026-12-01 to 2026-12-04.
From 2026-12-14 they took 70 to 101 minutes, 86 at the median of 32 runs.
The two runs of 100 and 101 minutes that record 092 lists, 49567330338 and 49675039389, each held a screen test that failed and passed when `Scripts/screen-tests.sh` ran it again (the dropped-touch record): the failed test and the rerun took about 5 minutes of each.
Without them those runs took about 96 minutes, which is still the slowest read.

## Where the time went

The part checks out the repository (about 1 minute), boots its simulator through `Scripts/quiet-simulator.sh` (3.4 to 4 minutes), builds the app and its screen tests (4.5 to 5 minutes), warms the simulator up (`SimulatorWarmUp`, about 2.3 minutes) and runs 110 tests.
The 110 tests took 60 to 79 minutes of it in the three runs below that have them all.

| Group of 12 tests, one per text size | 1d27240 (2026-11-22) | 097a276 (2026-12-04) | 81a1304 (2026-12-18) | 3b194de (2026-12-19) | 0895bb5 (2026-12-15) |
| --- | --- | --- | --- | --- | --- |
| Landscape Settings, bottom half | 13.0 min | 16.7 | 13.0 | 16.4 | 16.5 |
| Introduction | | | 10.4 | 12.9 | 14.1 |
| Film Stock Load screens | 9.5 | 11.7 | 8.4 | 9.1 | 12.3 |
| Landscape Settings, top half | 6.5 | 7.7 | 5.5 | 8.2 | 7.4 |
| Low-storage warning | 4.8 | 6.2 | 4.1 | 6.2 | 5.6 |
| 16mm Load screen | 4.7 | 5.4 | 4.1 | 5.2 | 5.3 |
| Super 8 Load screen, both groups and the three split tests | 11.5 | 12.9 | 9.7 | 12.1 | 12.6 |
| Journal and catalog | 3.5 | 4.5 | 4.6 | 4.5 | 5.0 |
| All 110 tests (98 before the introduction's) | 53.5 | 65.1 | 59.6 | 74.7 | 78.6 |
| The job | 64.2 | 79.1 | 71.8 | 89.4 | 101.1 |

What grew is the introduction's 12 tests, added on 2026-12-14 (PRD 2.1 FR-02): 10 to 14 minutes a run.
The other groups take what they took before it, give or take a runner's speed.

Read operation by operation, run 0895bb5's tests spent 14.0 minutes in 122 launches (at the median 2.6 s of each setting up XCTest's automation session and 2.6 s waiting for the app to go idle), 18.2 in 429 held drags, 25.6 in element queries with the screenshots, ink scans and Vision reads between them, 10.8 in waits and 6.4 in taps.
About 11 to 14 minutes a run went to waits that waited for nothing:

| Wait | Calls a run | 81a1304 | 0895bb5 |
| --- | --- | --- | --- |
| A Load screen's bar, then a fixed second's sleep, after each push from the catalog | 74 | 2.6 min | 2.8 min |
| The bottom half of Settings asking 16 times whether each of its three rows is whole, when it already was (a `for` loop's `where` clause asks on every pass, record 064) | 36 rows | 3.3 min | 4.7 min |
| The top half of Settings visiting the Disposable Load screen for the Trial status, which only the bottom half shows | 12 | 2.1 min | 2.8 min |
| Start a Film after each launch, with `waitForExistence`, which returns no sooner than about a second (record 073) | 86 | 1.6 min | 1.8 min |
| Settings' bar after the turn to landscape, with `waitForExistence` | 24 | 0.9 min | 0.9 min |
| The catalog's bar again after `openCameraCatalog` had waited for it, and once more at the introduction's end | 24 | 0.6 min | 0.6 min |

The Vision reads and the ink scan are the test's own work: the scan reads every pixel of an element's area through array subscripts, which test code, built unoptimized, checks one by one.

## What changed

`ContentSizeTests` alone changed; no product code, no shared test helper and no measurement did.

- A push from the catalog ends when Choose has left the accessibility tree, which happens only once the push is over (record 055), so `openLoadScreen` asks for that instead of sleeping a second after the bar shows.
- Each loop that waits for a row now stops asking once the row is there.
- Only the bottom half of landscape Settings visits a Load screen for the Trial status first: the Trial error it waits for is in the Films section, below every row of the top half.
- Start a Film, Settings' bar and the catalog's bar are asked with `exists(within:)`, and the turn to landscape and the Trial status are asked once before an expectation is set for them, where each next step is a tap, a wait that follows anyway, or a read after the push or turn has ended.
- `inkExtent` reads the pixels through buffer pointers in `while` loops; unoptimized, the same answer took a third of the time (0.012 s against 0.036 s for a 1050 by 180 pixel area, 0.057 s against 0.185 s for 2000 by 1000, on an Apple M5 Pro).

The drags, the poses, the Vision reads and every measurement are as before.

## Before and after on one Mac

Both runs used one new iPhone 17 Pro simulator on iOS 27.2 with Xcode 27.3 on an Apple M5 Pro, light appearance, booted at the start of each run by `Scripts/validate-local.sh` with `IMMERSIA_VALIDATE_PART=ui-text`.
CI uses Xcode 26.5 and iOS 26.5, which this Mac does not have, so these runs compare the two versions of the tests and do not stand for CI's times.

| Group | Before | After | Longest test before | After |
| --- | --- | --- | --- | --- |
| Landscape Settings, bottom half | 8.6 min | 6.7 | 63 s | 54 |
| Super 8 Load screen, both groups and the three split tests | 8.5 | 7.1 | 36 | 33 |
| Introduction | 6.4 | 6.2 | 45 | 43 |
| Film Stock Load screens | 5.5 | 4.4 | 48 | 43 |
| Landscape Settings, top half | 5.0 | 2.5 | 34 | 19 |
| Low-storage warning | 3.6 | 3.0 | 30 | 26 |
| 16mm Load screen | 3.6 | 3.0 | 30 | 27 |
| Journal and catalog | 3.1 | 2.8 | 20 | 18 |
| All 110 tests | 44.2 | 35.7 | | |

Both runs passed all 110 tests.
Every one of the 768 measurements the tests record (text height in pixels and frame size, per element and size) is the same in both runs; 11 of them differ only in where the catalog's navigation bar ends, 132 points against 131.99999999999997.
So the new ink scan gives the same answers, and the measurements were taken where the screens rest.
In the run after, none of the 74 pushes waited for Choose to leave the tree: each time it had already gone when the bar was found.
The run after has no wait left for Start a Film, a Load screen's bar, Settings' bar, the turn to landscape or the Trial status; the catalog's bar is still waited for by `openCameraCatalog`, Back (`goBack`) and the title checks, which read the screen at once.

With the look lines of the 6×6 and the 16mm Load screens clipped to 10 points (a change to the app made for this check and then undone), the Film Stock and 16mm tests at L and XL failed: "6×6 Color look XL light text is not clipped at the top" and "16mm Look text grows from L (29 px) to XL (30 px)", among others.
So the tests still find clipped text on a screen reached through `openLoadScreen`.

Ten tests that take every changed path (each half of landscape Settings at AccessibilityXXXL and the top half at XS, Film Stock at AccessibilityXXXL, the low-storage warning at M, Super 8 at XS and its title at AccessibilityXXXL, 16mm at AccessibilityL, the Journal and catalog at XXL and the introduction at L) then ran ten times in a row with `-test-iterations 10` and no retries: 100 of 100 passed.

## On CI

On the pull request's run 50462110573 every part passed, and ui-text took 70.7 minutes: 2.6 to boot the simulator, 5.6 to build, 3.3 to warm the simulator up and 57.5 for the 110 tests, none of them rerun.
Main's run 81a1304, with the tests as they were, took 71.8 minutes, 59.6 of them in the tests.
The runner of the change was the slower one: a launch took 5.7 s against 4.6 s, and the groups the change hardly touches took longer.

| Group | 81a1304 (before) | 610e698 (after) | Longest test before | After |
| --- | --- | --- | --- | --- |
| Landscape Settings, bottom half | 13.0 min | 12.1 | 104 s | 94 |
| Introduction | 10.4 | 12.5 | 76 | 82 |
| Film Stock Load screens | 8.4 | 8.4 | 82 | 75 |
| Landscape Settings, top half | 5.5 | 3.5 | 39 | 30 |
| Low-storage warning | 4.1 | 3.6 | 36 | 32 |
| 16mm Load screen | 4.1 | 3.7 | 39 | 40 |
| Super 8 Load screen, both groups and the three split tests | 9.7 | 8.5 | 42 | 39 |
| Journal and catalog | 4.6 | 5.2 | 28 | 33 |
| All 110 tests | 59.6 | 57.5 | | |
| The job | 71.8 | 70.7 | | |

Read operation by operation, the tests waited for an element to come or go for 4.1 minutes against 10.3, while their launches took 11.5 minutes against 9.4 and their drags 15.2 against 14.5.
The introduction, which changed only in its last wait, took 1.2 times as long as before, and the launches 1.22 times, so on this runner the tests as they were would have taken about 69 to 72 minutes: the change saved about 11 to 14 of them.

The slowest run read, 0895bb5, took about 96 minutes without its rerun.
Less the 11 to 14 minutes the waits above took in that run, the part would take about 82 to 85 minutes on that runner, 25 to 28 under the limit, and about 5 minutes more when a screen test is rerun.
That is about twice the margin that run had, and short of the 30 minutes record 092 asked of the packages part.
What is left is launches, held drags, Vision's reads and the shared helpers' waits (Not shown, below).

## Not shown

- What the change saves on a runner as slow as the slowest read is projected from that run's own waits and this change's one CI run; a runner slower than the slowest read can still come.
- The tests still spend most of their time in launches (about 5 s each on CI, half of it XCTest's automation session and half the app going idle), held drags at the slow velocity, and Vision's reads of the introduction; none of that changed.
- The shared helpers' own waits, `openCameraCatalog` and `goBack`, are unchanged: their next steps read the screen at once, and the ui-flows part calls them too.
