# Hosted Screen Waits 116

`CaptureSidewaysTests` puts about 272 shooting screens on the simulator, one after another, and measures where each part is.
Around each screen it slept two seconds: one for the screen to settle, half for a lens to show its controls and half for the screen to close.
That is 544 of the class's 638 seconds on CI, in every run of the app part, spent waiting on the clock.

The tests now wait for the screen instead.
`waitUntilStill` (`App/Immersia/Tests/HostWindowScene.swift`) goes on once the shooting screen is up and all its parts have been in the same place for six drawn frames in a row.
Every assertion is the same.

## Why frames and not seconds

A sleep has to be as long as the slowest runner needs, and every other run pays for it.
Drawn frames come late on a busy simulator, so the wait grows there by itself.
A screen that is not still within 30 seconds fails the test and says whether it kept changing or never appeared.

The Zoom Dial fades in, which its place does not show, so these tests turn animations off.

## StoreKit's tests now wait for themselves

In a new simulator's first ten minutes StoreKit's test server cannot sign a purchase (`main-ci-flakes-066.md`).
The slow screens used up that time before the StoreKit tests by accident.
Both StoreKit classes now hold until the simulator has been up for 11 minutes, before any test's allowance starts.
Where the builds and tests before them have already taken that long they do not wait at all.

## What it saves

On the project's Mac the class's 37 tests and the new one took 170 seconds, where the sleeps alone came to 544.
The wait for one screen takes about a tenth of a second there.

## Is six frames enough

For one run every screen was measured and pictured when the wait ended, and again two seconds later.
259 of 260 were the same, places and pixels.
The 260th came straight after a test that had stopped halfway, so its window was still turned sideways.
That test had waited 30 seconds for a shutter, which a complete Film does not show.
The wait now looks for the viewfinder and for the upright window every shooting screen has.
The stopped test's screens and the 30 of the test after it, 46 in all, then ran the same comparison without a difference.

## What was tested

- The changed class and the wait's first test ran ten times in a row: 380 test runs in 28 minutes, none failed.
- With the wait returning at once, the shooting screen's 37 tests still passed on the project's Mac. They measure a screen after drawing its picture, and the drawing lays it out. So the wait is there for a slower machine and for the pictures, and a test of its own holds it: `HostedWaitsTests` fails when the wait returns at once, and when the simulator's boot cannot be read.
- Those two tests passed ten times in a row as they ship.

## What is given up

A change that a screen makes on its own after six still frames would be measured by the old tests and missed by these.
The comparison above found none.
