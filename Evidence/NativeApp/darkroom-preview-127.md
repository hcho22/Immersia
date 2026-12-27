# The Darkroom shows an edit without making its print 127

Every change in the Darkroom made the whole print, a JPEG of up to 12 megapixels, and decoded it again to show a picture of 1600 pixels.
Now the change is drawn on the photo itself, at the size the screen shows, and the print is made only where its bytes are needed.
On a 12-megapixel print a plain change takes 5 ms where it took 43, and one on a straightened print 5 ms where it took 207.
The saved print, every export and every stored file keep the bytes they had.

## What was slow

- `DarkroomView` asked `FilmProcessor.photo` for the print of each edit: read the master, apply the recipe to every pixel, encode a JPEG at quality 0.94, and decode it to 1600 pixels on the main actor.
- A straightened print cost five times more, since `straighten` renders the whole picture into a 32-bit float bitmap and draws it turned into a second one.
- In Adjust each of those pictures was made under the crop box, which covers it and shows the change itself.
- A Save made the print once more, and the photo view after it once again.

## What changed

- `DarkroomPhoto` (`Packages/RenderCore`) keeps the photo decoded at exactly the size the picture shows it at, and draws each recipe on it in one Core Image graph on one shared context.
  It uses the print's own `adjust`, `mount` and quarter turns; only the straightening is its own, an affine turn in the same graph instead of two float bitmaps.
- It decodes again only once a crop or a straightening changes how large the photo shows.
- `FilmProcessor` keeps that photo and the last print made while the Darkroom is open, so a closer look, a Save and the photo view after it make one print between them.
- `DarkroomView` shows the preview, makes the print for a zoom past the preview's pixels, and makes nothing under the crop box: the picture is made as another tool is chosen, and the crop box stands in until it is there.
- `NativePhotoRenderer.print` is as it was.

## What stays checked, and where

| Check | Before | Now |
| --- | --- | --- |
| The photo is revealed and its Film exists | `revealedAsset` in `photo`, at every edit | The same call in `preview`, `darkroomPrint`, `saveRecipe` and `photo`, before anything kept is used |
| The recipe is inside the Darkroom's limits | `validate` in `print` | The same call in `preview`, and in `print` for every print |
| An Instant master is card-sized | `requireCardSized` in `print` | The size is held to the card in `preview`, and `print` as before |
| A saved recipe is one that printed | `saveRecipe` prints, then stores | The same order; the print may be the one a closer look just made from the same recipe |

The kept photo and print are private copies in memory, never written anywhere.
Cancel, Save, a swipe down, a memory warning, a discard of the photo and the deletion of its Film let go of them.

## How it was measured

Both builds were optimized and ran in turn on an Apple silicon Mac with 24 GB that did other work too, commit `9ad6934` against this change.
A run opened the production repository and processor on a store both share: a synthetic 12-megapixel capture and a photograph, each developed by the Disposable, the Instant and the 6×6 on both Film Stocks, a front-camera capture, and a 24-megapixel capture.
Development holds a print to 12 megapixels, so the largest master is 4242 by 2828 pixels.
Each reading is the median of the runs with the lowest and highest beside it.

| Milliseconds from a change to its picture | Before | After | |
| --- | --- | --- | --- |
| Exposure, Disposable, 15 changes | 42.9 (41.0 to 44.7) | 4.7 (4.4 to 5.5) | 9 times |
| Exposure, 6×6 in color, 15 changes | 57.3 (56.1 to 71.6) | 6.6 (6.3 to 7.7) | 9 times |
| Straightened by 3 degrees, Disposable, 15 changes | 207.0 (203.3 to 234.1) | 4.6 (4.3 to 4.8) | 45 times |
| Straightened by 3 degrees, 6×6 in color, 15 changes | 209.6 (204.8 to 246.4) | 6.7 (6.2 to 6.9) | 31 times |
| Every edit at once, Disposable, 15 changes | 139.4 (137.2 to 145.7) | 5.4 (5.0 to 6.0) | 26 times |
| Dodge and Burn strokes an earlier build saved, Disposable, 15 changes | 51.9 (48.6 to 59.9) | 13.9 (12.3 to 15.4) | 4 times |
| Exposure after a rest of two seconds, Disposable, 7 changes | 43.4 (41.2 to 65.7) | 6.2 (6.0 to 15.8) | 7 times |
| Straightened, after a rest of two seconds, Disposable, 7 changes | 215.5 (211.3 to 238.5) | 6.2 (6.0 to 17.3) | 35 times |

