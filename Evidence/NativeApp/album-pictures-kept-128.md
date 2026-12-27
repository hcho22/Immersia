# Album Pictures Kept 128

Opening a revealed Group Film's Event Album downloaded all its pictures again each time, and a page left open for a minute could show no further picture.
The app now keeps the viewing copies it downloaded and asks for new addresses when the old ones have run out.
Only the iPhone changes: the server, the uploaded files and every saved picture are as before.

## What was slow

- The album's reply signs a new address for each picture every time, and the page handed that address to SwiftUI's `AsyncImage`, so no cache ever matched it and every opening downloaded every picture on the screen again.
- An address lasts 60 seconds (`READ_ADDRESS_SECONDS`), and nothing asked for another: a picture first needed after that got a 403 and its cell stayed blank until the page was left and opened again.
- Each cell of about 120 points was drawn from the whole 1,600-pixel copy.

## What the app does now

`AlbumPictures` (`Packages/ImmersiaServer`) gives the page each picture from a small cache of decoded ones, from its copy on the iPhone, or from its address.

- A cell's picture is decoded at the cell's size, and its view lets go of it when it leaves the screen.
- 24 downloads run at a time, about one screen, and a cell that leaves the screen gives up its download or its place in line.
- Where the newest reply is 55 seconds old the album is asked for once, for all the cells that wait. An address refused with 403 is asked for once more.
- A reply that took 55 seconds or longer to come is used once, since its addresses may have a few seconds left.
  The album is asked for again once a picture has to be drawn 55 seconds after that reply came, and not sooner, since on such a connection the next reply would come too late as well.
- A picture the page has already shown is there again at once, with a connection or without, while the album is asked for behind it.
  It becomes a gap when that reply no longer lists it.
- A download that breaks off is dropped and tried again after 3 seconds, and so is one shorter than the server said, three times at most.
- A copy whose length the server did not say is shown and not kept, since ImageIO draws half a JPEG without an error.

## Other people's pictures

These are the rules that hold for a copy, and where each is kept.

| Rule | Where |
| --- | --- |
| No picture first comes on the screen without the server's word: only an album reply less than a minute old that lists it brings it there, from its kept copy too, so the minute in V2-FR-51 and V2-FR-53 stands. Once the server refuses the album, whichever request it refuses, nothing the page has shown comes back either, and the page says why. | `AlbumPictures.image(of:covering:)`, `AlbumPictures.load` |
| The server's answers count in the order they were asked for, on the page and in the folder, and a refusal is one of them: an answer that lists no picture. A slower reply, signed before a picture was removed or its person was, changes nothing when it comes after a newer answer. | `AlbumPictures.load`, `AlbumCopies.list`, `AlbumCopies.remove`, dated by `GroupFilms.album` |
| Nothing is kept until the app has said which events this iPhone may keep, and then only of those: the ones it hosts or has joined, as shown now. A picture still on its way when its event goes finds the new answer, in whatever order the two run. | `AlbumCopies.keepOnly`, asked by `keep` and `list` |
| The app says so at a launch, each time it comes to the screen, whenever a change of the places changes the answer, and with every change of the Account. So every way out counts: left, removed, deleted by the Host, album ended, no longer the Account's, sign-out, Account deleted, guest identity deleted. | `GroupFilms.keepAlbumCopies`, called by the places' own `didSet` and by `HostingSession.accountChanged` |
| A copy goes with the first reply that no longer lists its picture. An event's copies go when the server refuses its album. | `AlbumCopies.list`, `GroupFilms.album` |
| An event's copies go when the app is next opened a week or more after its album was, by the iPhone's clock, which needs no connection. They go at once where that clock says the album was opened later than now, as after it was set back. | `AlbumCopies.keepOnly` |
| All copies together take 200 MB at most, about 440 pictures. The albums opened longest ago give way whole; the one being opened keeps its first pictures. | `AlbumCopies.keep` |
| While the iPhone has less than 2 GB free, where the low-storage warning would show (DEC-12), nothing is kept. The space is read with each album reply, and a picture is downloaded only by a reply about a minute old at most. What was kept goes at the next launch, on coming to the screen, or when the places change. | `AlbumCopies.list`, `AlbumCopies.keepOnly`, `GroupFilmsSetup.make` |
| A copy is drawn only when its bytes are those downloaded for that very picture, by a checksum over them and the ids of the event and the picture. Any other is downloaded again. | `AlbumCopies.copy(of:eventID:)` |
| The server's ids are escaped into plain file names, so none can name a file outside its event's folder. | `AlbumCopies.name` |
| The folder is in Caches and marked out of backups, and a copy cannot be opened while the iPhone is locked. | `AlbumCopies.list`, `AlbumCopies.keep` |
| Whoever left an event still sees its album after the reveal (V2-FR-56), with nothing kept: the page holds what it downloaded in memory, 64 MB at most, until it closes. | `GroupFilms.albumsToKeep`, `AlbumPictures` |
| A launch with no Group Films, where nobody can open an album, deletes the folder: a version of the app with no server, or one whose Group Films' store does not open. The mini-app does the same, and also once the full app has taken over from it. | `GroupFilmsSetup.deleteAlbumCopies` |

