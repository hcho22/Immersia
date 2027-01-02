# A Scroll Drag That Presses a Button 171

`JournalFlowTests.testSettingsAndTheSubscriptionScreenLinkToThePrivacyPolicyAndTheTerms` scrolls Settings until the two web links show, and presses nothing.
On CI one of its drags opened iPhone Settings, through the **Open iPhone Settings** button the finger had landed beside, and the test failed with the app in the background.
Every screen test that scrolls with `scrollUp` could do the same.
These drags now start to scroll before iOS hands the finger to a button.

## The cause

A list keeps a finger that lands on it until one of two things happens: the finger moves 10 points and the list begins to scroll, or 0.15 s pass and iOS hands the finger to the control near it.
The left margin, where these drags run, is near enough to a row's button for iOS to give it the finger.

When the finger is handed over and the list begins to scroll well apart, the button is pressed and let go.
When the two come within about 3 ms of each other, SwiftUI can take the scroll first and the press second.
Then nothing lets the button go, and it acts when the finger lifts, though the list has scrolled under it all along.

`scrollUp` rested the finger for 0.05 s and then moved it slowly, which began the scroll at 0.13 to 0.15 s, right at that edge.

## What CI's log shows

Run 53181654096, attempt 2, part ui-flows, iOS 26.5, in portrait.

| Drag | When the list began to scroll |
| --- | --- |
| The one that opened iPhone Settings | 0.151 s after the finger landed |
| The run's 103 drags of 300 points | median 0.141 s, latest 0.153 s, 20 of them at 0.148 s or later |

Two drags that pressed a button in landscape Settings, measured earlier by the same method, began at 0.151 and 0.153 s.

## What was measured here

iPhone 17 Pro simulator, iOS 27.2, portrait Settings at the default text size, each drag starting beside or on **Open iPhone Settings**.
A measuring build of the app, never committed, logged each press, each action and each change of the list's scroll phase, and opened nothing.
Some runs also held the app's main thread for 70 to 110 ms across the 0.15 s edge, as about 3 of 160 drags met on CI.

| Rest before the drag moves | No stall: acted | No stall: pressed | Stalls: acted | Stalls: pressed |
| --- | --- | --- | --- | --- |
| 0.05 s, as before | 4 of 78 | 78 of 78 | 14 of 96 | 96 of 96 |
| 0.02 s | not run | not run | 8 of 72 | 72 of 72 |
| 0.0167 s | 0 of 14 | 13 of 14 | 7 of 50 | 49 of 50 |
| 0.01 s | 0 of 54 | 0 of 54 | 0 of 112 | 7 of 112 |
| none | 0 of 50 | 7 of 50 | 5 of 86 | 26 of 86 |

"Pressed" counts the ones that acted too.
The drags were 60 to 305 points long.

- After 0.01 s the list begins to scroll at 0.07 to 0.10 s, and no button gets the finger unless the app stalls.
  The 7 presses under a stall were all let go.
- With no rest at all, a drag of 100 points still gives the button the finger every time.
- Starting elsewhere does not help: a drag from 1 point off the screen's edge and one from the middle of the row pressed the button alike.
- A faster drag makes the list coast.

## The change

`scrollDrag(by:)` in `UITestSupport.swift` makes the drags of `scrollUp`, and so of `scrollUpUntilWhole`, `tapWhole` and `chooseCamera`.
The portrait drags of `ContentSizeTests` are made by it too.
The harness has the same function in `HarnessTestSupport.swift` for its own `tapWhole` and the drags of the Darkroom's band and tool row.

- The finger rests for 0.01 s.
- The drag goes 5 points further.
  After so short a rest iOS takes the finger to have landed about 5 points along its way, and the list would stop short, which moves the rows under the bars at an audit.
  A drag of 300 points carried the list 290 points before and carries it 289 or 292 now; one of 100 points carried it 90 and carries it 90 or 94 now.
- A drag under 60 points keeps the rest of 0.05 s.
  Moved after 0.01 s, a drag of 35 points is over within a stall, and the list was then flung 126 to 156 points instead of 20.

There is no second tap and no retry.

## What is left

- A drag under 60 points still hands the finger to a button.
  None of 14 acted without a stall, where the list began to scroll by 0.136 s, and 1 of 20 did with one.
  One test makes such drags, the largest-text audit of the 16mm's Load Film screen, and the Darkroom's band makes some of 40 to 59 points.
- The landscape drags of `ContentSizeTests` are left as they are.
  They begin clear of every button and with no rest (`Evidence/NativeApp/picture-check-168.md`).
  With no rest a drag of 100 points still hands over a finger that lands near a button, so where the rows leave no clear place, one could press a button if the app stalled at that moment.
- The simulator here ran iOS 27.2 and CI runs iOS 26.5.
  The fault and its timing are the same on both, and CI is where the fix meets iOS 26.5.

## A person's own drag

A person can meet this too: the button acted for drags that began on the button itself, not only beside it.
It takes a list that begins to scroll within about 3 ms of 0.15 s after the finger lands, so it is rare.
It was not tried on a real iPhone, and the app is not changed.

The app could prevent it.
In all 39 wrong actions the list's own scroll phase still read `interacting` when the action ran, and a real tap comes on a list that no finger is moving.
A shared guard could refuse an action while the list around it is `interacting` (`onScrollPhaseChange`).
It would have to go on about 39 lists and scroll views and about 159 buttons and links in 21 files, with a way of its own for each of `Button`, `Link` and `NavigationLink`, tests that it never refuses a real tap, and a check on a real iPhone.
That guard was not built or tried.
Telling lists not to hold the finger back at all would light up rows at every scroll.
