# UI Flows Part Margin 096

The ui-flows part of Native validation took 102.1, 102.8 and 107.6 minutes in runs 49503624631, 47367799516 and 47349790638, 2 to 8 minutes under its 110-minute job limit.
One runner runs a part up to 1.45 times as long as another (record 092), so a slower runner could stop it the way packages was stopped five times.
It had not been stopped by the limit in any run read.
This record names where the part's time went, what moved out of it, what the change took on CI and what is still not shown.
Every number is read from GitHub's job and step times, the job logs and the result bundles of the runs named.

## How long the part took

| Successful jobs | Count | Shortest | Median | Longest |
| --- | --- | --- | --- | --- |
| October | 77 | 27.2 min | 52.4 min | 74.6 min |
| November | 29 | 57.9 min | 75.6 min | 100.3 min |
| 1 to 15 December | 41 | 65.0 min | 88.5 min | 107.6 min |
| 16 to 19 December | 33 | 74.9 min | 90.2 min | 100.8 min |

The part grew as the screen tests of v2's hosting, Group Films, Rolls and the introduction joined it.
In the runs from 16 December, when the app's builds and hosted tests left packages (record 092), the other parts took 26 to 43 minutes (packages), 38 to 56 (app), 72 to 99 (harness) and 70 to 101 (ui-text).

## Where the time went

Eight jobs, phase by phase, from the log's timestamps and the result bundles' names:

| Run | Job | Took | Setup | Simulator | Light run | Dark audits |
| --- | --- | --- | --- | --- | --- | --- |
| 47349790638 | 145099127875 | 107.6 min | 1.0 | 3.0 | 79.1 (a rerun of 7.2 in it) | 23.6 |
| 49503624631 | 152400252793 | 102.1 min | 1.9 | 3.2 | 68.5 | 28.1 (a rerun of 2.9 in it) |
| 49659948916 | 152955755289 | 100.5 min | 0.9 | 3.3 | 74.3 | 21.4 |
| 50217454681 | 154913223591 | 100.8 min | 1.1 | 2.8 | 73.0 | 23.5 |
| 50419752472 | 155567015923 | 85.5 min | 0.8 | 3.6 | 60.8 | 19.9 |
| 50381007204 | 155433709140 | 84.2 min | 0.9 | 2.2 | 60.1 | 20.5 |
| 50419486739 | 155566115338 | 76.2 min | 0.9 | 3.4 | 55.6 | 15.9 |
| 49817983134 | 153531665134 | 75.4 min | 1.0 | 3.1 | 52.2 | 18.7 |

Setup is the job's steps before validation, the simulator is booting and setting the iOS 26.5 simulator, and the job's last steps took 0.3 to 1.0 minutes more.

Inside the light run, from the result bundles of runs 50419486739 (the fastest above) and 50217454681 (the slowest of December 16 on):

| Phase | Fast | Slow |
| --- | --- | --- |
| The app's build for testing, to the first test | 6.3 min | 6.9 min |
| The simulator's warm-up in the first screen test class's setUp | 3.0 min | 2.4 min |
| `CaptureSidewaysUITests`, 15 tests | 22.5 min | 28.4 min |
| The other eleven suites, 47 tests | 22.5 min | 33.4 min |

The dark audits are the five suites of `dark_suites`, 29 tests run again in dark appearance without building, which took 15.8 and 23.0 minutes in the same two runs.
So the dark audits were a fifth to a quarter of the part, the one phase that needs nothing from the light run but its build.

## What changed

The dark audits moved from the end of ui-flows to the end of the app part (`Scripts/validate-local.sh`, `Scripts/validation-parts.sh`).
They still run without building, from `DerivedData/ValidationSimulator`, which the app part's hosted tests build into: a test build compiles every test target of the `Immersia` scheme, whichever tests `-only-testing` then runs.
The light run of ui-flows showed that, since it compiled the hosted tests' sources, which it does not run.
The app part now runs, in order: the billing simulator's boot, the app's simulator and device builds, the hosted tests on the billing simulator, its shutdown, the Release check, the App Clip's size check, the iOS 26.5 simulator's boot, the App Clip's screen tests and the dark audits.
The App Clip's screen tests come first on that simulator, so they still run where the full app has never been installed, as they did in a part of their own; the full app's install over an installed App Clip is the upgrade a person makes.
The dark session follows another session on the same simulator, as it followed the light run in ui-flows, so the simulator's first-session stalls (record 075) fall in the App Clip's session, and every session still makes its own warm-up.
Run whole, as on a Mac here, the dark audits now run after the App Clip's screen tests rather than before them.

The dark audits went to app and not to packages, which also has room, because a pull request that changes only Markdown runs packages alone, and the audits cannot fail on Markdown.
A sixth part was not added: GitHub runs at most five macOS jobs of this repository's owner at once (record 092).

## What it should take

Each job above without its dark audits, ui-flows takes 56.6 to 84.0 minutes, 26 minutes or more under the limit on the slowest runner read, whose 84.0 holds a rerun of 7.2 minutes.
Each app part of runs 49817983134, 50217454681, 50381007204, 50419486739 and 50419752472 with the dark audits of the same run, app takes 57.0 to 75.7 minutes.
The slowest app part read (55.8 minutes) with the slowest dark audits (28.1 with a rerun) would take about 84.
So both parts end about 25 minutes or more under the limit on runners as slow as the slowest read.

## What the change took on CI

The change's first run, 50446678513, passed every part, and no screen test was rerun in it.

| Part | Job | Took | Under the limit |
| --- | --- | --- | --- |
| ui-flows | 155655396611 | 64.0 min | 46.0 min |
| app | 155655396578 | 67.2 min | 42.8 min |
| packages | 155655396614 | 31.4 min | 78.6 min |
| harness | 155655396563 | 77.7 min | 32.3 min |
| ui-text | 155655396554 | 82.1 min | 27.9 min |

ui-flows took 0.7 minutes of setup, 3.6 to boot and set its simulator and 59.3 for the light run, with 0.4 of last steps.
In the light run the build took 5.9 minutes to the first test, the warm-up 2.6, `CaptureSidewaysUITests` 21.2 and the other eleven suites 27.6.
Its 62 tests passed but for the one expected failure of `LowStorageUITests`, a test that checks its audit still reports findings outside its exceptions.

The app part took 0.7 minutes of setup, 10.7 to boot the billing simulator and make the app's two builds, 24.5 for the hosted tests, the billing simulator's shutdown, the Release check, the App Clip's size check and the iOS 26.5 simulator's boot, 8.4 for the App Clip's screen tests and 22.0 for the dark audits, with 0.9 of last steps.
The hosted tests passed 184 of 184 and the App Clip's screen tests 6 of 6.
The dark audits ran without building, from the hosted tests' build, on the iOS 26.5 simulator after the App Clip's screen tests.
They passed 28 of 29 with the same expected failure, as in the four ui-flows runs read above, and took 21.9 minutes in their result bundle, within the 15.8 to 28.1 they took in ui-flows.

## Not shown

- One run with the change was read, on runners of one speed; a runner as slow as the slowest read above would take ui-flows to about 84 minutes and app to about 84, by the projection above.
- Runners slower than the slowest read can still come, and the ui-text part (82.1 minutes here, 70 to 101 before) and the harness part (77.7 here, 72 to 99 before) are as close to the limit and unchanged here.
