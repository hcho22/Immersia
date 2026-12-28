# Prints in Hand 140

A swipe in the photo view to a print without edits now shows it at once.
While a person looks at a print, the one after it and the one before it are read, decoded and held beside it, never more than these three.
A print with Darkroom edits is made as before, once it is swiped to, and is then held like the others, so the swipe back to it shows it at once.

## What was slow

- The photo view read, made and decoded a print only once it was swiped to.
- A 12-megapixel print without edits took about 110 ms to come and an edited one 320 to 380 ms, on slow cores 0.3 and 1.0 s.
- The print left stayed on screen until then, under the new page's number, so for that long the two did not belong together.

## The change

- `ReadyPrints` (`ReadyPrints.swift`) holds the shown print and the two beside it, each decoded to the screen's size.
  It makes the two one at a time, the next one first, each once, and then nothing runs.
- `ZoomablePrint` asks it for the print it is to show.
  A print in hand is shown at once, one on its way is waited for and not started again, and any other is made as before.
- `FilmProcessor.photoAhead` gives the print `photo` makes for a print without edits, which is its stored file read as it is.
  It takes the same turn on the processor and passes the same checks: a Film that is there and a revealed print that is not discarded.
  It refuses an edited print, any print while a Development, an export or a removal runs, and a print whose swipe has gone on before its turn came.
- Every held print goes, and one still being made is not kept, when the media changes in any way, the Film is hidden, a memory warning comes, the app goes to the background or the photo view closes.
  After any of these but a change of the media, none is made until the next print is shown, also when another Film's Development ends meanwhile.
- None is made beside the Darkroom, or at the camera's reveal, which swipes nowhere.
- A print that cannot be made ahead says nothing; swiping to it makes it as before, and its failure shows then.

No stored file, finished print or export changes, and nothing new is stored.

## Why an edited print is not made ahead

Making an edited print renders the whole of it, and a render that has begun cannot be stopped.
Both ways of doing that ahead were built and measured, and each costs a person something the swipe does not give back:

- Beside the processor's other work, a second whole print is in memory at once, and a third while an event's pictures develop.
  The package's tests on a Mac measured 472 to 490 MB for one print, 725 to 738 MB with one made ahead beside it, and 860 to 973 MB with an event picture too.
- On the processor's turn, whoever asks for another print meanwhile waits until the render ends.
  Swiping on to an edited print looked at for 700 ms then took about 6 ms in place of 113 to 354 ms.
  But the Darkroom opened 50 ms after such a swipe took 445.3 ms (434.1-451.3) in place of 315.1 ms (309.9-315.9) on the 6×6, and 477.4 ms (451.1-482.6) in place of 314.4 ms (312.2-323.4) on the Disposable, and 0.3 to 0.4 s longer on slow cores.

Reading a print without edits takes about a millisecond of that turn and no render, so nobody waits behind it, and its decode runs outside the turn.

## How it was measured

Release builds of the app's own photo view, from main and from the change, each with the same marks added, ran in turn on one iPhone 17 simulator with iOS 27.2, on an Apple silicon Mac that other work shared.
Both swiped through copies of the same Films of full-size 12-megapixel prints with the view's own swipe action.
The wait runs from the swipe until the main thread rests with the new print on screen.
Each number is the median, with the lowest and highest in brackets, of five runs unless it says otherwise.
"Edited" is an exposure, contrast, straightening and vignette edit on every print; "masks" adds a Dodge and a Burn stroke and, on black and white, sepia toning.
Two sessions measured it, and both are pooled where both ran a condition.

