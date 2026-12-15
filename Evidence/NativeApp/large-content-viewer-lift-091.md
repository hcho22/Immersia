# Large Content Viewer Lift 091

[090](large-content-viewer-lift-090.md) found that SwiftUI's `accessibilityShowsLargeContentViewer()` shows the Large Content Viewer at the accessibility text sizes and runs no action when the finger that brought it up lifts, and gave Start a Film `largeContentViewer(action:)`, which runs the button's action on that lift.
It left every other control that shows the viewer as it was: the Darkroom's Reset to Original, turn, crop orientation and shape buttons, and the shooting screen's Done, Zoom Steps, focus switch, Focus and Exposure buttons and their close button, Switch Camera and flash.
This record moves each of them to the lift, says what a lift does where a control is not a plain button, and what the simulator showed, including two ways SwiftUI's viewer itself went wrong on these screens.
Frames are in the window's points.

## What a lift does

A lift over a control does what a tap at that point does, as UIKit's controls do when their viewer ends (`largeContentViewerInteraction(_:didEndOn:at:)` sends a touch-up-inside).

- Each button runs its action: Reset to Original, Rotate left and right, a crop shape, Done, a Zoom Step, Focus, Exposure, the slider's close button and Switch Camera.
- The flash and the crop orientation button switch, as a tap on them does.
- The focus switch shows one viewer for the whole switch ("Auto / Fixed" or "Auto / Manual"), and a lift chooses the setting under the finger, as UIKit's segmented control does.
  Each segment takes `largeContentViewerLift(action:)`, the lift without a viewer of its own.

Three views keep SwiftUI's modifier alone, since a tap on them does nothing: the shooting screen's header label, the introduction's 6×6 label and Adjust's straighten dial, which is dragged.
Held for 1 s and then dragged 50 points, the dial turned the print 10°, as a quick drag of the same length did, on `main` and with the change, so the viewer does not take the dial's drag.

## Only the control in sight under the finger

Every view the lift puts behind a control follows the same gesture, the one on the screen's hosting view, so each decides for itself whether the finger lifted over it.
`bounds.contains` alone is not enough on these two screens:

- The 6×6's strip lays its closed slider, with its close button, under the Zoom Steps at zero opacity, so the strip keeps its size when a slider opens.
- The strip keeps a hidden copy of the Zoom Steps (`hidden()`) to hold its room on a lens with fewer steps.
  It needs no check: in the hosted test a button under `hidden()` never acted, even with the check below taken out, so the test leaves that case out.
- The Darkroom's row of crop shapes scrolls sideways, and at the accessibility sizes the 4:3 shape lies under the crop orientation button, clipped by the row: its frame is (313.7, 656, 51, 44) at AX XXL and the button's (330, 656, 44, 44).
  The band scrolls inside itself too, at larger sizes and under an error.