Over all ten prints and every kind of edit, 168 pairs, the medians improved by 5 to 12 times for a plain edit or a crop, by 4 to 6 times for old strokes, and by 16 to 49 times for a straightened print.
The processor instructions of one change, a count that other work on the Mac does not move, fell from 372 to 66 million for exposure and from 2,753 to 69 million for a straightened print.

On the real screen, an iPhone 17 Pro simulator, ten changes of the exposure slider on the 12-megapixel print:

| Milliseconds | Before | After |
| --- | --- | --- |
| From the slider's end to the new picture, plain | 132.5 (112.5 to 134.6) | 22.0 (15.8 to 25.3) |
| From the slider's end to the new picture, straightened | 299.3 (282.5 to 302.9) | 20.2 (10.1 to 23.6) |
| The longest the main thread was away, plain | 53.0 (50.9 to 55.6) | 7.8 (4.9 to 9.4) |
| The longest the main thread was away, straightened | 47.7 (46.2 to 48.6) | 6.4 (3.2 to 9.9) |

## The bad conditions

Milliseconds, medians of seven runs on the Disposable's 12-megapixel print, plain and straightened by 3 degrees:

| | Plain before | Plain after | Straightened before | Straightened after |
| --- | --- | --- | --- | --- |
| Opening the Darkroom | 80.6 | 75.0 | 217.6 | 36.3 |
| Ten changes in a row, to the last one's picture | 250.8 | 9.6 | 2,018.3 | 10.1 |
| Cancel in the middle of a change, to nothing left running | 45.1 | 5.0 | 228.2 | 5.1 |
| A closer look right after a change | 72.1 | 79.6 | 244.4 | 256.2 |
| A Save after that look, to the photo view | 68.2 | 25.8 | 418.6 | 22.6 |
| A change, its Save and the photo view | 111.7 | 67.8 | 659.2 | 245.7 |

- **Slow cores.** At background priority on the Mac's efficiency cores, a stand-in for an old iPhone and not a measurement of one, ten changes in a row fell from 595 to 23 ms plain and from 5,335 to 32 ms straightened (five runs).
- **Worse: a closer look right after a change.** It takes 5 to 15% longer, because the print is now made after the preview instead of in its place.
  The preview is on the screen in the meantime.
- **A Save before the last change shows** cannot happen: Save stays off while a picture is being made, as before, and prints the recipe as it is at the tap.
- **A Film deleted from another screen** takes the kept photo and print with it, and a change made after that shows nothing.
- **Peak memory**, five changes in a row in a process of their own, five runs:

| Megabytes | Peak before | Peak after | Two seconds later, before | Two seconds later, after |
| --- | --- | --- | --- | --- |
| Exposure, Disposable | 134 | 111 | 26 | 22 |
| Exposure, 6×6 in color | 124 | 128 | 22 | 28 |
| Straightened, Disposable | 739 | 115 | 28 | 23 |
| Straightened, 6×6 in color | 662 | 133 | 24 | 29 |
| Every edit at once, Disposable | 456 | 124 | 17 | 29 |
| Under the crop box, Disposable | 135 | 112 | 27 | 22 |
| A tight crop, Disposable | 105 | 130 | 23 | 22 |
| A crop, 6×6 in color | 110 | 132 | 15 | 31 |

