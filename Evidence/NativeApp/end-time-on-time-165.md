# Event Shooting Ends on Time 165

The shooting screen of an event Roll now stops within about a second of the event's End Time however long it has been open, also where the iPhone's clock is set while it is open.
Before, it stopped on time only because of what else the screen draws, and a clock set back meant that it never stopped.

## What was suspected, and what was found

The screen waited once, with `Task.sleep` and no tolerance, for the whole time left, and looked at the clock once when that wait ended.
iOS ended such a wait up to 40 s late in a small app that draws nothing ([138](event-page-turns-138.md)), so a guest with the camera open was thought to go on shooting for as long.

That did not happen in the running app.
In the iOS 27.2 simulator, in Debug builds with a stand-in server and a stand-in camera, a guest joined an event and left the camera open with nothing touching the app:

| Camera open for | What the screen draws | Old wait, late by | New wait, late by |
| --- | --- | --- | --- |
| 51 s | As a guest has it | 0.04 s | - |
| 2 min 3 s | As a guest has it | - | 0.03 s |
| 2 min 7 s | As a guest has it | 0.09 s | - |
| 5 min 3 s, with no test attached | As a guest has it | 0.02 s | - |
| 5 min 8 s | As a guest has it | 0.08 s | - |
| 10 min 7 s | As a guest has it | 0.05 s | - |
| 2 min 7 s | The header's count held still | 0.60 s | - |
| 5 min 7 s | The header's count held still | 0.43 s | - |
| 10 min 3 s, with no test attached | Every count held still | At least 1.57 s | 0.00 s |

Each number is one run.
A first run was thrown away, since its test tapped the app just before the End Time and any touch may end a late wait.
In the last row a picture of the simulator was taken a second after the End Time: it shows the old screen still shooting, and the wait ended as the picture was taken, which may be what ended it.

So the old wait was on time by luck.
The header works out its count ten times a second, and that most likely wakes the app often enough for iOS to end the wait too.
Nothing said that the End Time depended on it, and a change to the header could have brought the 40 s.

## What was wrong

- An iPhone whose clock is set back while the camera is open never stopped: its one wait ended before the End Time on the new clock, and the screen gave up.
- An iPhone whose clock is set forward stopped only when the old wait ended, so it could be nearly as late as the clock had been behind.
- The header reads the clock for itself, so it said "Shooting ended" while the shutter still worked.
- The server refuses a picture taken after the End Time (`pictures.ts`, `afterEndTime`), and the app then removes it and says so.
  A guest would lose every picture taken in that gap, and its exposure.

An iPhone that sets its clock by itself seldom meets this.

## What changed

The screen waits at most a second at a time and looks at the clock after each wait.
A second's wait ends at most a tenth of a second late, so the stop depends on nothing else that the screen draws.
The header's count already does more work ten times a second.
`ShootingClock` holds the clock and the wait, so that a test can move them.

## Tests

Both are in `EventTurnTests` and open the real screen over the stand-in camera.
Nothing tested before that the shooting screen stops at the End Time.

- `testTheShootingScreenStopsAtTheEndTimeHoweverLongItHasBeenOpen` leaves it open for 10 minutes and for 6 hours, and sets the clock an hour forward and 5 minutes back, on a clock whose waits end as late as iOS may end them.
  The camera stops, the shutter goes, never early and within 1.2 s.
- `testAnOpenCameraStopsAtAnEndTimeTheHostMoved` opens the camera from the event's page, moves the End Time as a Host does, and waits for it on the real clock.

They passed ten times in a row.
Each was seen to fail with the behaviour it names broken:

| Broken on purpose | What failed |
| --- | --- |
| The old code, which takes no clock from a test | The first: the camera never stops |
| The old single wait, on the test's clock | The first: 60 s late after 10 minutes and after 6 hours, 56 minutes late with the clock set forward, never with it set back |
| One wait on time, and no second look at the clock | Both |
| A stop 5 s early | Both |
| The camera stops and the shutter stays | The first |
| The shutter goes and the camera runs on | Both |
| The page tells the shooting screen no End Time | The second |

The app's 300 hosted tests without the two StoreKit classes passed, and so did `CaptureSidewaysUITests` and `GroupFilmUITests`.

## Not shown

- No real iPhone was used, and neither was a real server.
  Scenario S05 of [the manual plan](manual-validation.md) has a guest's shutter go at a moved End Time.
- The clock was set only in the test, since a simulator takes its Mac's.

## Seen on the way, and not changed

- After the End Time the shooting screen still offers Resume Camera, its one bright button, though there is nothing left to shoot.
- A picture counts by the time it is saved, so one taken in the last moment before the End Time and saved after it is refused.