### What the version before leaves

The version before showed an album through the system's web cache (`URLCache.shared`), which nothing in that version emptied.
The app was opened on an album of 500, the guest left the event, and the files left in Caches were compared with the pictures.

| Whole pictures of the event left on the iPhone | Today | Now |
| --- | --- | --- |
| After one opening and the guest leaving (5 runs) | 15, all of the first screen | 0 |
| The same, 3 s after the app's next launch | 15 | 0 |
| After two openings and the guest leaving (5 runs) | 0, since the system had emptied its cache by itself | 0 |

A launch now empties that cache, with Group Films or without, and nothing puts an album's picture there: the page and Save to Photos download with no web cache.
Whether a full-size picture saved to Photos ever stayed in it was not measured.

The mini-app keeps copies by the same rules in its own Caches, which iOS deletes with the mini-app.
An app version from before has no such folder, and this one opens its events unchanged.
That older version, installed over this one, leaves the folder where it is, unread, until iOS needs the room.

## How it was measured

The app's own `GroupFilms` and album page, built in Release, opened an album in an iPhone 17 simulator (iOS 27.2) from a stand-in for the server and the picture storage on the same Mac.
The stand-in counted every request and byte, signed addresses for 60 seconds, and shaped the link to a 300 ms round trip and a speed.
The pictures are six photographs of this repository, developed by the app's renderer into its 1,600-pixel viewing copies of 0.32 to 0.56 MB, so an album of 500 repeats them under 500 ids.
"Today" is commit 759ab2e3, "now" is this change, and the two builds took turns.
In the rows marked with an asterisk "today" is commit 9ad6934, whose album code is the same, and "now" is this change before its rules for other people's pictures were tightened.
To such an opening the tightening adds a checksum over each copy that is read, and the second opening of 500 pictures, measured both before and after it, took 1.33 s and 1.34 s.
In the rows marked with a dagger only "today" is that older measurement.
In the rows marked ‡ "now" was measured again after the last corrections to those rules, for the two openings of 500 pictures together with "today".
The other rows are from before those corrections, which add to an opening one reading of the free space, 6 to 9 ms on the Mac and off the main thread; the rows measured both before and after them differ by 0.02 s at most.
Each number is the median of five openings, with the smallest and the largest, unless it says otherwise.
A time depends on the Mac; the requests and bytes do not.
The first screen holds 15 pictures, and a screen further down 24.

