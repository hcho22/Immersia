# Prints in Hand 140

A swipe in the photo view now shows its print at once.
While a person looks at a print, the one after it and the one before it are made and held beside it, never more than these three.

## What was slow

- The photo view read, made and decoded a print only once it was swiped to.
- An unedited 12-megapixel print took about 110 ms to come, an edited one 320 to 345 ms, and on slow cores up to 0.9 s.
- The print left stayed on screen until then, under the new page's number, so for that long the two did not belong together.

## The change

- `ReadyPrints` (`ReadyPrints.swift`) holds the shown print and the two beside it, each decoded to the screen's size.
  It makes the two one at a time, the next one first, each once, and then nothing runs.
- `ZoomablePrint` asks it for the print it is to show.
  A print in hand is shown at once, one on its way is waited for and not started again, and any other is made as before.
- `FilmProcessor.photoAhead` makes the print `photo` makes, byte for byte.
  It takes a turn on the processor only to read what to make, and is made beside the processor's other work, so nobody waits behind it.
- A print made ahead passes the checks `photo` makes: a Film that is there, a revealed print that is not discarded, its saved edits and its Film's print process.
  It is refused while a Development, an export or a removal runs, and it is not begun once the photo view has gone on.
- Every held print goes, and one still being made is not kept, when the media changes in any way, the Film is hidden, a memory warning comes, the app goes to the background or the photo view closes.
  After a memory warning or the background, none is made until the next print is shown.
- None is made beside the Darkroom, or at the camera's reveal, which swipes nowhere.
- A print that cannot be made ahead says nothing; swiping to it makes it as before, and its failure shows then.

No stored file, finished print or export changes, and nothing new is stored.

## How it was measured

Release builds of the app's own photo view, from main and from the change, each with the same marks added, ran in turn on one iPhone 17 simulator with iOS 27.2, on an Apple silicon Mac that other work shared.
Both swiped through the same Films of full-size 12-megapixel prints with the view's own swipe action.
The wait runs from the swipe until the main thread rests with the new print on screen.
Each number is the median, with the lowest and highest in brackets, of five runs of four swipes.
"Edited" is an exposure, contrast, straightening and vignette edit on every print; "masks" adds a Dodge and a Burn stroke and, on black and white, sepia toning.

| Print, looked at for 700 ms | Before | After |
| --- | --- | --- |
| Instant, unedited | 69.0 ms (47.0-74.6) | 5.8 ms (2.2-7.2) |
| Instant, edited | 111.6 ms (80.4-118.6) | 4.1 ms (2.2-7.1) |
| 6×6, unedited | 110.5 ms (83.2-116.0) | 4.5 ms (2.5-8.6) |
| 6×6, edited | 319.2 ms (296.3-333.5) | 4.7 ms (2.1-8.3) |
| 6×6, masks | 340.6 ms (318.2-367.1) | 5.8 ms (2.1-7.8) |
| 6×6 black and white, masks | 326.4 ms (309.2-355.2) | 4.8 ms (2.0-7.2) |
| Disposable, unedited | 110.4 ms (83.9-117.9) | 5.7 ms (2.6-8.0) |
| Disposable, edited | 344.9 ms (312.8-358.4) | 5.0 ms (1.5-7.2) |
| Disposable, masks | 370.4 ms (335.4-386.8) | 5.3 ms (3.1-7.4) |

| Print, looked at for 200 ms | Before | After |
| --- | --- | --- |
| Instant, unedited | 72.0 ms (48.0-78.1) | 4.0 ms (1.9-7.8) |
| Instant, edited | 114.0 ms (89.9-119.9) | 2.7 ms (1.4-6.3) |
| 6×6, unedited | 110.3 ms (89.5-118.9) | 3.8 ms (1.8-5.9) |
| 6×6, edited | 324.4 ms (304.0-427.0) | 82.6 ms (2.1-122.3) |
| 6×6, masks | 336.0 ms (318.4-359.3) | 88.5 ms (4.2-127.2) |
| 6×6 black and white, masks | 324.6 ms (285.0-371.5) | 77.6 ms (3.2-116.8) |
| Disposable, unedited | 107.8 ms (87.9-115.0) | 3.8 ms (2.1-6.2) |
| Disposable, edited | 341.0 ms (316.5-354.8) | 107.2 ms (3.0-134.5) |
| Disposable, masks | 361.4 ms (342.3-397.8) | 122.8 ms (2.2-152.1) |

