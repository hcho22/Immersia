# The Age Question On iOS 27 101

`HostingUITests.testAPersonUnder16IsNotSignedUpAndStaysSignedOut` and `testSigningInMakesTheAccountAndDeleteAccountIsTwoTapsFromSettings` failed on an iOS 27.2 simulator and passed on CI's iOS 26.5.
Two separate things were wrong, one behind the other: the tests looked for the age question before it was there, and at times the steps of signing in left XCTest waiting for an animation that never ends.
Both are repaired in the tests, and the app is as it was.
Everything below was measured on new iPhone 17 Pro simulators on iOS 27.2 (24B8117) with Xcode 27.3 on an Apple M5 Pro.

## The question comes after iOS has answered

Group Film shows "Hosting needs an Account" at once, then asks iOS whether the person's region requires an age check, and shows a spinner where the birth month and year will be until iOS answers or three seconds pass (`AgeConfirmationView`).
On this simulator, which has no Apple Account, iOS does not answer, so the question comes three seconds after the title.
Both tests took the title as the sign that the question was there and looked for its button and its month once, with no wait.
The test beside them at the largest text size waited for the button and passed.
All three now open the question through one helper, `openAgeQuestion`, which waits for the button.

## A button that takes away a form with its keyboard up

With that wait in place the sign-in test still failed in 2 of its 9 runs, at its 3-minute allowance, and the under-16 test once took 2 min 24 s instead of 24 s.
Each time XCTest logged "App animations complete notification not received, will attempt to continue." right after the tap on Continue, with the next screen already up and still.
This is the animation stall of records [069](main-ci-flakes-069.md) and [074](main-ci-flakes-074.md), and `Scripts/rerun-tests.py` recognises it as that.
Record 074 could not repeat the stall outside CI; on these screens it repeats.

### What XCTest was waiting for

XCTest counts the app's UIKit animations up as each one is announced as started and down as each is announced as ended, and takes the app as still only at zero.
A scratch copy of the app, not in the repository, wrote down each of those announcements and repeated the way in.

- Continue closes the keyboard and replaces the form with the next screen in the same moment.
  Sign In, on the emailed code, does the same: the form is switched off while the server answers, which closes the keyboard, and the stand-in server answers at once.
- So the keyboard's closing animates the form's own views as they are taken away: of 35 to 37 animations at Continue 9 are cut short as the form leaves, and of 28 at Sign In 7 are, every time.
- iOS at times announces one, two or three of those as started twice within a tenth of a millisecond and as ended once.
- Every stall caught had such a double announcement, and no repeat without one stalled.

The count stays above zero from then on, so every later wait of that launch runs its full 60 seconds.
The app itself is not animating and not stuck, and a person sees nothing of it.
Why iOS announces one animation twice is inside iOS and was not found.

| Repeats | Animations cut short | Announced as started twice | Stalled for 60 s |
| --- | --- | --- | --- |
| 40 of the way to Continue, the app as it is, keyboard up | 9 in every repeat | 4 repeats | 4, the same ones |
| 12 of the way in to Load Film, keyboard up at Sign In, run while the app still had the repair of Continue described below | 7 in every repeat | 2 repeats | 2, the same ones |
| 24 of the way in to Load Film, the app as it is, keyboard closed before each button | none of a form's | none | none |

The first keyboard of a launch also has 14 animations cut short as it comes up, on iOS's own scroll edge effects, which are in no window then.
They start and end in one instant, and in 43 repeats none was announced twice.

### What changed

The tests close the keyboard with a return before Continue, Send Code and Sign In (`closeKeyboard`), so the form has finished moving when the button takes it away.

A repair in the app was tried first and taken out again.
With Continue not closing the keyboard itself, 40 repeats of the way to Continue had nothing cut short and no stall, but the keyboard vanished instead of sliding down, and Sign In still stalled in 2 of 12.
Nine other ways for the app to leave the form each lost the keyboard's slide or still cut animations short.
Nobody using the app meets this fault, so the app keeps its motion.

What the tests no longer show is a tap on Continue, Send Code or Sign In with the keyboard up, which is how a person on an iPhone taps Continue and Sign In, since the number pad has no return.
The largest-text test still checks that Continue clears the keyboard, and section V01 of [the iPhone test plan](manual-validation.md) goes through all of these steps on a real iPhone.

## Before and after

The seven tests of `HostingUITests` on an iOS 27.2 simulator, with no retries:

| Tests | Run | Result |
| --- | --- | --- |
| Before | The class once, light | 5 of 7 passed. The two tests failed at once: no `age-continue`, no `birth-month` |
| The wait only | The class once in light and once in dark | 13 of 14 passed. The sign-in test ran out of time in light |
| The wait only | The sign-in test, ten rounds asked | 6 passed, the seventh ran out of time and ended the run |
| The wait only | The under-16 test, ten rounds | 10 of 10 passed, one of them in 2 min 24 s |
| Both changes | The sign-in, under-16 and largest-text tests, ten rounds each | 30 of 30 passed: 29 to 30 s, 25 to 29 s and 36 to 40 s |
| Both changes | The class once in light and once in dark | 14 of 14 passed |

The three tests were also run against an app made to ask for the birth month and year only after 30 seconds, and against one whose keyboard comes back after a return.
Each test failed both times, at the helper's own check.

## What is not shown

This explains the stall where a form leaves with its keyboard up.
The stalls of records 069 and 074 were on the Darkroom as the iPhone was turned, where no keyboard is up.
Record 069 suspected that the Darkroom takes one arrangement away and builds another while the rotation's animations run, which has the same shape, but no animation was followed there.
Two more tests tap a button that takes a form away with its keyboard up, `GroupFilmUITests` and `MiniAppUITests` at the guest's name, and neither was measured or changed.
`Scripts/rerun-tests.py` and its two records are as they were.