- **Worse: the peak of a cropped print**, by up to 25 MB, since a crop shows the photo larger and so decodes it larger.
- **Worse: the first second after a change.** Core Image holds its working memory for about a second after it draws, so the process then stands at 89 to 118 MB where a plain change left 16 to 27 MB.
  It lets go by itself, as the last column shows; `clearCaches` does not make it go sooner.
- An earlier form of this change kept the photo at its master's size and peaked at about 344 MB for a plain change, which is why the photo is decoded to the size it is shown at.

## The picture on the screen

The saved prints are the same bytes in both builds for all 168 pairs of print and edit.
The picture in the Darkroom is not the same bytes as before, since it no longer goes through a JPEG of its own.
Compared for the same 168 pairs in averages of 8 by 8 pixels, in levels of 255:

| | Median pair | Farthest pair | The old picture through one more JPEG alone, farthest |
| --- | --- | --- | --- |
| Light, mean over the picture | 0.26 | 1.11 | 0.38 |
| Light, the farthest block | 1.87 | 13.95 | 2.53 |
| Color, mean over the picture | 0.20 | 2.09 | 0.47 |
| Color, the farthest block | 1.44 | 15.71 | 3.88 |
| Shift of the whole picture, pixels | under 0.1 | 0.33 | 0.07 |

An unedited print, ten of the 168, shows the same picture as before to the pixel; the table is of the other 158.

- The farthest block in light is on the edge between an Instant's picture and its card, which lands a third of a pixel higher.
- The farthest blocks in color are on the synthetic capture, which is all grain in saturated colors; on the photograph the mean stays under 0.8.
- A straightened preview's grain is about 10% softer than the print's own screen picture.
- Its shorter side can come out one pixel longer or shorter than before; the view lays the picture out by the print's size, so nothing moves.

Six pairs of the photograph side by side, and the places where a pair differs most drawn eight times larger, showed no difference to the eye at the size of the screen.
The same straightened print photographed in the Darkroom on a simulator, in each build, showed none either: light 0.17 levels apart in the mean, 2.76 in the farthest block, and no shift.

## Tests

- `DarkroomPhotoTests` (`RenderCore`) holds every kind of edit on every Camera and Film Stock to the print's own picture, the print's size, the Instant's card, one decode for edits that show the photo at one size, and the refusal of a recipe outside the limits.
- `DarkroomPreviewTests` (`FilmRuntime`) holds the saved bytes, the one print between a closer look, a Save and the photo view, the letting go, the sealed check and a cancelled preview.
- `PrintZoomTests` (hosted) counts the prints a zoom makes.
- `PrintZoomWorkflowTests` (harness) shows a change made in Adjust on the next tool.

Each new or edited test was seen to fail on code it must reject, fifteen broken copies in all: among them a straightening the other way, an edit that reaches the Instant's card, a decode at every edit, a preview without the limits or the sealed check, a print kept for another recipe, a photo or print kept after a Save, a close, a discard or a deletion, a print made as the preview shows, and an Adjust that is left without a new picture.
Then the two package classes and the hosted test passed ten rounds in a row and the screen test three.
On the same version all of the `FilmPersistence` and `FilmRuntime` tests passed on the Mac, and the hosted tests without the two StoreKit suites, the `RenderCore` tests and the 70 screen tests of `PrintZoomWorkflowTests`, `PopulatedWorkflowTests` and `RetainedWorkflowTests` on an iOS 27.2 simulator.
The App Clip, which carries the same picture code, built.
On the Mac one `RenderCore` test failed with Xcode 27.3, `testAClipWithSeveralSecondsOfSoundDevelopsEveryFrameAndAllOfItsSound`, and it fails the same way without this change.

## What is not proven

- No physical iPhone was used: how fast a change shows on an old one, and that the memory warning comes and is answered there, are for a real phone.
- That Adjust makes no picture under the crop box is held by no count in a test, only by Save staying on.