Counts do not depend on the machine's load: before, four swipes asked for four prints and waited for each; after, they asked for none, and four were made ahead.
The main thread's longest stretch of work in a swipe stayed between 2 and 6 ms at the median.

A recording of the same six swipes on both builds shows the page's number change before its print without the change, and with it with the change.

## Memory

| Edited prints | Before | After |
| --- | --- | --- |
| Highest use while four 6×6 prints are swiped to | 437.8 MB (436.1-439.1) | 441.6 MB (440.4-442.0) |
| Highest use while four Disposable prints are swiped to | 495.4 MB (493.4-498.5) | 498.7 MB (498.3-500.2) |
| App at rest with a print shown, Disposable | 3.8 MB (3.7-3.8) | 7.1 MB (7.0-9.0) |

These are above what the app used before the photo view opened.
The three decoded pictures are 62 to 89 MB, which the simulator keeps mostly outside the app's own count; an iPhone may not.
After a memory warning or the background the app holds none, and its use falls from 36.5 to 29.5 MB, where it is 29.4 MB before the change.

## Worse than before

- **Two prints rendered at once.**
  A render cannot be stopped once it has begun, and nobody waits behind one made ahead, so a person who asks for another print in that moment has both made at once.
  The Darkroom opened 50 ms after a swipe to an edited print then reaches 740.5 MB (683.0-747.8) on the 6×6, where it was 435.4 MB (433.0-438.3), and 864.9 MB (858.4-872.3) on the Disposable, where it was 492.6 MB (491.8-494.2).
  Swiping on every 50 ms through edited prints reaches 917.1 MB (893.6-920.9), where it was 495.6 MB (495.4-499.7).
  Never more than one is made ahead at a time, so it does not grow past two.
- Opening the photo view makes up to two more prints than before, also for a person who never swipes.
- A swipe the other way, or a second one within the time a print takes, finds its print not made yet and waits for it as before.
- Work that begins while an edited print is being made ahead shares the phone with it, though it does not wait for it.
  Twenty milliseconds after a swipe, another edited print took 8 to 14 percent longer, and an export of three unedited prints 4 to 5 ms longer:

| Asked for 20 ms after a swipe | Before | After |
| --- | --- | --- |
| Another print, 6×6, masks | 210.1 ms (205.0-220.7) | 227.3 ms (222.6-249.3) |
| Another print, Disposable, masks | 243.9 ms (239.5-247.9) | 279.1 ms (263.6-288.9) |
| Another print, Disposable, unedited | 1.0 ms (0.8-1.0) | 1.2 ms (1.1-1.8) |
| Export of three prints, 6×6, masks | 819.6 ms (799.4-831.4) | 821.6 ms (796.7-850.7) |
| Export of three prints, Disposable, masks | 910.9 ms (888.4-940.4) | 929.7 ms (918.0-941.2) |
| Export of three prints, 6×6, unedited | 13.4 ms (13.3-14.5) | 18.1 ms (16.8-18.3) |
| Export of three prints, Disposable, unedited | 14.4 ms (14.1-16.3) | 18.6 ms (13.9-20.4) |

- Swipes that come faster than prints can be made gain nothing where they stop.
  Through a Film of 27 edited prints and back, thirty swipes each way, three of the four ends came later at the median, by 4 to 13 percent, though within each other's spread.
  The wait runs from the swipe that reached that end, and the way back began once the last print showed:

| Swipes | Print | Before | After |
| --- | --- | --- | --- |
| One every 150 ms, unedited | Last | 88.0 ms (86.8-91.5) | 2.2 ms (2.1-2.4) |
| One every 150 ms, unedited | First again | 88.3 ms (84.7-90.5) | 2.4 ms (2.3-2.5) |
| One every 50 ms, unedited | Last | 85.2 ms (82.9-86.9) | 84.7 ms (84.2-88.3) |
| One every 50 ms, unedited | First again | 85.1 ms (84.2-89.7) | 85.1 ms (83.4-88.8) |
| One every 150 ms, edited | Last | 421.0 ms (404.9-502.4) | 476.8 ms (380.3-524.0) |
| One every 150 ms, edited | First again | 445.7 ms (404.5-467.5) | 461.3 ms (368.2-501.3) |
| One every 50 ms, edited | Last | 453.1 ms (434.8-511.8) | 357.5 ms (331.4-525.8) |
| One every 50 ms, edited | First again | 435.1 ms (399.7-467.7) | 464.4 ms (338.5-519.8) |

- Where the way back began at once, one edited swipe every 50 ms, the view before never left the first print in all sixty swipes, so that print was already there at the end.
  Now it shows the second print on the way out, and the first comes back 236.9 ms (188.9-276.3) after the last swipe.

## Other conditions

| Condition | Before | After |
| --- | --- | --- |
| Darkroom opened 50 ms after a swipe, 6×6, edited | 475.7 ms (452.3-481.6) | 361.1 ms (337.0-375.1) |
| Darkroom opened 50 ms after a swipe, 6×6, unedited | 114.7 ms (113.9-116.3) | 117.7 ms (114.8-118.3) |
| Darkroom opened 50 ms after a swipe, Disposable, edited | 490.7 ms (465.7-508.4) | 353.6 ms (349.4-379.3) |
| Darkroom opened 50 ms after a swipe, Disposable, unedited | 96.3 ms (95.4-98.5) | 99.0 ms (96.1-101.3) |
| Darkroom opened 50 ms after a swipe, Instant, unedited | 152.2 ms (145.8-346.0) | 149.8 ms (147.6-159.5) |
| 30 swipes and back, one every 150 ms, unedited: another page's print on screen | 4,508.8 ms (4,448.8-4,538.4) of 9,000 | 0 ms |
| The same, one every 50 ms | 2,665.7 ms (2,665.5-2,676.9) of 3,000 | 2,552.4 ms (2,551.4-2,561.3) |
| The same, one every 150 ms, edited | 8,431.6 ms (8,291.8-8,460.7) of 9,000 | 8,228.6 ms (8,049.5-8,325.3) |
| The same, one every 50 ms, edited, waiting at the last print until it shows | 3,001.1 ms (3,000.2-3,001.5) of 3,000 | 2,950.2 ms (2,949.6-2,950.8) |
| First swipe after the iPhone turned, 3 runs | 110.9 ms (82.8-112.2) | 8.3 ms (5.5-9.6) |
| First swipe after a memory warning, 3 runs | 351.8 ms (334.9-354.1) | 345.4 ms (341.6-353.5) |
| Swipes while an export runs, 6×6, masks | 300.5 ms (283.8-376.5) | 303.2 ms (2.0-355.4) |
| Swipes while an export runs, Disposable, masks | 336.5 ms (311.8-388.6) | 335.4 ms (1.9-391.7) |
| Swipes while an export runs, Disposable, unedited | 110.4 ms (87.1-112.2) | 108.7 ms (1.8-112.5) |
| Swipes while another Film's four exposures develop | 85.8 ms (83.6-113.3) | 81.0 ms (1.4-86.8) |
| That Development | 616.5 ms (562.6-623.2) | 601.8 ms (569.7-1,358.6) |

- While an export or a Development runs none is made ahead: all four neighbours were refused beside an export, and two of four beside a Development that ended meanwhile, so a swipe waits as before.
- Every run of swipes ended on its own page's print, held at most three, and then nothing ran.
- The first and the last print hold one neighbour, an only print none, and a swipe past the end keeps the print.
- A Film deleted 30 or 150 ms after its photo view opened, while an edited print beside the shown one was being made, held nothing right after and left no file, three runs each.
  The deletion took 13.5 ms (12.0-15.4) and 9.7 ms (9.4-9.9), where it was 11.9 ms (10.5-20.4) and 16.4 ms (15.6-17.4).

## Slow cores

The app ran under the Mac's background policy, a stand-in for an old iPhone's slow cores and never a measurement of one, three runs each.

