# Album Pictures Kept 128

Opening a revealed Group Film's Event Album downloaded all its pictures again each time, and a page left open for a minute could show no further picture.
The app now keeps the viewing copies it downloaded and asks for new addresses when the old ones have run out.
Only the iPhone changes: the server, the uploaded files and every saved picture are as before.
Since then the album is read a page at a time and new addresses come for named pictures alone, so what is written here about the album's reply, its size and its time is from before that (`album-pages-130.md`).

## What was slow

- The album's reply signs a new address for each picture every time, and the page handed that address to SwiftUI's `AsyncImage`, so no cache ever matched it and every opening downloaded every picture on the screen again.
- An address lasts 60 seconds (`READ_ADDRESS_SECONDS`), and nothing asked for another: a picture first needed after that got a 403 and its cell stayed blank until the page was left and opened again.
- Each cell of about 120 points was drawn from the whole 1,600-pixel copy.

## What the app does now

`AlbumPictures` (`Packages/ImmersiaServer`) gives the page each picture from a small cache of decoded ones, from its copy on the iPhone, or from its address.

- A cell's picture is decoded at the cell's size, and its view lets go of it when it leaves the screen.
- 24 downloads run at a time, about one screen, and a cell that leaves the screen gives up its download or its place in line.
- Where the newest reply is 55 seconds old the album is asked for once, for all the cells that wait. An address refused with 403 is asked for once more.
- A download that breaks off, or is shorter than the server said, is dropped and tried again after 3 seconds.
- A copy whose length the server did not say is shown and not kept, since ImageIO draws half a JPEG without an error.

## Other people's pictures

These are the rules that hold for a copy, and where each is kept.

| Rule | Where |
| --- | --- |
| Nothing shows without the server's word: a picture comes on the screen only when an album reply less than a minute old lists it, with a kept copy too, so the minute in V2-FR-51 and V2-FR-53 stands. | `AlbumPictures.address(of:after:)` |
| A copy goes with the first reply that no longer lists its picture, and a late older reply changes nothing. | `AlbumCopies.list` |
| An event's copies go when it leaves this iPhone or its person does: left, removed, deleted by the Host, album ended, no longer the Account's, sign-out, Account deleted, guest identity deleted. | `GroupFilms.dropAlbumCopies`, called by every change of the places and by `HostingSession.accountLeft` |
| They go when the server refuses the album, and an album that arrives after its event left keeps nothing. | `GroupFilms.album` |
| A launch deletes the copies of any event this iPhone does not hold, which a stop can leave behind, and the oldest past 500 MB. | `GroupFilms.init` |
| Whoever left an event still sees its album after the reveal (V2-FR-56), with nothing kept. | `GroupFilms.keepsAlbum` |
| The folder is in Caches, marked out of backups, with the file protection of the rest of the app's files (iOS's default, until the first unlock). | `AlbumCopies.list` |

Before, the downloaded pictures lay in the system's web cache, about 7.5 MB after one opening of 500 pictures and 14.8 MB after two, and nothing deleted them when their event left.
This change puts none there; what an earlier version left goes only when that cache makes room.

The mini-app keeps copies by the same rules in its own Caches, which iOS deletes with the mini-app.
An app version from before has no such folder, and this one opens its events unchanged.

## How it was measured

The app's own `GroupFilms` and album page, built in Release, opened an album in an iPhone 17 simulator (iOS 27.2) from a stand-in for the server and the picture storage on the same Mac.
The stand-in counted every request and byte, signed addresses for 60 seconds, and shaped the link to a 300 ms round trip and a speed.
The pictures are six photographs of this repository, developed by the app's renderer into its 1,600-pixel viewing copies of 0.32 to 0.56 MB, so an album of 500 repeats them under 500 ids.
"Today" is commit 9ad6934, "now" is this change, and the two builds took turns.
Each number is the median of five openings, with the smallest and the largest, unless it says otherwise.
A time depends on the Mac; the requests and bytes do not.
The first screen holds 15 pictures, and a screen further down 24.

| What was opened | Today | Now |
| --- | --- | --- |
| 500 pictures, second opening, 5 Mbit/s | 12.97 s (12.96 to 12.99), 7,662,109 bytes, 15 pictures downloaded | 1.33 s (1.30 to 1.34), 589,679 bytes, none downloaded |
| 50 pictures, second opening, 5 Mbit/s | 12.11 s (12.09 to 12.12), 7,131,253 bytes, 15 downloaded | 0.46 s (0.45 to 0.46), 58,847 bytes, none downloaded |
| 500 pictures, first opening, 5 Mbit/s | 14.65 s (14.63 to 14.66), 7,668,591 bytes | 14.66 s (14.64 to 14.67), 7,668,591 bytes |
| Left open 65 s, then three screens on, 50 Mbit/s | No picture within 15 s in any run, 24 addresses refused | All 24 in 2.63 s (2.62 to 2.65), one album request, no address refused |
| Left open 65 s, then a picture opened full screen | Still blank after 10 s in every run | 0.08 s (0.08 to 0.12) |

