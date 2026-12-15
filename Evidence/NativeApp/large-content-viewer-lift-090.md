# Large Content Viewer Lift 090

Main's check on 9c31383 (run 49047916864, the ui-text part) failed `ContentSizeTests.testJournalAndCatalogTextAtAccessibilityExtraExtraLarge` with five failed assertions.
This record names the cause, read from that run's result bundle and reproduced here, the fix in the app, and what it does not show.
Every number from CI below is read from the run's own result bundle (its database, its screen recording and `log show --archive` on its `system.logarchive`).
Times are UTC.

## The failure (run 49047916864)

The first failed assertion is `openCameraCatalog`'s: "The Camera catalog did not open within 30 seconds of the tap on Start a Film".
The other four read the catalog's navigation bar and title, which never appeared, so they follow from the first.
It was the only failed test of the part's 98, and it took 61.6 s, so the runner was not slow enough to touch the allowance.
The rerun check found no dropped touch and no animation stall in the test's window, so nothing reran it.

## What the bundle shows

The simulator's log has the tap whole:

- 01:16:00.390: XCTest plays the tap at (201.2, 780.7), the centre of Start a Film, with the finger lifting 0.05 s after it lands.
- 01:16:00.415: `backboardd` takes the finger-down and sends it to the app; 01:16:00.483, 68 ms later, it takes the lift and sends that too.
  Its touch statistics for the tap show one down, one up, both delivered to the app, and no event discarded.
- 01:16:00.438: the app takes the finger-down.
  Nothing more from the app's main thread is logged until 01:16:00.626, when a gesture recognizer in the app acts ("send gesture actions").
- 01:16:00.722 to 01:16:00.740: the app sets up a new window and its scene contexts come to the foreground.
- 01:16:00.729: a second gesture action in the app.

The test's screen recording shows what those were.
Within the tap the Large Content Viewer's panel, "+ Start a Film", fades in over the middle of the Journal and fades away, and the Journal stays as it was for the next 30 seconds.
So the app read the finger-down, was busy for about 190 ms before it read the lift, and in that time the Large Content Viewer's long press, which Start a Film offers at the accessibility text sizes, recognized.
When the app read the lift it ended the viewer, and nothing opened the catalog.

## Reproduced here

On an iPhone 17 Pro simulator (iOS 27.2), a press on Start a Film held for a set time, at the default size (L) and at the second-largest size (AX XXL):

| Press | L | AX XXL |
| --- | --- | --- |
| 0.1 s | opens the catalog | opens the catalog |
| 0.15 s | opens the catalog | nothing |
| 0.2 s | opens the catalog | nothing |
| 0.3 s | opens the catalog | nothing |
| 0.5 s | opens the catalog | nothing |
| 1.0 s | opens the catalog | nothing |

At the accessibility sizes the viewer takes any press longer than about 0.15 s, and lifting the finger then does nothing.
That is a fault a person meets, not only CI: a press a little slower than a quick tap shows the viewer and starts no Film.
UIKit's own controls act on that lift (its `largeContentViewerInteraction(_:didEndOn:at:)` sends a control its touch-up-inside), and the tab bars and toolbars of iOS do.
The same 0.5 s press did nothing with SwiftUI's stock bordered button in Start a Film's place, with the button's word size left free, with the viewer's content given explicitly, and with a plain `Button("Start a Film")`, so the cause is SwiftUI's `accessibilityShowsLargeContentViewer()`, which shows the viewer but runs no action when it ends, and not the Orbit button style.
CI's tap was such a press only because the app read its lift late.

## The fix

`largeContentViewer(action:)` (`App/Immersia/Sources/Orbit.swift`) replaces `accessibilityShowsLargeContentViewer()` on Start a Film.
It still shows the viewer through SwiftUI's own modifier, so the viewer looks as it did ("+ Start a Film") and still appears only at the accessibility sizes.
Behind the button it puts a view that takes no touches and follows the gesture of each `UILargeContentViewerInteraction` on its ancestors.
At the accessibility sizes SwiftUI puts one on the screen's hosting view, and its gesture recognizer begins when the viewer shows and ends when the finger lifts.
When it ends with the finger over the button, and the button is enabled, the view runs the button's action.
A quick tap ends before that gesture begins, so the button's own action runs and the viewer's does not.
SwiftUI adds its interaction only at the accessibility sizes, so the view reads its ancestors again when it joins a window and as each touch over it begins, which also covers a text size changed while the app runs.
No retry or wait was added to any test.

A first version put a `UILargeContentViewerInteraction` of its own on the screen's root view, with a delegate that ran the action when the viewer ended, as UIKit's controls do.
Over the SwiftUI button that interaction was never asked for its item: the button's gesture held the touch, so a 1-second press opened the catalog as a long tap and the viewer did not show at all.

## Tests

`JournalFlowTests.testStartAFilmHeldAtAnAccessibilitySizeOpensTheCatalogOnLift` holds Start a Film for 1 s at AX XXL and expects the catalog.
With SwiftUI's modifier alone in its place, the break check, it fails with "The Camera catalog did not open when the finger lifted from a 1-second press on Start a Film", and the screen recording shows the viewer and then the Journal.
With the fix it passed 10 times in a row on that simulator (8.1 s to 10.7 s each), and the screen recording shows the viewer and then the catalog.
`ContentSizeTests`' Journal and catalog tests at L, AX XXL and AX XXXL pass, and so does every `JournalFlowTests` test.

A build with logging in the new view, on the same simulator at AX XXL, showed what each press did:

| Press | What ran | Catalog |
| --- | --- | --- |
| 0.05 s tap | the button's own action, once; the viewer's gesture never began | opens |
| 0.3 s | the viewer showed, its gesture began and ended over the button, the viewer's action ran once | opens |
| 1.0 s | the same, the gesture ending 0.77 s after it began | opens |
| 1.0 s, then the finger slid 445 points up before lifting | the viewer showed and its gesture ended above the button; nothing ran | does not open |

At the default size the launches had no viewer interaction to follow, and every press ran the button's own action.
A temporary test launched at L, waited while the simulator's text size went to AX XXL with the app open (the Journal's heading grew from 33 to 167 points tall), and then held Start a Film for 1 s: the viewer showed and the catalog opened.

## What is not shown

The app's main thread was busy for about 190 ms after the finger-down on CI; what it was doing is not in the log, and a busy main thread on a slow runner is not something the app can rule out.
The fix makes that case harmless rather than rarer.
The simulator's touches are XCTest's, not a finger's; the same press on a real iPhone at an accessibility text size is X01 in [`manual-validation.md`](manual-validation.md#x01---start-a-film-held-at-an-accessibility-text-size).
The app's other controls that show the Large Content Viewer through `accessibilityShowsLargeContentViewer()` (the Darkroom's Reset to Original, turn and shape buttons, the shooting screen's Done, Zoom Steps, strip buttons, Switch Camera and flash) do nothing on that lift either; they are left as they are here.
