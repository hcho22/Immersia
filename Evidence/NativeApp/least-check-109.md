# Least Check 109

The project's documents gave one command for every change, the whole of `Scripts/validate-local.sh`, and no smaller one for a smaller change.
`README.md` now has a table of the least to run for each kind of change ("The least to run for a change"), and `AGENTS.md` points to it.
CI still runs every part a change needs on every pull request, so nothing is checked less before a merge; what changes is what is repeated on the project's Mac before a push.

## What the whole script cost here

Every heavy run on the project's Mac from 13 to 24 December 2026 was read on 24 December.
The whole script or one of its parts ran 24 times, 7.4 of the 36.6 hours running.

- One pull request ran the whole script four times here: 74, 76, 71 and 48 minutes, side by side on several simulators.
  The last two versions differ in seven documents, which no build or test reads, and CI then ran the same five parts at the last one.
- The first of the four found one real fault, an Instant's flash that could turn off across its print, in the hosted `ImmersiaTests`, a 14-minute step.
  The table keeps that step for every change to the app's sources.
- Four parts side by side reached a load average of 787 with 10.4 of 11.3 GB of swap in use, and the run was stopped and started again two builds at a time.
- One change to the product site ran the whole script, 2.6 minutes, for a check that takes a tenth of a second.
- In the same pull request every small fix restarted the full set of proofs: 207 minutes for all the sets, 25 for the last, the one that proved the merged version.

Had CI alone carried the whole script for that one pull request, its Mac would have been free about 4.5 hours sooner.
Over a period like this one the saving is at most the 7.4 hours, less the hosted tests that stay.

## Where the times come from

| Step | Time | Measured |
| --- | --- | --- |
| The five document, name, map, site and parts checks | 0.06 to 0.17 seconds each | Timed for this record |
| The scripts' own tests | 60 to 96 seconds | One gate and once for this record, on a busy Mac |
| `swift test` with a cold build | `FilmDomain` 12 seconds, `MediaCatalog` 12, `RenderFixtures` 11, `EntitlementCore` 13, `NativeAdapters` 14, `ImmersiaServer` 14, `FilmPersistence` 17, `RenderCore` 86, `FilmRuntime` 99 | Timed package by package, Xcode 27.3 |
| The app's simulator build | 19 seconds | One gate |
| The hosted `ImmersiaTests` without the StoreKit suites | 826 and 835 seconds | Two gates |
| Screen tests | The harness 40 minutes, `ui-text` 39, `ui-flows` 37 | One gate, side by side |

The StoreKit suites need iOS 26.2: on iOS 27.2, the only runtime on that Mac, a purchase test ran out of time in all four gates and hung for half an hour in an earlier change.
A package's build and tests peaked at 1,700 to 2,897 MB with every compiler and test process counted.
Six earlier readings of 1,261 to 1,948 MB missed the processes that start a group of their own.
The size for an Xcode build and for one simulator's tests is an estimate, since the readings leave out Xcode's build service and the simulator.

## What is given up

A narrow run can miss a break in a screen nobody thought of, and CI then finds it, hours later when GitHub is short of Macs.
The hosted tests are the ones that caught such a break in the period read, and they stay.