| Swipe on to a print, each looked at for 700 ms | Before | After |
| --- | --- | --- |
| Instant, unedited | 71.7 ms (51.9-73.7) | 5.9 ms (1.9-7.5) |
| 6×6, unedited | 110.4 ms (83.1-114.1) | 5.2 ms (2.9-7.7) |
| Disposable, unedited | 109.6 ms (95.0-113.7) | 6.4 ms (4.5-7.2) |
| Instant, edited | 108.3 ms (79.0-117.7) | 112.0 ms (80.1-117.8) |
| 6×6, edited | 324.2 ms (288.9-332.6) | 320.5 ms (288.9-328.7) |
| Disposable, edited | 340.0 ms (321.2-357.8) | 331.4 ms (301.6-341.7) |
| 6×6, masks | 335.1 ms (291.4-376.0) | 350.3 ms (296.0-368.6) |
| 6×6 black and white, masks | 322.8 ms (295.2-364.1) | 310.5 ms (283.7-359.4) |
| Disposable, masks | 355.9 ms (322.8-399.5) | 371.7 ms (321.0-416.2) |

| Swipe on to a print, each looked at for 200 ms | Before | After |
| --- | --- | --- |
| Instant, unedited | 70.0 ms (53.4-74.0) | 4.4 ms (2.1-6.2) |
| 6×6, unedited | 109.4 ms (82.5-111.4) | 3.5 ms (2.1-3.8) |
| Disposable, unedited | 109.2 ms (97.6-112.5) | 2.7 ms (1.4-3.9) |
| Instant, edited | 109.9 ms (80.6-116.4) | 113.2 ms (87.2-118.3) |
| 6×6, edited | 319.8 ms (297.3-355.1) | 315.6 ms (286.2-324.8) |
| Disposable, edited | 340.0 ms (305.3-360.1) | 330.6 ms (304.0-350.2) |
| 6×6, masks | 321.1 ms (300.6-366.3) | 342.8 ms (305.0-364.6) |
| 6×6 black and white, masks | 338.0 ms (287.7-354.7) | 321.0 ms (280.1-363.0) |
| Disposable, masks | 377.5 ms (330.5-398.8) | 373.9 ms (325.7-409.4) |

| Swipe back to the print just left, and on again, 700 ms each | Before | After |
| --- | --- | --- |
| Instant, edited | 112.0 ms (88.7-116.7) | 3.9 ms (1.9-5.8) |
| 6×6, edited | 323.6 ms (286.3-342.2) | 5.6 ms (2.4-6.6) |
| Disposable, edited | 340.9 ms (315.0-360.6) | 4.7 ms (3.0-5.9) |
| 6×6, masks | 344.6 ms (302.8-373.3) | 5.6 ms (2.7-7.0) |
| Disposable, masks | 368.9 ms (342.5-387.3) | 5.6 ms (1.2-6.3) |

Counts do not depend on the machine's load.
Six swipes across unedited prints asked for six prints before and waited for each; now they ask for none and six are made ahead.
Across edited prints six were made before and four are now, the two swipes back and on again finding theirs in hand.
A swipe on to an edited print takes as long as before: over 72 pairs of launches the change's four swipes on were 1.4 ms quicker at the mean, with a standard error of 1.7 ms.
The main thread's longest stretch of work in a swipe stayed between 2 and 7 ms at the median.

## Memory

| Highest use | Before | After |
| --- | --- | --- |
| Four swipes on, Disposable, unedited | 78.5 MB (78.5-78.6) | 81.7 MB (81.6-81.7) |
| Four swipes on, 6×6, unedited | 88.2 MB (88.2-88.3) | 91.2 MB (91.1-91.2) |
| Four swipes on, Disposable, edited | 494.9 MB (494.0-500.5) | 494.4 MB (493.8-495.0) |
| Four swipes on, 6×6, edited | 438.2 MB (436.2-438.7) | 437.3 MB (436.7-438.2) |
| The Darkroom 50 ms after a swipe, Disposable, edited | 491.8 MB (490.7-492.4) | 493.9 MB (492.7-495.9) |
| The Darkroom 50 ms after a swipe, 6×6, edited | 433.3 MB (432.9-435.4) | 435.5 MB (434.9-438.3) |
| The Darkroom while an event's pictures develop, Disposable, masks | 349.4 MB (349.1-353.9) | 353.7 MB (351.7-366.0) |
| 30 swipes and back, one every 50 ms, Disposable, unedited | 183.4 MB (167.3-185.4) | 122.0 MB (121.7-122.1) |

