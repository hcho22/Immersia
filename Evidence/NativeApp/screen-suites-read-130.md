# Screen Suites Read 130

A change to one suite of the app's screen tests ran all three parts that hold screen tests, though each part runs only some of the suites.
From this change a part is run again only for the suites it runs and for the files that hold a helper its suites call.

## What it cost and what it costs now

A part's minutes are the medians of 34 runs from 23 to 25 December 2026.

| A change to | Before | Now |
| --- | --- | --- |
| `ContentSizeTests.swift` alone | ui-text, ui-flows and app beside packages: 239 Mac minutes | ui-text beside packages: 105 |
| A suite only ui-flows runs, such as `CaptureSidewaysUITests.swift` | The same 239 | ui-flows beside packages: 101 |
| A suite that the app part also runs in dark, such as `JournalFlowTests.swift` | The same 239 | ui-flows and app beside packages: 170 |

The 133 validation runs from 25 November to 25 December 2026 were replayed against the keys of `Scripts/validation-reuse.py` as it was and as it is now, each part counted at its median minutes.
Before, 290 parts and 276.4 Mac hours were left to run, and now 278 parts and 262.9 Mac hours, 4.9% less.
Two of the 135 runs could not be replayed, since their commits are gone.
The count takes every earlier run as passed, so it is a comparison of the two rules and not a bill.

## The rules

`screen_suites` in `Scripts/validation-reuse.py` names the files that hold one suite and nothing else.
A part leaves out the ones whose suite it does not run.
Everything else under `App/Immersia/UITests` is read by all three parts: `UITestSupport.swift`, `AuditExceptions.swift`, and the two suites whose files also hold a helper, `IntroductionUITests.swift` and `TestingUnlockUITests.swift`.
A new file is in no list, so it runs all three until someone names it.

`Scripts/validation-reuse.py` itself now runs only the packages part again, which holds its tests.
It chooses which parts run and changes nothing in how one is validated, yet each change of a rule ran all five parts.

## What is given up

All suites are compiled into one test bundle, so a suite that does not compile stops the parts that do not run it too.
Such a change is still caught, by the part that runs the suite.

## What was tested

`Scripts/Tests/test_validation_reuse.py` holds which parts run again for a suite of each kind.
A second test reads the real files and `Scripts/validation-parts.sh`: every file a part leaves out holds one suite, declares nothing others could call, and its suite is not one the part runs.
The lists were broken three ways, one at a time, and the tests failed each time: a suite the app part runs left out of it, a file with a shared helper left out, and the text-size suite read by every part again.
Counting the rules' own script as read by every part again fails a third test.