A lift view acts only where the point is in sight: inside every layer above it that clips what it holds (a scroll view's), and under none that is hidden or transparent.
The view also reads whether its control is enabled from where it sits, so it goes inside the control's `disabled(_:)`; on the shooting screen and in the Darkroom it was moved there.
With that check, a hold on the crop orientation button logged the 4:3 shape's lift view with the point out of sight, and only the crop orientation button acted.

## What SwiftUI's viewer did wrong

**Inside a button's label the viewer never shows.**
On `main` the Darkroom's round buttons (Rotate left, Rotate right and crop orientation) had the modifier on their icon, inside the button's label.
Their viewer never showed: a 1-second press on Rotate right or Rotate left at AX XXL turned the print, as a long tap does, with no viewer and no viewer gesture.
The modifier now sits on the button, where the viewer shows the icon and the lift turns the print once.

**The viewer answers for a control a scroll view hides.**
On `main`, holding the crop orientation button at AX XXL showed "4:3", the hidden shape's viewer, not the button's own.
It still did once the button's own viewer was on the button.
SwiftUI's viewer looks the point up without regard to the row's clipping, which the lift's check cannot change, so the crop shapes show the viewer only while wholly in sight in their row (`onScrollVisibilityChange(threshold: 0.99)` and `largeContentViewer(shows:action:)`).
The crop orientation button then shows its own symbol, and a shape partly scrolled out of the row shows no viewer, so a press on it is a long tap.
The closed slider, which also takes no touches (`allowsHitTesting(false)`), did not have this fault: a 1.5-second press at its close button's place over the 6×6's strip showed no viewer and began no viewer gesture.

At AX XXXL the Darkroom band's controls stay within the band's own frame, so nothing scrolled under Reset to Original, and a press on it showed its own viewer and acted alone.
On the shooting screen at AX XXL the strip sat above the shutter bar, with nothing scrolled under it.

## Where 090 was wrong

090 said the turn buttons "do nothing on that lift" like the other controls.
They showed no viewer at all, so a held press turned the print as a long tap; the crop orientation button showed the 4:3 shape's viewer, and its lift did nothing.
Every other control in its list showed the viewer and did nothing when the finger lifted, as it said.

## What the simulator showed

On an iPhone 17 Pro simulator (iOS 27.2) at AX XXL, with the app's `main` sources and the new tests (the break check):

- The shooting screen's test failed twice: "Fixed was not chosen when the finger lifted from a 1-second press on the focus switch's Fixed half" and "The shooting screen did not close when the finger lifted from a 1-second press on Done".
  The recording shows the viewer "Auto / Fixed" with Auto staying, then the viewer "Done" with the screen staying.
- The Darkroom's test failed at its first press: "Original was not chosen when the finger lifted from a 1-second press on it".
  The recording shows the viewer "Original" and Freeform still chosen.

With the change, on the same simulator:

- The focus switch held on its Fixed half chose Fixed, Done held closed the screen, and the 6×6's switch held on its Manual half chose Manual.
- Original, the crop orientation button, Rotate right, Rotate left and Reset to Original each acted once on the lift.
- A press held on Done and slid down over the shutter, and one held on Original and slid up over the print, showed the viewer and did nothing when the finger lifted.
- A quick tap on Done closed the screen and one on Square chose it, as before.
- The simulator has no lens, so Focus, Exposure and Switch Camera are disabled there: each showed its viewer and did nothing on the lift, and there are no Zoom Steps and no flash.

## The tests

- `LargeContentViewerLiftTests` (hosted) hands every lift view in a window the point a finger lifted at.
  With the in-sight check cut down to `bounds.contains`, it failed both ways: the lift over the shown button also acted for the one at zero opacity under it, and the lift over the lower button also acted for the scrolled-away one over it.
- `PopulatedWorkflowTests.testDarkroomButtonsHeldAtAnAccessibilitySizeActWhenTheFingerLifts` failed on `main` at Original, as above.
  With the round buttons' viewer put back inside their labels and Reset to Original on SwiftUI's modifier, it failed at the crop orientation button, Rotate right, Rotate left and Reset to Original.
- `CaptureSidewaysUITests.testControlsHeldAtAnAccessibilitySizeActWhenTheFingerLifts` failed on `main`, as above.
- Each passed ten times in a row with no retries: the hosted test in 0.06 s each, the shooting screen's in 49.7 to 50.0 s and the Darkroom's in 25.0 to 26.4 s.
- The nearby suites with the change: `JournalIntegrationTests`, `CaptureSidewaysTests` and the hosted test passed (65 tests), and `PopulatedWorkflowTests` and `PrintZoomWorkflowTests` passed (61 tests).
  `CaptureSidewaysUITests` and `JournalFlowTests` passed 20 tests and failed 4, the Super 8's and the 16mm's layout tests, each at "The microphone question does not leave the camera paused".
  On this simulator `main`'s own code fails them the same way, and CI's older simulators pass them, so they are not this change's.
- The App Clip, which compiles the shooting screen, the Darkroom and `Orbit.swift`, built with no warning.

## Pictures

| | Before (`main`) | After |
| --- | --- | --- |
| Original held | the viewer, then Freeform still chosen | the viewer, then Original chosen |
| Crop orientation held | the viewer shows "4:3" | the viewer shows the button's symbol, then the crop turns upright |
| Done held on the Disposable's shooting screen | the viewer, then the screen stays on Auto | the viewer with Fixed chosen, then the Film screen |

The pictures are frames of the test recordings and are kept with the change's review, not in this repository.

## What is not shown

The simulator's touches are XCTest's, not a finger's, and it has no lens: the Zoom Steps, the 6×6's sliders and their close button, Switch Camera and the flash are held on a real iPhone in Y02 of [`manual-validation.md`](manual-validation.md#the-large-content-viewer-on-the-darkroom-and-the-shooting-screen-on-a-real-iphone), and the Darkroom's buttons in Y01.
XCTest cannot tap while the iPhone is sideways over the shooting screen's portrait interface, so Done and the Zoom Steps held sideways are Y02's too.
The viewer's own look, where it shows and how long a press takes to bring it up are iOS's.
The shooting screen's column scrolls where it cannot fit; whether a control of it can lie under the shutter bar on an iPhone SE at the accessibility sizes, where SwiftUI's viewer would answer for it as it did for the 4:3 shape, was not checked.