These are above what the app used before the photo view opened, and leave out the decoded pictures, which the simulator does not count as the app's own and an iPhone likely does.
With their files, three of them are 62 MB for a Disposable's prints and 88 MB for a 6×6's on the iPhone 17, where the view before held one, so up to 41 and 58 MB more.
The pictures are decoded to the screen's size, so on an iPhone 11, which has 4 GB of memory, the two more are about 19 and 26 MB, and on an iPhone SE (2nd generation), which has 3 GB, about 11 and 14 MB.
Across edited prints only the print just left is held beside the shown one, and it is the picture the view before still showed while the next was made, so the highest use does not grow there.
The Darkroom, an export or an event's Development that runs while three unedited prints are held has those two more pictures beside it, on top of its own 350 to 500 MB.
After a memory warning or the background the app holds none, and its count falls from 33.5 to 27.3 MB, where it is 27.1 MB before the change.

## Other work

| Condition | Before | After |
| --- | --- | --- |
| Darkroom 50 ms after a swipe, Instant, unedited | 133.4 ms (130.5-263.0) | 132.2 ms (129.1-136.2) |
| Darkroom 50 ms after a swipe, 6×6, unedited | 113.1 ms (111.3-113.3) | 111.7 ms (111.0-112.9) |
| Darkroom 50 ms after a swipe, Disposable, unedited | 92.7 ms (91.5-94.9) | 92.9 ms (90.0-95.8) |
| Darkroom 50 ms after a swipe, 6×6, edited | 470.5 ms (466.8-472.5) | 472.4 ms (466.9-483.9) |
| Darkroom 50 ms after a swipe, Disposable, edited | 488.1 ms (486.6-493.3) | 484.0 ms (481.5-501.2) |
| Another print 20 ms after a swipe, Disposable, unedited | 0.9 ms (0.8-1.0) | 1.4 ms (1.0-1.6) |
| Another print 20 ms after a swipe, Disposable, masks | 249.5 ms (237.9-251.5) | 245.4 ms (241.0-256.9) |
| Export of three prints 20 ms after a swipe, 6×6, unedited | 13.0 ms (13.0-16.3) | 16.6 ms (15.3-18.1) |
| Export of three prints 20 ms after a swipe, Disposable, unedited | 14.1 ms (13.6-18.2) | 18.1 ms (14.6-18.3) |
| Export of three prints 20 ms after a swipe, Disposable, masks | 929.0 ms (878.9-998.8) | 927.2 ms (905.0-936.5) |
| Swipes while an export runs, Disposable, masks | 348.1 ms (314.4-407.2) | 367.5 ms (315.8-470.7) |
| Swipes while an export runs, Disposable, unedited | 108.7 ms (98.5-110.4) | 100.9 ms (1.8-110.6) |
| Another Film's Development while a person swipes, 15 runs | 566.1 ms (503.2-668.9) | 567.9 ms (506.2-668.7) |
| An event's Development while a person swipes and opens the Darkroom, masks | 1,678.8 ms (1,655.4-1,687.2) | 1,691.6 ms (1,657.5-1,722.6) |

- An export that begins 20 ms after a swipe shares the phone with the decode of the print beside, and three unedited prints take about 4 ms longer, one unedited print about half a millisecond.
  No other condition is slower by more than its runs differ among themselves.
- While an export or a Development runs none is made ahead, so a swipe waits as before.
- The first Development an app makes after its installation also compiles its picture kernels, which took 0.8 to 1.3 s more here on either build.
  The build that made the Films had that behind it, so the Developments above are of apps that had both developed before.

