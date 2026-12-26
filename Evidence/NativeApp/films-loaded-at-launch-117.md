# Films Loaded At Launch 117

The fifteen tests in `CaptureSidewaysUITests` are about the shooting screen, and each began with the same steps by hand: Start a Film, find the Camera, fill in the Load screen, Load Film.
On CI those steps took 10 to 21 seconds a test, and 36 to 67 at the largest text size, where the catalog and the form are many screens long.

They now launch with `-ImmersiaDebugLoadedFilm <Camera id>`, which loads the Film through the same `JournalModel.load` the Load screen calls.
It works in a Debug build only, and only on an empty Journal.

## What still loads by hand

The tests of the Journal, the catalog, the Load screen, the Movie Cameras' microphone question at Load and the 6×6's focus still tap through every step.
So a broken catalog or Load screen still fails a test.

## What it saves

Three of the tests, before and in three rounds after, on one simulator of the project's Mac:

| Test | By hand | Loaded at launch |
| --- | --- | --- |
| The Disposable's focus switch | 36 s | 29 to 31 s |
| The Super 8's microphone question | 74 s | 35 to 37 s |
| The Disposable at the largest text size | 62 s | 38 to 40 s |

Eight of the fifteen tests run at a larger text size, where the saving is greatest.
For the whole class on CI the estimate is 4 to 8 minutes a run, from the times above less the launch that takes their place.
The times after also hold the small saving of `screen-test-pauses-118.md`.

## What is given up

The fifteen tests no longer load a Film by hand fifteen more times in the same run.

## What was tested

All fifteen tests passed, and then three more times each without a failure, 29 to 42 seconds a test.
With the app made to ignore the argument, both tests tried failed at the launch, where the helper asserts that a Film loads.

`Scripts/verify-release-excludes-testing-unlock.sh` looks for the new names, so a Release build that held the argument would fail validation.
