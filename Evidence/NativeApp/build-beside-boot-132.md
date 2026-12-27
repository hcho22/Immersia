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

## The build does not name the booting simulator

The first version gave each build the id of the simulator its tests run on, and the two steps still ran one after the other.
In its run on GitHub's Macs the text-size part's build printed its first line 206 s in and the harness's 274 s in, about when each simulator was up.
Those Macs run Xcode 26.5.
On an 18-core Mac with Xcode 27.3 a build that names the booting simulator started within 3 s, as one for any simulator did, so the wait is not a rule of every `xcodebuild`, and its cause is not known.

A build for `generic/platform=iOS Simulator` did better on one of GitHub's Macs: a boot of 265 s and the app's test build, which takes 110 s alone, were both over after 313 s.
So the builds are for any simulator, with `ARCHS=arm64`, the one architecture a simulator's id chooses, and only the test run names the simulator.
For RenderCore both builds leave the same 56 files, but for the name of the `.xctestrun` file.

## What it saves

In that measurement the build shared 62 of its 110 s with the boot, since both want the runner's three cores.
The same share of the five builds above is about 8 of the 308 Mac minutes of a full validation, and the billing simulator's boot beside the app's build comes on top.

Two parts have since run this way on GitHub's Macs, and both passed.
The times are from the script's first line to the start of the first test session:

| Part | One after the other | Build naming the simulator | Build for any simulator |
| --- | --- | --- | --- |
| harness | 553 s | 503 s | 396 s |
| ui-text | 522 s | about 395 s | 472 s |

These are single readings, and a first boot alone takes 194 to 365 s, so one of them says little.
The two savings, 157 s and 50 s, are 1.7 minutes a part on average, which over five parts agrees with the 8 minutes above.

The builds already ran beside a booted simulator, so the runner's 7 GB hold no more than before.
