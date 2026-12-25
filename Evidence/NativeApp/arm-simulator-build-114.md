# Arm Simulator Build 114

The app part's first build, for any simulator, compiled the app and its packages twice: once for Apple silicon and once for Intel Macs.
The hosted tests that follow run on Apple silicon and reuse only that half.
The build now compiles for Apple silicon alone (`ARCHS=arm64` in `Scripts/validate-local.sh`).

## What it saves

Timed on 24 December 2026 on the project's Mac (Apple silicon, Xcode 27.3), each from an empty folder:

| | Both | Apple silicon alone |
| --- | --- | --- |
| The build | 43 s | 24 s |
| What it leaves on disk | 994 MB | 458 MB |

On CI this build and the device build after it take 11 to 12 minutes together, with the billing simulator's first boot inside them, so the share of this one is not known exactly.
The audit behind this change estimated one to four minutes a run; the app part's own time on the pull request is the measure.

## What is given up

Nothing builds the app for a simulator on an Intel Mac any more.
No build of the app that ships uses that half, and Xcode still builds it for whoever opens the project on such a Mac.

## What was tested

`Scripts/Tests/test_validate_local.py` holds the exact command and failed until its expected line said `ARCHS=arm64`.
