# Journal Pictures Near the Screen 123

A developed Film in the Journal or the Archive now loads its picture only while it is in sight or within one screen of it.
A picture whose view has gone is skipped before it is made, and never shows the failure triangle.

## What was slow

- `LooseColumns` lays out every developed Film at once, and each one asked for its first print as it appeared.
- `FilmProcessor` makes prints one at a time, so the circles in sight waited behind those of Films nobody could see, and filled last.
- Leaving the screen cancelled those requests, but `FilmProcessor.photo` never looked, so the next screen waited behind them too.
- Unedited masters are read faster than they are decoded, so hundreds of whole files waited in memory.

## The change

- `DevelopedFilmItem` (`JournalView.swift`) reads its place in the scroll view and holds a `RevealedPhoto` only within one screen of sight, and the plain circle otherwise.
  The layout, the rows and their order for VoiceOver are as they were.
- `FilmProcessor.photo` first checks whether its caller still waits, but only for a print with its saved edits, which is what a view asks for.
  A print with a recipe is always made, so a Darkroom Save finishes once started.
  Exports do not use it.
- `RevealedPhoto` and `ZoomablePrint` show the failure triangle only for a load that was not cancelled.

## How it was measured

Release builds of the app at commit 9ad6934 and of the change, each with the same time marks added, ran in turn on one iPhone 17 simulator with iOS 27.2, on an Apple silicon Mac that other work shared.
The seeded Journals hold 10, 100 and 500 developed Films, Disposable and 6×6 in turn, each first print a full-size master of about 3.4 MB.
"Edited" means that every first print has a saved exposure, contrast and filtration edit.
Each number is the median, with the lowest and highest in brackets, of five runs, or three where marked.
"In sight" is when the last of the six circles on the screen had its picture, in milliseconds.

| Journal | Step | Before | After |
| --- | --- | --- | --- |
| 500 edited | Opened, in sight | 32,566 (31,072-34,344) | 920 (895-977) |
| 500 edited | Back from a Film, in sight, 3 runs | 31,938 (31,734-37,788) | 802 (794-884) |
| 500 edited | A Film tapped half a second after opening, its last picture | 30,255 (29,408-35,640) | 441 (402-602) |
| 500 unedited | Opened, in sight | 1,614 (1,488-2,004) | 205 (197-313) |
| 500 unedited | Back from a Film, in sight, 3 runs | 1,467 (1,421-1,886) | 118 (109-137) |
| 100 edited | Opened, in sight | 6,452 (6,430-7,242) | 874 (863-964) |
| 100 edited | Back from a Film, in sight | 6,053 (5,893-7,041) | 784 (774-828) |
| 100 edited | A Film tapped half a second after opening, its last picture | 5,850 (5,757-8,358) | 467 (433-594) |
| 100 unedited | Opened, in sight | 357 (350-443) | 141 (133-189) |
| 10 edited | Opened, in sight | 874 (865-1,071) | 872 (860-932) |
| 10 unedited | Opened, in sight | 116 (114-162) | 116 (114-157) |

Counts and memory do not depend on the machine's load:

| Journal | Masters read on opening | Read | Peak memory after opening |
| --- | --- | --- | --- |
| 500 edited | 500, now 12 | 1,690.9 MB, now 40.6 MB | 275 MB (251-275), now 189 MB (188-189) |
| 500 unedited | 500, now 12 | 1,690.9 MB, now 40.6 MB | 1,967 MB (1,963-1,983), now 237 MB (236-240) |
| 100 unedited | 100, now 12 | 338.2 MB, now 40.6 MB | 481 MB (471-484), now 140 MB (136-143) |
| 10 | 10, still 10 | 33.8 MB | unchanged |

Without any marks, the two builds read 100 and 12 of 100 masters, counted from the files' access times.
Screenshots of a 100-Film Journal 5 seconds after launch showed six spinners before and six pictures after; at 20 seconds the two screens were the same in every pixel below the status bar.

## Worse than before

Before, every picture was in memory once the long load ended, so scrolling cost nothing more.
Now pictures load as they come near and are let go beyond that.

A test fling moved the whole list from one end to the other in 1.5 seconds and back.
Times are for the way to the end; the way back was alike unless given.

| Journal | Last circle in sight after the fling | Processor time of the fling | Median frame | Longest frame |
| --- | --- | --- | --- | --- |
| 100 edited, about 9,800 points | 0, now 486 ms (445-608) | 194 ms, now 2,408 ms | 16.7 ms, still 16.7 | 32.8 ms, now 32.7; back 17.3, now 32.8 |
| 100 unedited | 0, still 0 | 185 ms, now 3,741 ms | 16.7 ms, still 16.7 | 32.7 ms, now 32.8; back 18.3, now 32.4 |
| 500 edited | 0, now 650 ms (598-689) | 430 ms, now 3,064 ms | 16.7 ms, now 16.9; back 17.6 | 32.8 ms, now 40.2; back 18.3, now 41.7 |
| 500 unedited | 0, still 0 | 447 ms, now 14,052 ms | 16.7 ms, now 18.7; back 22.6 | 32.9 ms, now 42.4; back 17.6, now 49.4 |

- The fling through 500 Films passes a picture every 3 milliseconds.
  Peak memory reached 402 MB (358-415) there, against 1,967 MB before.
- A fling to the end half a second after 500 edited Films opened found its circles filled before, because the list asked for its last Films first; now they fill in 607 ms (594-697).
  Before, the rest of the list went on loading for 30,949 ms.
- Most of the added time is decoding 3.4 MB masters into small circles, which a smaller kept picture would remove.

## Slow cores

The app ran under the Mac's background policy from its launch, a stand-in for an old iPhone's slow cores and not a measurement of one, three runs each.

| 100 edited Films | Before | After |
| --- | --- | --- |
| Back from a Film, in sight | 17,657 ms (12,277-33,197) | 2,120 ms (1,535-2,291) |
| Films changed, in sight | 17,094 ms (12,078-20,487) | 2,115 ms (1,435-4,275) |

- Opening took 2,764 ms (1,947-3,879) after the change.
  Before it, two runs took 12,720 and 19,234 ms, and one was cut short by the measurement, which had stopped waiting for a slow picture.
- With 100 unedited Films the fling's frames were 117 to 217 ms before and 120 to 848 ms after, too scattered over three runs to say more than that scrolling got no smoother and may be rougher.
  In one of the three the first circles were not yet filled when the measurement ended.

## Tests

- `testTheJournalReadsOnlyThePrintsNearTheScreenAndLetsTheRestGo` counts which of 60 Films' masters the Journal reads on opening, at the end of the list and back at the top.
  It fails when every Film holds its picture, and when a picture is never let go.
- `testAPictureNoLongerWaitedForNeverShowsAsFailed` changes the Films while a picture waits its turn, for the thumbnail and the photo view.
  It fails when a cancelled load shows the triangle.
- `testAPrintNobodyWaitsForIsNotMadeAndAStartedSaveFinishes` fails when the skip is removed, and when it also stops a Darkroom Save.

## Not proven

- No iPhone was used.
  Scrolling a long Journal on an older iPhone, and whether iOS would have ended the app at 1,967 MB, are not known.
- A Journal whose Films are all bubbles, or all Movies, loads no pictures and gains nothing.
- Laying out 500 Films still takes the time it did before the first picture is asked for.
