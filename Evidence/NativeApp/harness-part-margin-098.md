# Harness Part Margin 098

The harness part of Native validation, which runs the `PopulatedJournalHarness` screen tests alone, came within 11 minutes of its 110-minute limit on CI.
This record names where the part's time went, what changed and what is still not shown.
Every CI number is read from GitHub's job times, the jobs' logs and the activity logs in the result bundles the part keeps.
GitHub's Macs here are Apple silicon virtual machines with 3 CPUs and 7 GB (record 075).

## How long the part took

From 2026-12-16 to 2026-12-19 the part's 29 successful runs took 71.7 to 99.0 minutes, 85.4 at the median.
The three slowest were pull request runs of 2026-12-16 and 2026-12-17: 49817983134 (99.0 minutes), 49659948916 (98.9) and the second attempt of 49946199647 (98.5).
Main's run 50506276836 took 85.4 minutes.

The first attempt of 49946199647 failed: `testDarkroomBandTextAtAccessibilityExtraExtraLarge` ran past its 3-minute allowance.
Its activity log holds 684 activities in those 180 seconds and no wait that ran out and no stall of the kinds records 069 and 073 describe: the test was asking the app one question after another until the time ran out.
The other band text tests of that run took 75.6 to 147.4 seconds.
Neither rerun record excuses such a failure, so it fails the part.

## Where the time went

The part checks out the repository, boots its simulator through `Scripts/quiet-simulator.sh` (2.5 to 3.5 minutes), builds the harness and its tests (4.5 to 6.5 minutes), and runs 80 tests behind `SimulatorWarmUp`.
In the fastest run read, 50462110573, the tests and the warm-up took 63.2 of its 71.7 minutes; in main's 50506276836, 74 of 85.4; in 49659948916, one of the slowest, 86 of 98.9.

Main's run spent 70.0 minutes in the 80 tests themselves:

| Suite | Tests | Minutes |
| --- | --- | --- |
| `PopulatedWorkflowTests` | 50 | 48.1 |
| `PrintZoomWorkflowTests` | 11 | 9.5 |
| `RetainedWorkflowTests` | 8 | 5.9 |
| `LowStorageWorkflowTests` | 5 | 2.4 |
| `FinishEarlyWorkflowTests` | 3 | 1.5 |
| `DevelopmentStopWorkflowTests` | 1 | 1.3 |
| `PhotosPermissionWorkflowTests` | 1 | 0.9 |
| `CameraPermissionWorkflowTests` | 1 | 0.4 |

Read operation by operation, the tests spent 26.4 minutes in 11,417 element queries, 16.5 in waits, 14.2 in taps and drags, 9.5 in 104 launches and terminations, and about 1.6 in the accessibility snapshots kept beside screenshots.
A query is one question to the app (an element's `exists`, `frame`, `label` or `isHittable`, or finding it), about 0.13 to 0.2 seconds each on CI.
Of the 603 waits, 403 ended within 1.4 seconds, 7.9 minutes in all, nearly all for an element already on screen: `waitForExistence` returns no sooner than about a second (record 073).

The 12 Darkroom band text tests (FR-30), one per text size, took 23.3 of the 70 minutes, 84 to 147 seconds each, and asked 625 to 653 queries each.
For every text of every tool the check resolved the text, asked its `exists`, `label` and `frame`, and twice read the band's visible part, which is three queries (the band's frame, then whether Reset to Original exists and its frame): about ten queries a text.
The run's most asked queries were all theirs: the band's scroll view 1,585 times, Reset to Original 1,470 times found and 1,470 times asked whether it exists, and the band's texts 1,264 times.

Loops asked again after they were done.
A `for` loop's `where` clause skips the body but does not end the loop, so once its element was in place it went on asking on every remaining pass (record 064).
`scrollIntoBand` in `PrintZoomWorkflowTests` read the band's visible part twice and the element's frame twice in its clause, up to 64 queries a call: `testAdjustCropsAsThePhotosAppCrops` took 131 seconds and asked 474 queries, and `testStraightenDialReachesBothEndsInTenths` took 70 and asked 289.
`tapWhole`, which three suites call about 218 times a run, read the window's frame seven times and the element's frame three times in a call that needed no drag, and four and two more times for every drag.

## What changed

Only the harness's test files changed; no app code, no measurement and no test's checks did.

