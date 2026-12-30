# Album Squares 162

In a revealed Group Film's album, every picture now stays inside its own square whatever its shape, in the app and in the mini-app.
Its number and its tap area are on that square, and the page's text keeps its place when the album appears.
[Event Page Turns 138](event-page-turns-138.md) saw both faults on the way and left them.

## What was wrong

The picture's own shape sized its square.
The album asked each picture to fill a square and then clipped it, but a view that fills a square is as large as the picture that fills it, so the clip was as large as the picture too.

The album ran in Debug builds on an iPhone 17 simulator with iOS 27.2, with seven of the introduction's photographs: three wide, two square, one upright and one Instant print on its white card.
Its columns are 119.3 points wide.

| | Main at `091a0fd1` | With the change |
| --- | --- | --- |
| A wide picture | 159.3 by 119.3 points, 20 points past each side | 119.3 by 119.3 points |
| The upright picture | 179.3 by 269.0 points | 119.3 by 119.3 points |
| The Instant print | 179.3 by 218.0 points, partly off the screen's right side | 119.3 by 119.3 points |
| The square picture in the same row as those two | 179.3 by 179.0 points | 119.3 by 119.3 points |
| The Instant print's number | White on the white card | White with a dark shadow |
| Taps 4 points inside a square's edge, of five | Four opened the neighbour's picture | All five opened the square's own |
| Title's left edge, waiting then revealed, in the app | 20.7 then 16.0 points | 16.0 then 16.0 points |
| The same in the mini-app | 26.7 then 16.0 points | 16.0 then 16.0 points |

The app and the mini-app gave the same frames and the same taps.
A wide picture spills too, so on main an album with no upright picture also opened the wrong one near a square's side.

The text moved because the page's column was only as wide as its longest line and was centred in the scroll view.
The album is as wide as the screen, so the column went to the margin when it came in.

## What changed

- `GroupAlbumSection` lays an empty square out first and draws the picture over it, so the picture has no say in the square's size.
- The square is also the button's shape.
  Clipping cuts only what is drawn: without this, the part cut off still takes the neighbours' taps.
- The number has the dark shadow that the web album's numbers have.
- The event page's column is as wide as the screen from the start.
- The Debug stand-in server's album has an upright white picture among its wide ones, where all were wide.

At the largest accessibility text size the squares, the taps and the title's place are the same as at the default size.

## What holds it

- `testTheRevealedAlbumShowsEveryPictureInOrderWithANumberedGap` in `GroupFilmUITests` reads the album as drawn.
  The squares are equal and inside the window, each shows its own picture out to its corners, the space between them is empty, each number stands out from its picture, and a tap in the corner of picture 1 that its neighbours reached opens picture 1.
- `testThePagesTextKeepsItsPlaceAsTheAlbumComesIn` in `EventTurnTests` compares where the page's text begins before and after the reveal.

Each fails where it should:

| Source | What failed |
| --- | --- |
| Main's `GroupAlbum.swift` and `GroupFilmEvent.swift` | Both tests: the squares' sizes and places, their corners, the space between them, picture 4's number, the tap, and the text's edge at 16.3 points after 21.0 |
| The fix without the button's shape | The album test: the buttons are as large as the pictures again, and the tap in picture 1's corner does not open it |
| The fix without the clip | The album test: pictures show past their squares, over the space between them |
| The fix without the number's shadow | The album test: picture 4's number, white on white |

On the version offered for merge, in the same simulator:

- `testThePagesTextKeepsItsPlaceAsTheAlbumComesIn` passed ten rounds in a row.
- `testTheRevealedAlbumShowsEveryPictureInOrderWithANumberedGap`, and the mini-app's album test, which shows the same stand-in pictures, passed three rounds in a row each.
- The hosted suite without its two StoreKit classes ran 299 tests with no failure, and `GroupFilmUITests` and `RollsUITests` ran 8 with none.
- Of the five tests in `MiniAppUITests`, four passed.
  The fifth, `testAGuestGoesFromTheLinkToTheShootingScreenWithANameAndOneTapAndIsNeverAskedToSignIn`, stops at iOS 27.2's camera question, which has two buttons named Allow there.
  It shows no album and fails the same way on main.

## The album test read a square before its picture had come

The first check of this change together with another failed on GitHub in `testTheRevealedAlbumShowsEveryPictureInOrderWithANumberedGap` (run 52822367893, the ui-flows part, iOS 26.5).
The test measured picture 1 as 16.3 by 18 points and pictures 2 and 4 as 119.3 by 119.3, and eleven of its assertions failed.

Every square was drawn right: the test's own recording shows all of them at their full size, before the pictures came and after.
Picture 1's measured frame is its number's, exactly: it starts 4 points inside the square's left edge and ends 4 points above its bottom edge, as the number 01 does.
The test read the three frames once, one after another, as soon as the first button existed.
By the recording's clock, it asked for picture 1's frame about 0.2 seconds before pictures 1 and 2 came, and for the other two after theirs had.
So on iOS 26.5 a square's button gives its number's frame alone until its picture has come.
The test then waited for the pictures, but at the frames it already had.

iOS 27.2 gives the full frame from the start: with picture 1 held back 3 seconds there, the earlier test passed.
So the failure cannot be shown there with the app as it is.
In a throwaway copy that held picture 1 back and gave each square its number's frame until its picture came, the earlier test failed there with the same sizes and colours as on GitHub.

The test now waits until the Journal has left the screen, since the page moves until its push ends.
It then reads the squares and the screen together, again and again, until every square is as wide as a column and shows its picture.
What it asserts about the album is unchanged.

On iOS 27.2, in new iPhone 17 simulators:

- The corrected test passed ten times in a row.
- It passed with picture 1 held back 3 seconds, and in the throwaway copy above.
- It failed on the album as it was before this change, with 15 failed assertions.

No Mac with iOS 26.5 was at hand, so there the corrected test runs only on GitHub.

## What is not proven

No physical iPhone was used.
The page was looked at on one screen width, 402 points; a narrower or wider iPhone gives the columns another width, and the square follows its column.