| What was opened | Today | Now |
| --- | --- | --- |
| 500 pictures, second opening, 5 Mbit/s ‡ | 12.98 s (12.95 to 12.99), 7,662,109 bytes, 15 pictures downloaded | 1.34 s (1.33 to 1.34), 589,679 bytes, none downloaded |
| 50 pictures, second opening, 5 Mbit/s * | 12.11 s (12.09 to 12.12), 7,131,253 bytes, 15 downloaded | 0.46 s (0.45 to 0.46), 58,847 bytes, none downloaded |
| 500 pictures, first opening, 5 Mbit/s ‡ | 14.63 s (14.63 to 14.65), 7,668,613 bytes | 14.63 s (14.60 to 14.65), 7,668,569 bytes |
| Left open 65 s, then three screens on, 50 Mbit/s † | No picture within 15 s in any run, 24 addresses refused | All 24 in 2.60 s (2.59 to 2.62), one album request, no address refused |
| Left open 65 s, then a picture opened full screen † | Still blank after 10 s in every run | 0.08 s (0.08 to 0.15) |
| Three screens down, 65 s there, then back to the first screen, 50 Mbit/s ‡ | 6 of 15 cells after 15 s in every run, 9 addresses refused | All 15 in 0.03 s (0.03 to 0.04), none downloaded |
| The same with no connection on the way back | 6 of 15 cells after 15 s in every run | All 15 in 0.03 s (0.02 to 0.03) |

What is left of a second opening is the album's reply, 0.59 MB for 500 pictures, which still comes whole every time.
The first opening is as slow as before.

## Bad conditions

| Condition | Today | Now |
| --- | --- | --- |
| 5,400 pictures, second opening, 5 Mbit/s † ‡ | 22.38 s (22.34 to 22.42), 15 downloaded | 10.75 s (10.75 to 10.77), none downloaded, 6.38 MB of album reply |
| 5,400 pictures, first opening, 5 Mbit/s ‡ | 24.07 s (24.03 to 24.42) | 24.07 s (24.06 to 24.09) |
| 5,400 pictures, three screens down, 65 s there, then back to the first screen, 5 Mbit/s | 6 of 15 cells after 15 s in four runs, all 15 in 0.01 s in one | All 15 in 0.04 s (0.02 to 0.30) |
| 500 pictures, second opening, 1 Mbit/s (3 runs) * | 62.05 s (62.03 to 62.06) | 5.12 s (5.12 to 5.15) |
| 500 pictures, first opening, 1 Mbit/s (3 runs) * | 63.78 s (63.77 to 63.79) | 63.78 s (63.76 to 63.80) |
| 5,400 pictures, second opening, 1 Mbit/s (2 runs) * | 108.52 s and 108.49 s | 51.70 s and 51.62 s, all of it the album's reply |
| 5,400 pictures, first opening, 1 Mbit/s (2 runs) * | 110.33 s and 110.24 s | 110.30 s and 110.27 s |
| The connection gone for 5 s while the first screen loads, 5 Mbit/s † | No picture within 30 s of its return, in any run | All in 13.34 s (13.33 to 13.36) after its return, with nothing tapped |
| The same album opened again after that † | 14.25 s (14.22 to 14.42) | 1.93 s (1.92 to 1.93) |
| An album opened before, opened again with no connection (3 runs) * | No cells, and the page's words for a failed connection | The same: 15 copies are on the iPhone and none is shown |
| Six downloads broken off half way, 50 Mbit/s † | 9 of 15 cells within 15 s, and 9 when opened again | All 15 in 7.05 s (7.02 to 7.08), and in 0.47 s when opened again |
| Six downloads that end half way as if whole, 50 Mbit/s † | 9 of 15 cells within 15 s, and 9 when opened again | All 15 in 7.05 s (7.02 to 7.09), no cut-short copy kept |
| 500 pictures, six screens down and back, one a second, 20 Mbit/s: memory at most † | 151 MB (151 to 156) | 38 MB (38 to 39) |
| The same for a guest who left the event, with nothing kept: memory at most | 152 MB (152 to 155) | 38 MB (37 to 40) |
| Either of the two: cells still blank at the stops | 135 down, 111 back up | 135 down, 111 back up |
| 500 pictures, six screens down and back on the Mac's efficiency cores, throttled, 50 Mbit/s: memory at most † | 189 MB (157 to 190) | 53 MB (51 to 54) |
| The same there: cells still blank at the stops † | 120 (114 to 129) down, 129 (114 to 135) back up | 114 (114 to 120) down, 72 (66 to 72) back up |
| 500 pictures, second opening, on those cores † | 2.10 s (2.07 to 2.22) | 0.57 s (0.54 to 0.69) |

