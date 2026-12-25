# Build Beside Boot 132

Every part of the validation waited for its new simulator to boot, and only then started to build the tests that run on it.
Neither step needs the other.

## What it cost

One full validation of 25 December 2026, read from the job logs on GitHub's three-core Macs:

| Part | Simulator's first boot | Build after it |
| --- | --- | --- |
| packages (the render tests in the simulator) | 288 s | about 42 s |
| harness | 297 s | 256 s |
| ui-text | 365 s | 157 s |
| ui-flows | 320 s | 202 s |
| app (the App Clip's screen tests) | 194 s | 230 s |

The harness and the app's two screen parts spent about nine minutes each before their first test.

The app part also booted its billing simulator before the first of the app's two builds, 606 s for the three.

## What changed

`start_building` in `Scripts/validate-local.sh` starts a build, the simulator boots beside it, and `finish_building` waits for the build.
The tests then run with `test-without-building`, from what that build made.
A build that fails ends the part before any test, and a build still running when validation stops is stopped with it.

The billing simulator boots beside the app's build for simulators.
It still boots first, so its update of trust data is over before the StoreKit suites need it (record 066).

Run whole, the app's screen tests and the App Clip's still build as part of their test run, since their simulator is already up by then.

## What it can save

At most the shorter of the two steps in each part: about 14 of the 308 Mac minutes of a full validation, and what the billing simulator's boot shares with the app's build.
The builds already ran beside a booted simulator, so the runner's 7 GB hold no more than before.
Its three cores are shared, so each step may take longer than it did alone.
