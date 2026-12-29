# Main CI Flakes 161

The harness part failed twice on a screen that was not moving, each time on a pull request whose change the failing test never runs.
Both failures are `PopulatedWorkflowTests.testEarlyPhotoDevelopmentDarkroomAndRemoval`, at "The Rename card has come to rest before its field is tapped": run 51774039471 on 25 December 2026 and run 52542716969 on 29 December 2026.
The app and the test's own steps are not at fault: in the second run every step after the failed one passed.

## What stopped it

`waitUntilStill` (`HarnessTestSupport.swift`) took screenshots until two in a row were alike, for at most 15 s.
The Rename card opens with its title field focused, so a text cursor blinks on it for as long as it is up.

In the test's own recording of the second run, the cursor is the only thing that changes on the card.
Its period is one second: lit for 0.54 s, then out and back again through three steps of brightness.
On CI a look came 0.45 to 0.78 s after the one before it, 0.49 s on average, which is half that period.
So each look found the cursor as the last one had not, 31 times in the second run.

## What the helper does now

A look like either of the two before it ends the wait.
The one before last is a whole period back, when the cursor was as it is now.
A sheet that is still rising looks like neither.

The 31 looks of the failed run were read again from its recording, with the screenshot taken 0 to 0.99 s after its look began, in steps of 0.01 s, since the recording does not say when it was taken.
For 13 of those 100 delays no look is like the one before it, which is the failure.
For each of the 13 the new rule ends the wait at the third look.

The same test then ran against the real card on an iPhone 17 simulator with iOS 27.2, with the looks held exactly half a second apart, twice with each rule in turn:

| Rule | Looks at the Rename card | Result |
| --- | --- | --- |
| Like the last look | 31 in 15.1 s, both times | Failed at the same line as on CI, both times |
| Like either of the last two | 3 in 1.1 s, both times | Passed, both times |

With the helper as it is now, that test passed ten rounds in a row, and the 63 other harness tests that use the helper passed three each, on the same kind of simulator and with no retry.
None of this ran on iOS 26.5, which CI uses.