| Quick swipes and the ends of a Film | Before | After |
| --- | --- | --- |
| 30 on and 30 back, one every 150 ms, unedited: another page's print on screen | 4,428.8 ms (4,414.1-4,446.6) of 9,000 | 0 ms |
| The same, one every 50 ms | 2,665.7 ms (2,661.4-2,667.7) of 3,000 | 2,547.5 ms (2,540.5-2,554.2) |
| The same, one every 150 ms, edited | 8,305.4 ms (8,272.5-8,346.8) of 9,000 | 8,304.0 ms (8,289.7-8,326.1) |
| The last print after 30 swipes, one every 150 ms, unedited | 86.7 ms (86.1-87.9) | 2.1 ms (2.0-2.2) |
| The last print after 30 swipes, one every 50 ms, unedited | 82.4 ms (82.2-85.7) | 83.2 ms (82.2-84.5) |
| The last print after 30 swipes, one every 150 ms, edited | 390.7 ms (384.2-420.9) | 405.0 ms (393.6-424.3) |
| The first print again after 30 back, one every 150 ms, edited | 414.1 ms (385.4-439.1) | 405.4 ms (399.1-413.2) |
| On, back and on again before a print can come, Disposable, unedited | 80.6 ms (79.9-83.0) | 55.6 ms (53.1-57.9) |
| The first swipe after the iPhone turned, Disposable, unedited | 109.3 ms (87.4-109.7) | 7.4 ms (7.2-8.0) |
| The first swipe after a memory warning, Disposable, unedited | 106.4 ms (104.3-108.6) | 102.2 ms (85.5-105.5) |

- Every run of swipes ended on its own page's print, held at most three, and then nothing ran.
- The first and the last print hold one neighbour, an only print none, and a swipe past the end keeps the print.
- After a memory warning or the background nothing was made until the next swipe, also as another Film's Development ended meanwhile.
- A Film deleted 2 or 30 ms after its photo view opened, while a print beside the shown one was being made, held nothing right after and left no file, five runs each.
  The deletion took 16.3 ms (10.9-18.5) and 11.3 ms (10.6-12.6), where it was 9.8 ms (9.4-19.9) and 10.0 ms (9.0-10.3).

## Slow cores

The app ran under the Mac's background policy, a stand-in for an old iPhone's slow cores and never a measurement of one, three runs each unless it says otherwise.

