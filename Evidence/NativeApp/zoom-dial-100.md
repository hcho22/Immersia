# The Zoom Dial, the Pinch and Zoom While a Clip Records 100

The captain (2026-12-21) asked for "scrolling zoom like native ios camera app for film that have zoom feature", then chose from a plan: a dial and a pinch, the reach of the iPhone's own Camera app, and zoom while a clip records.
[ADR 0037](../../2026-09-29-film-camera-experience-v1/adr/0037-the-capture-zoom-slides-between-the-iphones-lenses-on-a-dial-and-by-a-pinch.md) holds the decision and what it replaces in ADRs 0017 and 0020.
This record says how it is built, what was checked and what only a phone can show.

## How it is built

- `CaptureZoom` (`Packages/NativeAdapters`) decides which camera runs, how far it is zoomed and what a further zoom may do while a clip records. The camera backend carries that out, so the rules are tested without a camera.
- With focus on Auto the session runs the iPhone's combined rear camera. With a held focus (the 6×6's Manual, the Super 8's Fixed) it runs one lens and changes lens where the zoom passes the next one's step.
- The deployment target decides that split. The iOS 27 SDK's header says a combined camera may hold a lens position; on iOS 26 it does not, and the app runs on both.
- `ZoomDial` (`App/Immersia/Sources`) draws the ruler. One recognizer over the Zoom Steps tells a tap from a slide and a hold.
- The dial takes the whole control strip, as the 6×6's Focus and Exposure sliders do, so nothing on the screen moves when it opens.

## How far it goes

A photo goes to five times the longest step and a clip to three times, never past what the phone reports.
The 15x limit is a clip's: an iPhone whose longest step is 5x takes clips to 15x and photos to 25x, as Apple publishes for its own Camera app.
`testEveryIPhoneZoomsAsFarAsItsOwnCameraApp` holds 14 iPhones' lens sets to those published limits, each within half a step; the iPhone 12 Pro Max comes to 12.5x where Apple says 12x.

## What the simulator showed

The simulator has no rear camera.
Debug builds give the shooting screen a stand-in with an iPhone 13 Pro's three lenses (`StandInCamera`), which follows the same `CaptureZoom` rules as the real one and takes no picture.
The runs below are on an iPhone 17 Pro simulator with iOS 27.2.

The runs and the code review found seven faults, all fixed:

- A slide or a hold on the Zoom Steps never opened the dial. The steps are buttons, and SwiftUI gave the touch to them alone, so the slide's recognizer never began. It now runs beside them, and beside no scrolling; a step takes no lift while the dial is open.
- Held sideways, the ruler's mark stood at the end of the turned number and read as a minus sign, "-1.7x". Sideways there is no mark: the zoom itself stands on the ruler at its place.
- At the larger text sizes "0.5" ran into the ruler's first tick. The ruler now leaves each number the room it measures.
- The row of steps was a third of a point wider with one step lit than with another, since the lit label's weight is wider. Every label now keeps the lit weight's room.
- VoiceOver's Zoom control lay over the whole control strip. UIKit's accessibility hit test gave it every touch on the focus switch and on the 6×6's Focus and Exposure buttons, while XCTest's `isHittable` called them all in reach. It now takes the Zoom Steps' room and 8 points at each side, and the dial while that is open. The same hit test then gave each step, the switch and both buttons their own touches, on the 6×6 and the Super 8.
- A quick slide zoomed less than the finger moved. The recognizer started counting where its first move ended, so all of that move past the 8 points that begin a slide was lost: a slow run read 1.6x where the slide gives 1.8x. It now loses the 8 points only.
- The controls were read from the camera again after every capture event, a pause among them. Where the pause left no camera, as on the simulator, they came back empty, so an Instant with its flash set on could no longer fire it after a print (`testInstantFlashFiresOnlyWhenOnAndAvailableAndLastsAcrossAPrint`). They are now read again only when a clip is saved or a save fails, and not after a photo is saved, since only a clip's end can bring in another camera.

`ZoomDialWorkflowTests` (13 tests in the workflow harness) then covers a tap on a step, the strip's other controls clear of VoiceOver's Zoom control, a slide between two lenses and to both ends, a hold, a hold that goes on to slide, a finger put back on the open dial, a pinch to both ends that leaves the picture's place alone, a slide, a tap and a pinch while a clip records, a clip started in Fixed, and a hold and a slide at an accessibility text size.
The hosted `CaptureSidewaysTests` measure the strip, the Viewfinder area and the focus switch with the dial closed and open on the three Cameras, at all 12 text sizes upright and at three of them sideways: none moves or changes size.
`ZoomDialTests` covers the ruler's arithmetic, the haptic ticks, VoiceOver's steps, the second the dial stays, and a zoom asked for while a capture saves, which is reached once it has, and a quick finger's first move.

The harness keeps the dial for 3 seconds instead of one, because `waitForExistence` first looks about a second after it is called; `--zoom-dial-stay` sets another time, or the app's own second.
XCTest is slower from one gesture to the next than that second, so a finger put back on the open dial is tested with a longer stay.
XCTest cannot make VoiceOver's adjustment on a control that is not a slider, so its steps are tested as arithmetic and VoiceOver in use is a phone's to show (ZD10).

The pictures: [the 6×6's dial](zoom-dial-100/6x6-dial.png), [its steps at 1.8x](zoom-dial-100/6x6-steps-at-1.8x.png) and [the Super 8's dial held sideways](zoom-dial-100/super8-dial-sideways.png).

## What only a phone can show

Every change of lens, the pauses in Manual and Fixed, the haptic ticks, the recorded clips and the 16mm's white-balance reading from the lens in use need a real camera.
They are scenarios ZD01 to ZD10 of [the iPhone test plan](manual-validation.md), all untested.