| Print | Before | After |
| --- | --- | --- |
| 6×6, unedited, 700 ms each | 278.8 ms (246.6-294.2) | 6.8 ms (4.2-8.8) |
| 6×6, edited, 700 ms each | 884.5 ms (736.4-925.5) | 89.7 ms (3.6-139.8) |
| Disposable, edited, 700 ms each | 910.5 ms (819.4-985.2) | 7.7 ms (3.9-200.2) |
| Disposable, masks, 700 ms each | 867.0 ms (626.1-961.8) | 75.7 ms (5.5-171.5) |
| Instant, edited, 700 ms each | 246.5 ms (219.1-267.1) | 7.0 ms (3.9-8.4) |
| 6×6, edited, 200 ms each | 583.2 ms (394.7-1,246.7) | 343.2 ms (3.8-561.8) |
| Disposable, edited, 200 ms each | 615.1 ms (569.7-1,006.5) | 332.5 ms (3.2-530.3) |
| Darkroom 50 ms after a swipe, 6×6, edited | 1,386.1 ms (1,330.1-1,444.6) | 974.8 ms (856.2-1,137.9) |
| Darkroom 50 ms after a swipe, 6×6, unedited | 624.3 ms (600.4-777.5) | 778.4 ms (654.9-779.7) |
| Darkroom a second after a swipe, 6×6, edited | 1,048.3 ms (931.8-1,067.4) | 1,053.0 ms (957.3-1,098.6) |
| Another print 20 ms after a swipe, Disposable, masks | 516.1 ms (483.7-576.4) | 653.7 ms (512.0-699.7) |
| Another print 20 ms after a swipe, 6×6, masks | 476.0 ms (433.2-491.5) | 517.7 ms (438.0-542.1) |
| Export of three prints 20 ms after a swipe, Disposable, masks | 2,223.4 ms (2,144.5-2,242.2) | 2,167.6 ms (2,042.3-2,176.9) |
| Swipes while an export runs, Disposable, masks | 788.0 ms (703.9-885.2) | 773.5 ms (3.1-888.5) |
| Swipes while another Film's four exposures develop | 236.4 ms (186.9-307.1) | 220.5 ms (6.5-248.6) |
| That Development | 1,329.4 ms (1,191.7-1,500.5) | 1,445.2 ms (1,404.1-1,462.2) |
| 30 swipes of 150 ms, edited, the last print | 1,219.4 ms (1,143.8-1,319.5) | 1,150.8 ms (1,011.2-1,200.3) |
| 30 back, edited, the first print again | 928.6 ms (905.9-1,750.0) | 1,103.3 ms (1,065.8-1,355.3) |

- Two of these are slower: the Darkroom opened over unedited 6×6 prints 50 ms after a swipe, by about 150 ms, and another edited Disposable print asked for 20 ms after a swipe, by about 140 ms.
- Those sixty swipes reached 879.8 MB (870.9-886.2), where it was 500.3 MB (500.3-504.4), for the reason above.

## Tests

- `ReadyPrintsTests` counts which prints a stand-in is asked to make: each neighbour once and one at a time, never more than three held, one on its way waited for, none kept after a change or a letting go, and none beside the Darkroom.
  Twelve broken copies of `ReadyPrints` each fail it.
- `JournalIntegrationTests` opens the photo view itself and reads from the files' access times which prints were read.
  The swipe's own case fails without the change, and each of the other five on a broken photo view: with the Darkroom, a memory warning, the background, a hidden Film, the closed view or the camera's reveal not passed on, or with a failed neighbour shown at once.
- `PrintAheadTests` holds `photoAhead` to the bytes of `photo` on every photo Camera with edits, and to its refusals.
  Each of its five fails on a broken copy of `photoAhead`: one without the saved edits, one that skips the revealed check, one that runs beside a Development and an export, one that keeps the processor's turn while it renders, and one that never looks whether it is still wanted.

## Not proven

- No iPhone was used.
  Whether an iPhone with 4 GB of memory, such as the iPhone 11, bears two 12-megapixel renders at once is not known.
- The time a person looks at a print, and how long an old iPhone takes to make an edited one, decide how often the next one is ready.
- A smaller decoded picture for the two prints beside the shown one was left out; it would take a little memory and time off, and would have to be decoded again on the swipe.