- `checkBandText` reads the band's texts, labels and frames together from one `snapshot()` of the band, and the band's visible part once per tool, since the band holds still while its content scrolls.
  It scrolls a text into view only when the snapshot shows it is not whole, and it checks that the band lists the same texts after the scroll, so a text cannot be skipped by its index moving.
- Every loop that asked in a `where` clause asks once at the top of each pass and ends when its element is in place.
- `tapWhole` reads the window's frame once and the element's frame once a pass, and asserts as before when 16 drags have not made the element whole.

The drags, the taps, the waits, the launches and every assertion are as before.

## On one Mac

These runs used one new iPhone 17 Pro simulator on iOS 27.2 with Xcode 27.3 on an Apple M5 Pro, in light appearance at the Large text size, set up as `Scripts/validate-local.sh` sets up the part's simulator.
CI uses Xcode 26.5 and iOS 26.5, which this Mac does not have, so these runs check the tests and do not stand for CI's times.

Fifteen tests that take every changed path passed: the band text tests at Large and AccessibilityXXXL, the Darkroom layout at the largest size, the Instant card's Darkroom, the Movie discard, the Darkroom opened from a sideways photo view, the early photo Development, the crop, crop-shape, straighten and photo-zoom tests, the color Darkroom's straighten, and the Camera, Photos and low-storage reveal tests.

With the app's band made unable to scroll (`.scrollDisabled(true)` on `BandScrollView`, a change made for this check and then undone), the band text test at AccessibilityXXXL failed: "AccessibilityXXXL Filtration: \"Magenta\" scrolls whole into the band", and the same for Yellow.
So a text the snapshot reads below the band still fails the check, and a text that never comes into view is not skipped.
At Large every text is whole without a scroll, and that test passed.
With the straighten dial's range cut to -40 to 40 degrees (also undone), `testStraightenDialReachesBothEndsInTenths` and `testDarkroomShowsAdjustSaturationAndVignetteControlsOnColorPrints` failed at "40.0 degrees" and "-40.0 degrees", so the loops that now end at their value still fail when it is not reached.

Those 15 tests and the other ten band text sizes, 25 tests, then ran ten times in a row with `-test-iterations 10` and no retries: 250 of 250 passed.
A band text test took 18.5 to 28.0 seconds a run, but for one run at ExtraLarge in which XCTest's own wait for the crop box paused 846 seconds before its first check, while this Mac had about 18 GB in swap; that run passed too.

## On CI

On the pull request's run 50954061140 the harness part passed in 69.4 minutes, no screen test rerun: about 1.5 to set up, 3.3 to boot the simulator, 4.4 to build, 59.0 for the warm-up and the 80 tests, and 1 to keep the results.

| | Main's 50506276836 (before) | 50954061140 (after) |
| --- | --- | --- |
| The 12 band text tests | 23.3 min | 8.5 |
| The longest band text test | 147.5 s | 56.6 |
| `testAdjustCropsAsThePhotosAppCrops` | 131.0 s | 81.9 |
| `testStraightenDialReachesBothEndsInTenths` | 70.0 s | 36.8 |
| The other 66 tests | 43.3 min | 44.5 |
| All 80 tests | 70.0 min | 54.9 |
| Element queries | 26.4 min (11,417) | 9.2 (2,734) |
| The job | 85.4 min | 69.4 |

The pull request's runner was a little slower than main's: its 104 launches took 10.2 minutes against 9.5, its taps and drags 14.7 against 14.2 and its waits 17.2 against 16.5.
So the other 66 tests took a minute longer although their queries took 6.0 minutes against 7.4.
On main's runner the change takes out about 16 to 17 minutes.

The slowest run read, 49817983134, took 99.0 minutes, 1.16 times main's 85.4.
With the change the part would take about 76 to 80 minutes on that runner, 30 to 34 under the limit, and about 5 minutes more when a screen test is rerun.
That is about three times the margin that run had, and as much as the 30 minutes record 092 asked of the packages part.

## Not shown

- What the change saves on a runner as slow as the slowest read is projected from main's run and this change's CI run, scaled by that run's job time; a runner slower than the slowest read can still come.
- The waits for elements already on screen (about 8 minutes a run) are unchanged: many of them come before a frame is read at once, where `exists(within:)` is not to be used (record 073), and each would need its next step judged one by one.
- The tests still spend about 10 minutes a run in launches and about 14 in held drags and taps; none of that changed.
- The app's own `tapWhole` in `UITestSupport.swift` reads the window's frame the same way; it runs in the ui-text and ui-flows parts, which this change does not touch.