What is left of a second opening is the album's reply, 0.59 MB for 500 pictures, which still comes whole every time.
The first opening is as slow as before.

## Bad conditions

| Condition | Today | Now |
| --- | --- | --- |
| 5,400 pictures, second opening, 5 Mbit/s | 22.38 s (22.34 to 22.42), 15 downloaded | 10.76 s (10.72 to 10.76), none downloaded, 6.38 MB of album reply |
| 5,400 pictures, first opening, 5 Mbit/s | 24.09 s (24.05 to 24.11) | 24.07 s (24.06 to 24.08) |
| 500 pictures, second opening, 1 Mbit/s (3 runs) | 62.05 s (62.03 to 62.06) | 5.12 s (5.12 to 5.15) |
| 500 pictures, first opening, 1 Mbit/s (3 runs) | 63.78 s (63.77 to 63.79) | 63.78 s (63.76 to 63.80) |
| 5,400 pictures, second opening, 1 Mbit/s (2 runs) | 108.52 s and 108.49 s | 51.70 s and 51.62 s, all of it the album's reply |
| 5,400 pictures, first opening, 1 Mbit/s (2 runs) | 110.33 s and 110.24 s | 110.30 s and 110.27 s |
| The connection gone for 5 s while the first screen loads, 5 Mbit/s | No picture within 30 s of its return, in any run | All in 13.37 s (13.35 to 13.42) after its return, with nothing tapped |
| The same album opened again after that | 14.25 s (14.22 to 14.42) | 1.96 s (1.95 to 2.04) |
| An album opened before, opened again with no connection (3 runs) | No cells, and the page's words for a failed connection | The same: 15 copies are on the iPhone and none is shown |
| Six downloads broken off half way, 50 Mbit/s | 9 of 15 cells within 15 s, and 9 when opened again | All 15 in 7.13 s (7.08 to 7.15), and in 0.48 s when opened again |
| Six downloads that end half way as if whole, 50 Mbit/s | 9 of 15 cells within 15 s, and 9 when opened again | All 15 in 7.11 s (7.09 to 7.13), no cut-short copy kept |
| 500 pictures, six screens down and back, one a second, 20 Mbit/s: memory at most | 151 MB (151 to 156) | 38 MB (38 to 40) |
| The same: cells still blank at the stops | 135 down, 111 back up | 135 down, 111 back up |
| The same on the Mac's efficiency cores, throttled, 50 Mbit/s: memory at most | 189 MB (157 to 190) | 52 MB (43 to 54) |
| The same there: cells still blank at the stops | 120 (114 to 129) down, 129 (114 to 135) back up | 117 (114 to 123) down, 72 (66 to 84) back up |
| 500 pictures, second opening, on those cores | 2.10 s (2.07 to 2.22) | 0.61 s (0.59 to 0.73) |

Scrolling faster than the link brings pictures is as blank as before: the change decides what is downloaded again, not how fast a new picture comes.
New addresses still come only with the whole album reply, so a page of 5,400 pictures left open for a minute downloads 6.38 MB before its next picture.
An opening that drew no picture for 90 s was seen now and then while the cause was looked for; in 40 fresh launches of each build it did not come back, so it is neither explained nor fixed here.

## Tests

- `AlbumPicturesTests` and `AlbumCopiesTests` (`Packages/ImmersiaServer`, 15 tests) count downloads, album requests and files, and never a time.
- `AlbumCopiesOnThePhoneTests` (hosted, 14 tests) opens an album in `GroupFilms`, takes one way out of the event in each test and looks in the folder.
- Each of the 29 was seen to fail against code with its rule taken out, and then passed ten rounds in a row.
- `swift test --package-path Packages/ImmersiaServer` ran 81 tests: 77 passed and 4 were skipped, since they need the local backend.
- `ImmersiaTests` without its two StoreKit classes ran 203 tests and all passed.
- `GroupFilmUITests` ran 4 screen tests and all passed.
- `ImmersiaClipUITests` ran 6 tests, 5 passed and `testAGuestGoesFromTheLinkToTheShootingScreenWithANameAndOneTapAndIsNeverAskedToSignIn` failed.
  It fails the same way without this change, in three runs of three: iOS 27.2's camera question holds two buttons named Allow, one inside the other, and the test's query finds both.
  With the question answered before the run it passed, three times with this change and three times without it.

## Not proven

- No real iPhone, storage, server or phone network was used, and the Mac's efficiency cores are no measurement of an old iPhone.
- The tests read the mark that keeps the folder out of backups; no backup was made or restored.
- iOS may delete the folder when an iPhone runs out of room, which the page answers by downloading again; that iOS does so was not seen.
- An album reply that takes longer than 55 seconds to arrive shows no picture that is not already on the screen, since its addresses have nearly run out before they can be read.
