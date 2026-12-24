# The Age Question On iOS 27 101

`HostingUITests.testAPersonUnder16IsNotSignedUpAndStaysSignedOut` and `testSigningInMakesTheAccountAndDeleteAccountIsTwoTapsFromSettings` failed on an iOS 27.2 simulator and passed on CI's iOS 26.5.
Two separate things were wrong, one behind the other: the tests looked for the age question before it was there, and the app's Continue button at times left XCTest waiting for an animation that never ends.
Everything below was measured on new iPhone 17 Pro simulators on iOS 27.2 (24B8117) with Xcode 27.3 on an Apple M5 Pro.

## The question comes after iOS has answered

Group Film shows "Hosting needs an Account" at once, then asks iOS whether the person's region requires an age check, and shows a spinner where the birth month and year will be until iOS answers or three seconds pass (`AgeConfirmationView`).
On this simulator, which has no Apple Account, iOS does not answer, so the question comes three seconds after the title.
Both tests took the title as the sign that the question was there and looked for its button and its month once, with no wait.
The test beside them at the largest text size waited for the button and passed.
All three now open the question through one helper, `openAgeQuestion`, which waits for the button.

## Continue at times left an animation counted for good

With that wait in place the sign-in test still failed in 2 of its 9 runs, at its 3-minute allowance, and the under-16 test once took 2 min 24 s instead of 24 s.
Each time XCTest logged "App animations complete notification not received, will attempt to continue." right after the tap on Continue, with the next screen already up and still.
This is the animation stall of records [069](main-ci-flakes-069.md) and [074](main-ci-flakes-074.md), and `Scripts/rerun-tests.py` recognises it as that.
Record 074 could not repeat the stall outside CI; on this screen it repeats.

### What XCTest was waiting for

XCTest counts the app's UIKit animations up as each one is announced as started and down as each is announced as ended, and takes the app as still only at zero.
A scratch copy of the app, not in the repository, wrote down each of those announcements and repeated the way to Continue.
It caught the stall six times in 62 repeats, and all six are alike:

- Continue closed the keyboard (`yearFocused = false`) and replaced the form with the next screen in the same moment.
- So the keyboard's closing animated the form's own views as they were taken away: 35 to 37 animations began, and 9 of them were cut short as the form left.
- iOS announced one of those nine, or three of them, as started twice within a tenth of a millisecond and as ended once.
- No repeat without such a double announcement stalled.

The count stayed above zero from then on, so every later wait of that launch ran its full 60 seconds.
The app itself was not animating and not stuck.
Why iOS announces one animation twice is inside iOS and was not found.

### What changed

Continue no longer closes the keyboard itself.
The year's field goes with the form when the next screen replaces it, and the keyboard closes because its field has gone.
The form is no longer there to be animated, so nothing is cut short.
The button only works once a month and a year are given, and then always leaves the form, so there is no case where the keyboard would stay open over it.

| Repeats of the way to Continue | Form animations cut short | Announced as started twice | Stalled for 60 s |
| --- | --- | --- | --- |
| 40 with the app as it was | 9 in every repeat | 4 repeats | 4, the same ones |
| 40 with Continue as it is now | none in any repeat | none | none |

## Before and after

The seven tests of `HostingUITests` on an iOS 27.2 simulator:

| Code | Run | Result |
| --- | --- | --- |
| Before | The class once, light | 5 of 7 passed. The two tests failed at once: no `age-continue`, no `birth-month` |
| The wait only | The class once in light and once in dark | 13 of 14 passed. The sign-in test ran out of time in light |
| The wait only | The sign-in test, ten rounds asked | 6 passed, the seventh ran out of time and ended the run |
| The wait only | The under-16 test, ten rounds | 10 of 10 passed, one of them in 2 min 24 s |
| Both changes | The sign-in, under-16 and largest-text tests, ten rounds each, no retries | 30 of 30 passed: 28 to 29 s, 24 to 27 s and 35 to 36 s |
| Both changes | The class once in light and once in dark | 14 of 14 passed |

The three tests were also run against an app made to ask for the birth month and year only after 30 seconds: each failed at the helper's wait.

## What is not shown

This explains the stall on one screen.
The stalls of records 069 and 074 were on the Darkroom, where no keyboard is up.
Record 069 suspected that the Darkroom takes one arrangement away and builds another while the rotation's animations run, which has the same shape, but no animation was followed there.
`Scripts/rerun-tests.py` and its two records are as they were.