| Condition | Before | After |
| --- | --- | --- |
| Swipe on, 700 ms each, Instant, unedited | 176.6 ms (101.5-186.4) | 6.1 ms (3.5-6.8) |
| Swipe on, 700 ms each, 6×6, unedited | 314.0 ms (295.5-326.8) | 6.9 ms (4.4-7.2) |
| Swipe on, 700 ms each, Disposable, unedited | 322.5 ms (301.1-347.6) | 7.3 ms (4.7-8.2) |
| Swipe on, 200 ms each, 6×6, unedited | 311.6 ms (210.1-323.9) | 49.4 ms (3.3-79.7) |
| Swipe on, 200 ms each, Disposable, unedited | 309.7 ms (201.1-331.3) | 7.5 ms (4.4-106.5) |
| Swipe on, 700 ms each, 6×6, masks | 993.8 ms (969.3-1,015.3) | 978.0 ms (818.3-992.8) |
| Swipe on, 700 ms each, Disposable, masks | 1,082.6 ms (1,058.9-1,206.3) | 1,056.0 ms (899.2-1,084.8) |
| Swipe back to the print just left, Disposable, masks | 1,086.5 ms (1,057.6-1,278.3) | 6.8 ms (6.3-7.6) |
| Darkroom 50 ms after a swipe, 6×6, unedited, nine runs | 802.5 ms (680.4-1,044.6) | 776.7 ms (541.0-852.5) |
| Darkroom 50 ms after a swipe, 6×6, edited, nine runs | 1,522.1 ms (1,379.2-1,658.1) | 1,492.0 ms (1,066.8-1,588.1) |
| Darkroom 50 ms after a swipe, Disposable, unedited, nine runs | 345.1 ms (333.0-376.6) | 351.6 ms (339.0-372.4) |
| Darkroom 50 ms after a swipe, Disposable, edited, nine runs | 1,514.5 ms (1,450.6-2,064.0) | 1,516.5 ms (1,428.4-1,599.7) |
| Another print 20 ms after a swipe, Disposable, masks, nine runs | 717.0 ms (633.7-766.8) | 748.6 ms (544.5-822.4) |
| Export of three prints 20 ms after a swipe, Disposable, unedited, nine runs | 47.0 ms (44.1-48.2) | 48.9 ms (40.6-53.5) |
| Export of three prints 20 ms after a swipe, Disposable, masks, nine runs | 2,823.7 ms (2,740.6-3,102.9) | 2,856.7 ms (1,890.6-2,938.8) |
| Swipes while an export runs, Disposable, masks, nine runs | 1,041.8 ms (896.1-1,209.5) | 1,059.5 ms (845.0-1,238.5) |
| Another Film's Development while a person swipes, 21 runs | 1,785.8 ms (1,582.5-1,978.6) | 1,826.4 ms (1,499.9-1,996.4) |
| The last print after 30 quick swipes at six paces from 130 to 180 ms, Disposable, edited, 48 runs | 1,147.1 ms (762.2-1,649.6) | 1,263.2 ms (916.9-1,767.8) |
| The first print again after 30 back, the same, 48 runs | 1,147.7 ms (826.7-1,768.3) | 1,266.9 ms (831.3-1,731.9) |
| The last of five to eight quick swipes at random paces, the same, means of eight launches of 25 | 1,216 ms (1,080-1,443) | 1,232 ms (1,061-1,471) |

- The end of quick swipes across edited prints may be slower with the change here, and that is not proven.
  After 30 quick swipes the wait was 59 ms longer over twelve launches of each build, with a standard error of 43 ms, and it stayed with the change when the two builds swapped roles.
  The bursts at random paces, made for that question alone, gave 16 ms with a standard error of 20 ms.
  Both builds made the same prints in those bursts, and a swipe took 3.3 and 3.4 ms to reach the processor, so nothing in the code is known to cause it.
  About four times as many of these launches on a Mac with no other work, or the same swipes on an old iPhone, would settle it.
  On normal cores 18 runs at the six paces showed none: 14 ms quicker at the mean, with a standard error of 29 ms.
- No other condition here differs by more than its runs differ among themselves, except the swipes that are quicker.

## Tests

- `ReadyPrintsTests` counts which prints a stand-in is asked to make: each neighbour once and one at a time, never more than three held, one on its way waited for and never started again, none kept after a change or a letting go, none made again before the next print is shown, and none beside the Darkroom.
  Each of fifteen broken copies of `ReadyPrints` fails at least one of its thirteen.
- `JournalIntegrationTests` opens the photo view itself and reads from the files' access times which prints were read.
  Its seven cases fail on the view before or on a broken one: with the Darkroom, a memory warning, the background, a hidden Film, the closed view or the camera's reveal not passed on, or with a failed neighbour shown at once.
- `PrintAheadTests` holds `photoAhead` to the bytes of `photo` on every photo Camera, and to its refusals.
  Each of seven broken copies of `photoAhead` fails at least one of its four: one without the removal check, one that looks only at its own Film's work, one that runs beside any work, one that does not look again at its turn, one that makes edited prints too, one that gives an edited print without its edits, and one that gives sealed and discarded prints.

## Not proven

- Whether quick swipes across edited prints end later on slow cores, as told above.
- No iPhone was used.
  An iPhone's own memory use with three decoded pictures in hand, and how long an old iPhone takes to decode one, are known only from the counts and the stand-in above.
