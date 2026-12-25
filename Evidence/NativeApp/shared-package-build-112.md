# Shared Package Build 112

`Scripts/validate-local.sh` built and tested each Swift package and probe in a build folder of its own, without the optimizer.
The packages use each other, so `FilmDomain` was compiled nine times, `RenderCore` six times, and the tests that develop pictures ran in slow code.
They now share one build folder, `DerivedData/Packages`, and are built with the optimizer on and Swift's assertions kept.

## What it costs and saves

The twelve builds and eleven test runs of the script's Mac share were timed one after another on 24 December 2026, on the project's Mac (Apple silicon, Xcode 27.3), first as they were and then as they are now.

| | Before | Now |
| --- | --- | --- |
| Builds, all but the last | 149 s | 91 s |
| Tests | 199 s | 133 s |
| Both | 348 s | 224 s |
| Processor time of both | 469 s | 275 s |

The last build, `AssetReviewGenerator`, was not timed in the second set and is left out of the first one's row; it took 7 seconds before.
Other builds joined the Mac during the second set (a load average up to 148 against 5 to 15 in the first), so its times are high rather than low.

Three packages hold nearly all of the tests' time:

| Tests | Before | Now |
| --- | --- | --- |
| `RenderCore` | 73.7 s | 14.2 s |
| `FilmRuntime` | 80.9 s | 70.5 s, and 52.5 s in a quieter minute |
| `DevelopmentProcessExit` | 24.2 s | 17.5 s |

One folder without the optimizer builds the twelve in 39 seconds, against 156 apart.
The optimizer costs about 50 seconds of that back and saves more in the tests.
The most memory one build held went from 2.8 to 1.9 GB.
The twelve folders took 2.2 GB of disk together, and one folder without the optimizer 0.5 GB.

On CI's slower Macs the same steps took 5.3 to 5.7 minutes for the builds, 3.8 to 4.1 for `RenderCore`'s tests and 4.1 to 4.7 for `FilmRuntime`'s, in a packages part of about 35 minutes.
The seconds above suggest about five to seven of those minutes saved; the part's own times on the pull request are the measure.

## What is the same

- Every test runs: the same 149 of `RenderCore` and 87 of `FilmRuntime`, name for name, with the same results.
  The renders held to stored bytes and values, version 2's among them, are the same with the optimizer on.
- `-O` alone would leave out `assert` and `assertionFailure`; `-assert-config Debug` keeps them, and `precondition` is kept either way.
- The tests still build in the debug configuration, so `@testable import` and `#if DEBUG` read as before.
- A package tested by hand with `swift test --package-path Packages/<name>` builds in its own folder as before.

## What is given up

A failing test's backtrace names fewer lines, since the optimizer folds functions into each other; running that package by hand, as above, gives the full one.
The app itself ships optimized, so these tests now run closer to the code people run, and a fault that shows only without the optimizer is left to the app's hosted tests and screen tests, which are built without it.

## What was tested

`Scripts/Tests/test_validate_local.py` holds the folder and the three options on every package and probe.
The script was broken four ways, one at a time (a folder each, no optimizer, no assertions, a probe left out), and the tests failed each time.
