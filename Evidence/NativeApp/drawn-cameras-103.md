# The Drawn Cameras on Choose a Camera 103

The captain (2026-12-24) asked: "i want to replace the generic buttons of each camera for immersia with animated camera images from the link".
The link is his design sheet for Immersia's film, which draws the five Cameras in code, in eight colors.
Until then each Camera on Choose a Camera was a plain grey circle with its name and capacity.

He settled three points on a playable preview:

- **Movement.** "When tapped. The camera does its own action once, for about a second. The other four stay still."
- **Color.** "All five in full color on black, each with a thin light edge. The black parts of three cameras disappear without the edge." This is an exception to Orbit's rule of no color ([083](orbit-083.md)), for these drawings alone.
- **The middle circle.** "The chosen camera, drawn larger, acting there. The movement is easier to see, and the picture shape shows only on the next screen."

## How it is built

- `Probes/CameraDrawings/cameras.js` is his code, unchanged. `make_fixtures.js` beside it writes down every outline it draws.
- `CameraDrawing.swift` is that code in Swift: the same ink engine, the same shapes in the same order. There is no web view, no video and no new package. The flash and the moving parts are the app's own additions, since his sheet draws the Cameras still.
- `CameraPicture.swift` draws one Camera in a SwiftUI `Canvas`: first every outer shape widened in his paper color, which is the light edge, then the drawing.
- `CameraAction` plays 15 drawings at 12 a second and then shows the drawing at rest. It counts on its own clock rather than as a SwiftUI animation, so Choose works during an action and a screen test never waits for one. A drawing whose time has passed is skipped, so a busy phone ends the action on time.
- The catalog's dial gives each Camera a tap area at least 98 by 106 points, which grows downward with its words. From Extra Extra Large text the Cameras stand in a column, as before, and each row starts with its drawing. At the two largest sizes the drawing stands above the words, because "Disposable" does not fit beside it on an iPhone SE, and starts at their left edge.
- Both new source files are left out of the App Clip (`project.yml`).

What acts follows his answer on the middle circle.
The drawing on the ring stays still and the larger one in the middle acts; in the column, which has no middle circle, the chosen row's own Camera acts.

## What was checked

On simulators with iOS 27.2, an iPhone 17e (390 points wide) and an iPhone SE (3rd generation).

- `CameraDrawingTests` holds the palette, the order of the shapes and every point to his code, each within a tenth of a drawing unit, about a thirtieth of a point on the dial. A tenth is what his code rounds to.
- The same tests hold that nothing moves before a tap, that an action runs its drawings in order for 1.25 seconds and stops at rest, that a second tap starts it over, and that each Camera's moving parts end where they rest.
- `ContentSizeTests` measures every name and capacity on the screen at all 12 text sizes and reads the dial's capacity lines back from a screenshot. It now also holds that the five tap areas are at least 44 points and never overlap. The 12 pass on the iPhone 17e, ten times in a row.
- CI's first run of that read-back, on an iPhone 17 Pro with iOS 26, failed at four sizes. Its text recognizer returned the 16mm's "2:47 of film" as "2:47 offilm", and the check counted words. The screenshot shows the line whole, and the same picture reads either way with a few pixels more around it. The check now compares every letter after the number and leaves the spaces out. On an iPhone 17 Pro with iOS 27.2 the 12 pass, the five sizes that read the lines back ten times in a row, and a build that cuts the lines short fails all five.
- On the SE 10 of the 12 pass. The other two, at Large and at Extra Extra Large, find every word whole and every tap area clear, and fail only the check that text grows by at least 4 percent a size: the SE draws two pixels to a point, so 28 to 29 pixels and 32 to 33 fall short. The build before this change fails the same two there, on the same pixel counts, and CI runs neither on an SE.
- The first build put the chosen Camera's white label in a capsule. At Extra Large text it reached the SE's edge, and the measurement at the default size found its rounded corner inside the name's own box. The label now has a smaller corner, and the two upper Cameras sit higher than on the preview, 8 points, so it stays clear of the middle circle.
- The App Clip's archive holds none of the drawing code's names, and the full app's does.
- `MovieCapacityUITests.testMovieTimeReadsAsMinutesAndSecondsAtLargestText` fails on iOS 27.2 with and without this change, 4 of 4 runs each: its contrast audit flags "2:47 left" on the Journal's Film card, which this change does not draw. It passes on iOS 26, which CI runs.
- With Reduce Motion on, a recording of the same taps shows each Camera chosen and none moving.

## The pictures

From the iPhone 17e and SE simulators.

- [The dial before](drawn-cameras-103/dial-before.png) and [after](drawn-cameras-103/dial-after.png), at the default text size.
- [The column at Extra Extra Large and at the largest size](drawn-cameras-103/column.png).
- [The iPhone SE at Extra Large and at the largest size](drawn-cameras-103/se.png).
- [Each action, drawing by drawing](drawn-cameras-103/actions.png), as the app draws it.

## What only a phone can show

How the colors and the light edge read on a real screen, in sun and in the dark, and how an action feels under a finger.
They are DC01 and DC02 of [the iPhone test plan](manual-validation.md), both untested.
