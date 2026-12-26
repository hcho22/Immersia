# Screen Test Pauses 118

Before each drag, `scrollUp` asked XCTest for the window's frame and for the keyboard, to start the drag above it.
One ui-flows run on CI asked for the keyboard 591 times, about 0.22 seconds each: 2.2 minutes.
A scroll drags many times and nothing in it opens or closes the keyboard, so the answer is the same each time.

`scrollUp` now asks once for each scroll.
`scrollUpUntilWhole` hands `tapWhole` the bottom edge it already worked out.
The drags themselves are the same: same start, same distance, same hold.

## What it saves

Read from the logs of the same five tests run before and after on one simulator, one after the other:

| | Before | After |
| --- | --- | --- |
| Questions about the keyboard | 73 | 29 |
| Time for the five tests | 184 s | 177 s |

That is about 7 seconds in 3 minutes, on a Mac where one question takes well under the 0.22 seconds it takes on CI.
On CI the ui-flows part should lose most of its 2.2 minutes of these questions, and ui-text and the dark audits scroll through the same helper.

## What was tested

The five tests are the ones that scroll most: the low storage warning at the largest text size, loading a Film with it showing, the catalog and landscape Settings at the largest text size, the audit of the Super 8's Load screen, and hosting a Group Film, which types.
Each passed after the change, and then three more times in a row.
The logs name the same 45 drags in the same order, from the same points and as long.
The fifteen tests of the shooting screen also passed with it.
The other screen tests that scroll are left to CI.
