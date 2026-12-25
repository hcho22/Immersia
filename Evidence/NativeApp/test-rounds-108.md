# Test Rounds 108

A new or edited test ran ten times in a row before its pull request merged, whatever the test took.
A package or hosted test takes seconds, so ten rounds of it cost little.
A screen test takes from half a minute to three minutes, so ten rounds of a few of them hold the Mac for an hour or two.
`AGENTS.md` now asks for ten rounds of the quick tests and three of the screen tests, except where the change is meant to end a flake.

## What the rounds cost

The record of every heavy run on the project's Mac from 13 to 24 December 2026 was read on 24 December: 302 runs, up to 36.6 hours running.

| Kind of run | Runs | Hours running |
| --- | --- | --- |
| The same tests ten times or more, often with a first proof in the same run | 52 | 17.0 |
| Chosen screen or hosted tests, once | 56 | 7.8 |
| The whole gate or one of its parts | 24 | 7.4 |
| Pictures, films and demos | 14 | 1.6 |
| Everything else | 156 | 2.8 |

The hours are an upper bound, since 105 of the runs recorded no wait and count whole as running.
The finished ten-round proofs alone took about 10.2 hours, for 1,430 passes, and none of the 1,430 failed.
One proof held its place on the Mac for 135 minutes, and an unrelated build waited an hour behind it and was then given up.

At three rounds in place of ten the same proofs would have taken up to 7 hours less over the twelve days, if every one were a screen test.
Some were not, so the saving is less than that; the records do not split it.

## What is given up

Rounds find a test that fails now and then, and fewer rounds find it less often.

| The test fails | Three rounds see it | Ten rounds see it |
| --- | --- | --- |
| 1 time in 3 | 70% | 98% |
| 1 time in 7 | 37% | 79% |
| 1 time in 20 | 14% | 40% |

In the period read, rounds found something once: 3 of 21 passes of one screen test met the animation stall while a change meant to end a flake was being proved.
That is why such a change keeps its ten rounds.
A test that slips through three rounds still runs once in every validation of its part, on every pull request and on `main`, where a failure stops the merge; it is found later, by someone else's change.

Nothing here changes what validation runs, the two records that allow a rerun (`Scripts/rerun-tests.py`), or the rule that a failing round is diagnosed.
