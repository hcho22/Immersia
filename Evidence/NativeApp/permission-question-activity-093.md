# Permission Question Activity 093

On an iOS 27.2 simulator the Super 8 and 16mm shooting-screen tests that allow the microphone failed at the first open of a new Film's camera.
After Allow, the screen showed "Camera unavailable.", which is the simulator's missing camera, and also "Camera paused. Saved captures are unchanged." with Resume Camera.
On an iPhone the same open would start the camera and then stop it behind that note.
This record names the cause, the change and what only an iOS 27 iPhone can show.
Every time below is read from the app's own log on the simulator, with tracing that is not part of the change.

## What iOS 27 changed

iOS 26 makes the app resign active while a camera or microphone question shows, and become active again after the answer.
The shooting screen pauses its camera when the app is inactive (`pauseForInactiveScene`), so `CaptureController.open` asks both questions before it takes its session request: the pause during the question finds no camera to stop, and the answer leads straight on to the camera starting.

iOS 27.2 keeps the app active while the question shows.
About 0.42 s after the app receives the answer, iOS sends `willResignActive` and then `didBecomeActive`, 18 to 20 ms apart.
By then the open has taken its session request and started the camera, so the pause stops the camera the open has just started.

The 16mm test's first open on the build before this change, with the times after the app received the microphone answer:

| After the answer | What happened |
| --- | --- |
| 0 ms | The open takes its session request, and the simulator's camera start fails with `configurationFailed` 10 ms later ("Camera unavailable.") |
| 421 ms | `UIApplication.willResignActiveNotification` |
| 435 ms | SwiftUI's scene phase becomes inactive, and `pauseForInactiveScene` suspends the backend |
| 441 ms | `UIApplication.didBecomeActiveNotification` |
| 472 ms | The backend reports `interrupted(applicationInactive)`, which sets "Camera paused. Saved captures are unchanged." |

Nothing resigned while the question showed.
The Super 8 test's open showed the same order.

The camera question at Load Film, earlier in the same test, was followed by the same pair 5 ms apart, and SwiftUI passed no scene phase change on for it.
How far apart iOS sends the two notifications decides whether the scene phase moves at all, which is why a pause after the question need not happen on every run.

Others report the same on iOS 27 in Apple's developer forums, in "iOS 27: app is not made inactive while the ATT prompt (or other permission alerts) is shown (FB25446786)" (https://developer.apple.com/forums/thread/855678).
Its logs show the resign 0.44 s after the answer on iOS 27.2 against the resign while the question shows on iOS 26.6; one reply reports the microphone question on an iOS 27.2 iPhone, 300 to 400 ms after the answer, and another the iOS 27.3 beta simulator.
Apple had not answered there when this record was written.

An earlier reading took the note for a late delivery of the deactivation the question caused while it showed.
On iOS 27.2 there is no such deactivation: the only one comes after the answer.

## The change

`AVFoundationCaptureAuthorizer` returns a camera or microphone answer only once iOS has finished with the question (`PermissionQuestionActivity` in `Packages/NativeAdapters`).
iOS has finished once the app has resigned active and become active again since the question was asked, in either order iOS uses: on iOS 26 both come before the answer, so the answer returns as before, and on iOS 27.2 the answer waits for the pair.
The watch reads UIKit's application notifications, not SwiftUI's scene phase, which does not pass on a pair 5 ms apart.
It starts before the question is asked, so a resign while the question shows is seen.

The wait ends after 2 s if the pair has not come, for an iOS that sends neither notification.
That is more than four times the 0.42 s measured here and the 0.3 to 0.44 s others report on iOS 27.
Only a question iOS shows waits: when access is already decided the answer returns at once.

The same authorizer asks the camera question at Load Film (`JournalModel.load`), whose Film is now written once the pair has passed, about 0.4 s later on iOS 27 after a first answer.
Nothing else changed: the shooting screen still pauses its camera when the app is inactive, with Resume Camera, and the Instant's reveal keeps its own exception (record 067).
The Photos and notification questions are asked elsewhere and do not go through this authorizer.

## What was checked

On an iPhone 17 Pro simulator with iOS 27.2 (24B8117), built with Xcode 27.3:

- The Super 8 and 16mm shooting-screen tests held sideways (`CaptureSidewaysUITests`) failed on the build before this change, each at "The microphone question does not leave the camera paused", with the screen as described at the top.
- With the change and the same tracing, both passed: the pair came while the authorizer waited, its pause moved the session request on before the open took it, and the open then took its request and ended on the simulator's missing camera with no interruption after it.
- Without the tracing, both tests passed ten times in a row each, with no retries.
- The whole `CaptureSidewaysUITests`, `MovieCapacityUITests`, `FilmStockUITests`, `LowStorageUITests`, `IntroductionUITests`, `JournalFlowTests` and the hosted `CaptureControllerIntegrationTests` passed once.
- `PermissionQuestionActivityTests` holds the iOS 27 order, the iOS 26 order and the 2 s bound with notifications the test posts; it failed with the wait returning at once and with a resign alone ending it, and passed ten times in a row as built.

CI runs the screen tests on iOS 26.5 and the hosted tests on iOS 26.2, where the question still makes the app inactive while it shows.

## What only an iOS 27 iPhone can show

The simulator has no camera, so no run here started one: the evidence is the order of the app's own steps, not a live viewfinder.
Whether the camera runs after a first Allow on an iOS 27 iPhone, and whether iOS 27 sends the pair after every question or only after some, are scenarios O01 and O02 in the physical plan (`manual-validation.md`).