Scrolling faster than the link brings pictures is as blank as before: the change decides what is downloaded again, not how fast a new picture comes.
New addresses still come only with the whole album reply, so a page of 5,400 pictures left open for a minute downloads 6.38 MB before its next picture.
Going back to pictures already seen shows them at once and asks for that reply behind them, at most once a minute: 0.59 MB for 500 pictures and 6.38 MB for 5,400, which today does not ask for and leaves cells blank instead.
The frame in which that reply is taken in took 33 ms (32 to 37) in a Debug build in the simulator, where the longest frame without it took 17 ms, and no longer with 5,400 pictures than with 500.
The kept copies take up to 200 MB of the iPhone, where the web cache takes 20 MB at most.
An opening that drew no picture for 90 s was seen now and then while the cause was looked for; in 40 fresh launches of each build it did not come back, so it is neither explained nor fixed here.

## Tests

- `AlbumPicturesTests` and `AlbumCopiesTests` (`Packages/ImmersiaServer`, 33 tests) count downloads, album requests and files, and never a time.
- `AlbumCopiesOnThePhoneTests` (hosted, 20 tests) opens an album in `GroupFilms`, takes one way out of the event, or lets a week pass or the space run low, and looks in the folder.
- Each of the 53 was seen to fail against code with its rule taken out, 49 such breaks in the package and 17 in the app, and then passed ten rounds in a row.
- A mini-app with a copy planted in its Caches had none a moment after its launch, and still had it with the deletion taken out; no test repeats this.
- `swift test --package-path Packages/ImmersiaServer` ran 99 tests: 95 passed and 4 were skipped, since they need the local backend.
- `ImmersiaTests` without its two StoreKit classes ran 214 tests and all passed.
- `GroupFilmUITests` ran 4 screen tests and all passed.
- `ImmersiaClipUITests` ran 6 tests, 5 passed and `testAGuestGoesFromTheLinkToTheShootingScreenWithANameAndOneTapAndIsNeverAskedToSignIn` failed.
  It fails the same way without this change, in three runs of three: iOS 27.2's camera question holds two buttons named Allow, one inside the other, and the test's query finds both.
  With the question answered before the run it passed, three times with this change and three times without it.

## Not proven

- No real iPhone, storage, server or phone network was used, and the Mac's efficiency cores are no measurement of an old iPhone.
- A test reads that a copy is written with the protection that keeps it shut while the iPhone is locked, and a Mac with its screen locked refused to open such a file; no locked iPhone was tried.
  GitHub's Mac recorded its default protection for a copy that asked for this one, so the test skips there and holds only on a Mac that records what it is asked.
- The tests read the mark that keeps the folder out of backups; no backup was made or restored.
- iOS may delete the folder when an iPhone runs out of room, which the page answers by downloading again; that iOS does so was not seen.
- A picture that its photographer or the Host removes stays in the folder of an iPhone that had shown it, never drawn again, until that album is next opened, or until the app is next opened a week later.
- The app has to run for the week to end. The copies of an app that is never opened again stay until iOS clears its Caches or the app is deleted.
- A clock set back to a time after the album was opened makes the week longer by as much as it was set back, so under another week.
- Where the album's reply takes about a minute, a page that has shown a picture can show it again for up to about three minutes after someone removed it, and then a gap: 55 seconds from one reply to the next request, and a minute for each reply.
