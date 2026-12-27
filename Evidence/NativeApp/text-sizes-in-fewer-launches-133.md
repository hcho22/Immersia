# Text Sizes in Fewer Launches 133

`ContentSizeTests` is all of the ui-text part of Native validation, about 70 of the 308 Mac minutes of a full run.
It measured the audited screens at 12 text sizes in 110 tests, each with its own launch of the app and its own way to the screen.
Several of those launches went to the same screen at the same size: a Load screen at one size was opened by up to six tests, and landscape Settings by two.

## What changed

One launch measures at one size what several did.
The tests are 62 where they were 110, and every element is still measured at every size.

| Tests, one per text size | They take the place of |
| --- | --- |
| `testSuperEightLoadScreenText` | the Super 8 screen's details, and its title, access and action rows, which were three more tests at the largest size |
| `testFilmStockLoadScreensText`; at the two largest sizes `testSixBySixLoadScreenText` and `testSixteenMillimeterLoadScreenText` | the 6×6 and 16mm black-and-white tests, and the 16mm screen's own |
| `testJournalCatalogAndLowStorageText` | the Journal and catalog tests, and the low-storage warning's |
| `testLandscapeSettingsText` | the top and bottom halves of landscape Settings |
| `testIntroductionText` | itself, unchanged |

The tests were split when a long one could run past the 3-minute allowance.
Record 097 has since made the measuring itself faster, so the longest merged test takes about as long as the longest did before.
The 6×6 and the 16mm stay apart at the two largest sizes for the same reason: together they took 74 seconds at the largest here, which is over two minutes on CI.

The merged low-storage test launches with the free-space reading set just under 2 GB for the Journal and the catalog too.
Neither reads it, and their measurements are the same with and without it.

No product code changed, nor did the measuring or any assertion.

## What was checked

On an iPhone 17 Pro simulator with iOS 27.2, on an 18-core Mac, without the introduction's 12 tests:

| | Tests | Time | Longest test |
| --- | --- | --- | --- |
| Before | 98 | 30.3 minutes | 57 seconds, the lower half of landscape Settings |
| Now | 50 | 22.7 minutes | 62 to 66 seconds, landscape Settings |

All three rounds of every changed test passed.
In each of them the 768 measurements that the suite records, 64 elements at 12 sizes, have the same text height as before, to the pixel, and the same frame size, but for rounding past the twelfth decimal.

Then the same tests ran on an app with one text cut short on each kind of screen: a Load screen's look line, the low-storage warning and a line in Settings.
Each kind of test ran at two neighboring sizes, since the check is that text grows from one size to the next, and in every pair a test failed and named the cut text.
A first cut in Settings, 24 points tall, failed nothing: it left one whole line, which still grows.
Cut to 12 points it failed.

On an iPhone SE (3rd generation) simulator, which CI does not use for this suite, the landscape Settings tests at the two largest sizes run out of time, before this change and after it.

## The time on CI

The ui-text part took 61.2 minutes on GitHub's Macs with the 62 tests, and 74.2 with the 110 tests on the same evening, 18% less.
That is one run of each; the setup before the tests took about as long in both, 3.8 and 3.2 minutes.
The part's median with the 110 tests was 69.5 minutes over the week before, which 18% brings to about 57.

The next day the part took 72.2 minutes with the 110 tests and 66.3 with the 62, 8% less.
Both pairs show a shorter part, but two pairs do not say by how much, since one of GitHub's Macs has taken 1.45 times as long as another (record 092).
