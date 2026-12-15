# Packages Part Margin 092

The packages part of Native validation ran past its 110-minute limit on CI, and GitHub cancelled it with nothing wrong in the change it was checking.
A rerun of the same commit then passed, so a pull request's check depended on which runner it drew.
This record names where the part's time went, what changed and what is still not shown.
Every number is read from GitHub's job and step times and the logs of the jobs named.
GitHub's Macs here are Apple silicon virtual machines with 3 CPUs and 7 GB (record 075).

## How long the part took

The part's successful runs took 37 to 82 minutes in October, 50 to 96 in November and 62 to 106 in December.
The v2 backend's tests and its server package joined it on 2026-11-23.
Five runs reached the limit, and in four of them a rerun of the same commit passed:

| Commit | Job (attempt) | Stopped at | Rerun passed in |
| --- | --- | --- | --- |
| 82b11cb | 137987642282 (1) | 110.9 min | 81.9 min |
| cf1f95c | 144753901255 (1) | 112.4 min | 105.5 min |
| ffd7781 | 151923188437 (4) | 111.3 min | 100.8 min (attempt 6) |
| 36aee99, a push to main | 152141891689 (1) | 111.9 min | not rerun |
| c0b5b0a | 152400252802 (1) | 112.2 min | 82.4 min |

The c0b5b0a pair, jobs 152400252802 and 152476480618 of run 49503624631, is read phase by phase below.

## Where the time went

The same commit's two runs, phase by phase, from the log's timestamps:

| Phase | Runner that passed | Runner that was stopped |
| --- | --- | --- |
| Booting the billing simulator, and the scripts' own tests beside it | 5.0 min | 8.5 min |
| `swift test` of each package and the Mac probes | 24.7 min | 35.5 min |
| The v2 backend's tests | 2.6 min | 3.0 min |
| The app's builds for simulators and devices, and the Release check | 12.5 min | 19.5 min |
| Booting and setting the iOS 26.5 simulator | 7.3 min | 8.7 min |
| RenderCore's tests in the simulator | 9.7 min | 16.7 min |
| The hosted app tests (`ImmersiaTests`) on the billing simulator | 17.8 min | stopped after 17.0 min |

The runner that was stopped was slower in every phase, by 1.15 to 1.7 times.
At the pace it kept in the other phases its hosted tests would have needed about 8 more minutes, about 120 in all, 1.45 times as long as the run that passed.
The hosted tests were 183 tests and 829 s of test time after a build of about 2 minutes; `CaptureSidewaysTests` took 442 s of it, `DevelopedPreviewsTests` 163 s and `DevelopmentStopTests` 105 s, and the StoreKit tests about 12 s.
So the stopped run was not building the StoreKit tests, as an earlier reading of its log said: the build had finished, and it was 14 minutes into the hosted tests.
Nor did the Release check take about 14 minutes by itself: most of that time was the two app builds before it, and the check's own Debug pass reuses the device build.

The mini-app part of the same run took 24.6 minutes, 22.7 of them validating (the App Clip's size check 4.3, its simulator 4.5, its screen tests 11 and a rerun of them 2.5).
The ui-flows part took 102.1, 102.8 and 107.6 minutes in runs 49503624631, 47367799516 and 47349790638, close to the same limit (see "Not shown").

## What changed

The app's builds, the Release check and the hosted tests moved from packages into the part that held the App Clip's checks, now named `app` (`Scripts/validation-parts.sh`).
The hosted tests build on what the simulator build leaves in `DerivedData/ValidationSimulator`, so the builds and the tests stay in one part.
The app part keeps the App Clip's size check and screen tests and runs, in order: the billing simulator's boot, the app's builds, the Release check, the App Clip's size check, the hosted tests on the billing simulator, the billing simulator's shutdown, and the App Clip's screen tests on the iOS 26.5 simulator.

The billing simulator still boots first, because trustd's first-boot trust data install held trust checks for about three minutes ending about ten minutes after its boot (record 066).
In the app part the builds and the size check take 17 to 25 minutes before the hosted tests start, past those ten minutes.
The billing simulator is shut down once its tests end, so the App Clip's screen tests share the runner's 7 GB with one simulator, as the screen tests of every other part do (record 075 read memory pressure at "warn" with one simulator).
Run whole, as on a Mac here, the hosted tests now run after the app's builds and before the screen tests rather than last.

A sixth part was not added: GitHub runs at most five macOS jobs of this repository's owner at once, so a sixth part waits for one of the five to end.
Runners are already short: on 2026-12-15 runs 49552070843 and 49552133642 of main had three and two parts wait 103 to 133 minutes without a runner before they were cancelled.
The 110-minute limit stays as chosen (record 080).

A pull request that changes only Markdown still runs packages alone, and that part no longer builds the app or runs its hosted tests, which Markdown cannot change (`Scripts/validation-scope.sh` keeps Markdown that Xcode bundles counted as code).

## What it should take

From the phases above and a job's few minutes of setup, packages takes about 52 minutes on the faster runner and about 75 on the slower one.
The app part takes about 50 to 55 minutes on the faster runner and 72 to 80 on the slower one.
Both leave 30 minutes or more under the limit on a runner as slow as the slowest one read.

## Not shown

- These are estimates from one pair of runners; the split's own times on CI are on its pull request's runs, and a slower runner than any read here can still come.
- The ui-flows part is within 2 to 8 minutes of the same limit on its slower runs, and nothing here changes it.
- Each phase's spread between runners is not explained; record 075 read the simulator's stalls, and this record read only times.
