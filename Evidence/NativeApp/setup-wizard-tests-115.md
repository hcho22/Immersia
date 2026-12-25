# Setup Wizard Tests 115

The eight tests of `Scripts/setup-v2-services.sh` are the slowest of the scripts' own tests, and most of their time went on starting processes.
Two changes take a third to a half of it away, with the same tests and the same assertions.

## What changed

- The wizard looked up a saved value with `grep` and `tail`, two processes each time, and one run looks up hundreds.
  `_existing` now reads the progress file in the wizard's own shell and still keeps the last line of a key.
- Each run of the wizard compiles the app's ServerConfiguration check, over a second each time.
  In the tests the first run still compiles it with the wizard's own command, and a later run with the same options and the same sources gets a copy of that build.

## What it saves

Four runs side by side on 24 December 2026 on the project's Mac, so they shared its load:

| | Elapsed | Processor time |
| --- | --- | --- |
| Before | 41 s | 38 s |
| The kept build alone | 37 s | 33 s |
| The lookup alone | 30 s | 25 s |
| Both | 27 s | 20 s |

These tests run in every packages part on CI and before every push that touches `Scripts`.

## What is given up

A compile that fails only on its second try, with nothing changed, would no longer be seen.
A changed source or option is compiled again, since the kept build is found by both.

## What was tested

- The wizard's tests passed ten times in a row.
- `_existing` was broken three ways, one at a time, and the tests failed each time: a key that matches any longer key it begins (one test), the key returned in place of its value (six tests) and an empty value for every key (six tests).
