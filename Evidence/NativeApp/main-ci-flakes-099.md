# Main CI Flakes 099

On 2026-12-19 the ui-text part of `main`'s Native validation failed at commit ea92aad (run 50506276836).
One test of 110 failed: `ContentSizeTests.testIntroductionTextAtAccessibilityExtraExtraLarge()`, with "Test exceeded execution time allowance of 3 minutes".
The other eleven introduction tests of the run took 37 to 68 s.
This record names what stopped it, shows the same stall made on purpose, and says what the tests now do about it.

## What the test waited for

The test launched the introduction and made its first drag, 100 points up the opening screen.
XCTest waits after each touch until the app's main run loop is idle, for at most 60 s.
That wait and the next one each ran out, with "App event loop idle notification not received, will attempt to continue.", so two minutes of the three went to them.
This is not the animation stall of records 069 and 074: that one is a different message from XCTest, and here the app answered every question about animations.
The app was not stuck either: between the two waits it answered every query about its elements.

## What stopped it

The simulator threw away the finger-up of that first drag, so the list stayed in the middle of a drag until the next one ended it.
The simulator's log and the app's own log of the run, in UTC:

| Time | What the log says |
| --- | --- |
| 16:03:36.009 | `backboardd`, the simulator's touch service, puts the finger down. It is the first touch of that launch |
| 16:03:36.474 | `backboardd`: `Event enqueue error:0xe00002e8 type:11`, then `#BKSendHIDEvent: IOHIDEventSystemConnectionDispatchEvent error:0xE00002E8 -- Digitizer event dropped`, about every 16 ms |
| 16:03:36.793 | The last of the 23 dropped events, the finger-up among them |
| 16:03:36.826 | The app takes its first event of the touch, 817 ms after the finger went down |
| 16:03:37.161 | XCTest asks for the main run loop to be idle, and no answer comes for the next two minutes |
| 16:05:40.862 | The app, as the next drag's touch arrives: `<UIScrollViewPanGestureRecognizer ...> is blocking its subgraph for 124.01010458399999 seconds` |
| 16:05:41.766 | The main run loop is idle again |

`0xe00002e8` is IOKit's `kIOReturnOverrun`: the queue that hands touches to the app was full.
A finger that is down sends an event about every 16 ms, moving or still, and the drag's 56 events came to 23 more than the queue took, so it holds about 30 of them, half a second of a finger that is down.
The drag lasted 0.78 s, and the app took nothing for the first 0.82.
Why the app was that late is not shown.
Its main thread answered XCTest's queries for the first 0.14 s of it, so the touch was waiting while the app was awake, and the app logged nothing for the 0.68 s after that.

## Who is exposed

In the same run's ui-text simulator log, the touches the app took late were first touches of a launch:

| Touch | Count | Median | 90% within | Longest |
| --- | --- | --- | --- | --- |
| The first of a launch | 115 | 11 ms late | 34 ms | 817 ms |
| Every later one | 695 | 3 ms | | 33 ms |

These are one run's numbers: a run that passes keeps no simulator log, so no other run could be measured this way, and only one touch in it was late enough to fill the queue.
A tap lasts 0.07 s and sends a few events, so it ends long before the queue is full.
What loses its finger-up is a longer touch that begins a launch.
Reading the first touch after every launch in the activity logs of the run's ui-text, ui-flows, app and harness parts, three launches began with a drag: the introduction at AccessibilityXL, AccessibilityXXL and AccessibilityXXXL, whose opening screen has to scroll before anything on it is tapped.
Every other launch began with a tap or a press, or had no touch at all.

The eleven other complete ui-text runs read, from 2026-12-18 and 2026-12-19, have no idle wait that ran out, and their longest introduction test took 58 to 123 s.
So it is one run in twelve.

## Made on purpose

One new iPhone 17 Pro simulator on iOS 27.2, Xcode 27.3 on an Apple M5 Pro, and the test as it was at ea92aad.
As the introduction's first finger went down, the app's process was stopped for 1.0 s (`SIGSTOP`, then `SIGCONT`), so it took that touch late as on CI.
`backboardd` logged the same two errors from 0.40 s after the finger went down and dropped 28 events, the finger-up among them.
XCTest logged "App event loop idle notification not received, will attempt to continue." after 60 s, and the next drag began 90 s after the first.
The app then logged that its `UIScrollViewPanGestureRecognizer` "is blocking its subgraph for 90.20555225 seconds".
So a late app alone makes the whole stall, with nothing else wrong.

## What changed

`scrollUp` in `UITestSupport.swift` takes how long its finger stays still before it lifts, 0.3 s as before unless a test says otherwise, and the introduction's opening step passes `launchDragHold`, 1.5 s.
The simulator still drops events when the app is late, but a finger that is down goes on sending them, so once the app has caught up the rest arrive in order, the finger-up with them.
The drag's finger is down for 1.98 s in all, so it covers an app that is up to about that late, 2.4 times what CI showed; a later one can still fail the test.
It is the same answer as the harness's `dragThumb(to:)` (record 072) and `flipSwitch()` (record 069): one touch, held long enough, never a second one.
The opening step makes 2 to 4 of these drags at each of the three largest text sizes, 10 in the part, so the longer hold adds about 12 s to the part.
Only the tests changed; the app and every measurement are as before.

Not done, and why:

- A tap ahead of the first drag would also spare the drag from being the first touch, but XCTest goes on as soon as the main run loop is idle, and on CI that loop answered while the first touch was still waiting, so the drag could have begun before the app took anything.
- `Scripts/rerun-tests.py` is as it was: it reruns a test for two records only, and this is neither of them. A stall like this one still fails the part.
- Why the app took the touch 0.8 s late was not found.

## Before and after

The same simulator, the same test and the same 1.0 s stop of the app as in "Made on purpose":

| Test | App stopped for | Events dropped | Finger-up | Idle wait that ran out | The test took |
| --- | --- | --- | --- | --- | --- |
| Before | 1.0 s | 28 | dropped | one, the list 90 s in mid-drag | 131 s |
| Before, again | 1.0 s | 28 | dropped | one, the list 69 s in mid-drag | 110 s |
| After | 1.0 s | 39 | arrived | none | 43 s |
| After | 1.7 s | 79 | arrived | none | 42 s |

How long the list stays in mid-drag differs from one stall to the next: 124 s in the CI run, 69 and 90 s here.

The test before the change stalled here and still passed, since this Mac runs the changed test in 42 to 43 s and CI took 57 to 86 s for it in the eleven runs without a stall.
So the changed test was also run under XCTest's shortest allowance, 1 minute, with the same 1.0 s stop: with `launchDragHold` set back to 0.3 s it lost 28 events and failed with "exceeded execution time allowance of 1 minute", and with 1.5 s it lost 37 and passed in 42 s.
