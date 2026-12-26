# Album Pages 130

Opening a revealed Group Film's Event Album read, signed and sent every picture of the event, and so did saving one picture a minute after the page opened.
The album now opens with its first 60 entries and reads on as the person scrolls, and new addresses are asked for the pictures concerned alone.
Nothing is deployed by this change; the last section says what a deployment needs.

## What was slow

- `reads:album` read every picture's row, signed two addresses for each and sent about 1.1 KB for each: 5.84 MB for the largest event of 5,400 pictures.
- An address lasts 60 seconds, and the app had one way to a new one: the whole album again, for one picture to save, for each minute of Save the Whole Album, and for a page left open.
- With 20 members at once the largest album took the local backend 12.8 s, and 20 of 100 openings were refused.

## What the server does now

- `reads:albumPage` gives at most 200 entries, 60 unless the app says otherwise, in the album's order and with the album's numbers, and the place where the next page begins.
  It reads only its own pictures through the index `by_event_and_capture_time`.
- `reads:pictureAddresses` signs new addresses for at most 200 named pictures.
- A page also says how many entries the album has and which pictures have left it, so an app can correct the pages it already holds.
- The number of entries is the sum of a count kept on each place, `picturesEverStored`, which only `markStored` raises, once for each picture.
  An event from before the count is counted once, by the first page read of it, and has it from then on.
- `reads:album` answers what it did, for every app installed before; the web album has reads of its own (`web.ts`), which this does not touch.

## What the app does now

- `AlbumPictures` (`Packages/ImmersiaServer`) reads the first page, then the next when a cell 30 places before its end comes on the screen.
- Until its page has come, a place shows its number and VoiceOver says "Picture 214, loading", so the page is as long as the whole album from the start.
- When a page says the album has grown, a late picture may have landed on a page already read, and the app reads again from the top and shows all of it at once, so no number is ever wrong on the screen.
- When a page or an answer with addresses says a picture has gone, its place becomes a numbered gap wherever it is, and its copy on the iPhone goes.
- Saving one picture asks for one address, Save the Whole Album for the next 20 at a time, and a page left open for the 60 around the cell that needs one.
- Save the Whole Album now says that it stopped when the connection failed before it saved anything; before, it ended without a word.
- A server without the new functions gives the album whole, as before.
  A production deployment answers a function it does not have with the same words as one that failed, so the app asks for the whole album when its first page fails that way, and never when the connection failed or the server refused.
  Convex's own clients take the status 560 for such an answer beside 200, and `ConvexHTTPClient`, which took every status from 500 on for a lost connection, now does too.

## Who sees what

Every check runs where it ran, and nothing was loosened.

| Rule | Before | Now |
| --- | --- | --- |
| The caller is the Host or has a place in this event, by session or guest token; a removed guest, a guest of another event and a stranger are refused. | `reads:albumEntries` | `openAlbum`, called by `albumEntries`, `albumPageEntries` and `pictureKeys`, on every page and every request for addresses |
| No address for anyone before the reveal, the Host included. | the same | the same |
| A removed or withdrawn picture has no address. | the same | `albumEntry` for the album and each page, `pictureKeys` for named pictures |
| An address is for a picture of this event. | the same query | the index's event for a page; `pictureKeys` compares each picture's event, and leaves out another event's without saying so |
| An address lasts 60 seconds. | `presignRead` | the same |
| The app draws a picture, from its kept copy too, only when a reply less than a minute old gave it. | `AlbumPictures` | the same, where a reply is a page or an answer with addresses |
| A kept copy goes with the first reply that says its picture has left. | `AlbumCopies.list` | the same for a page, and `AlbumCopies.remove` for addresses |
| Copies go when the server refuses the album or the event leaves this iPhone while it answers. | `GroupFilms.album` | `GroupFilms.ofTheAlbum`, around both calls |
| A picture saved to Photos is checked against the album's SHA-256. | `GroupAlbumSection.download` | the same |

No file, print, export or stored record of any app version changes, and the count is an optional field, so a place written before it is read as before.

## How it was measured

Convex's own local backend ran the project's functions for both versions side by side, each with the same event, on one Mac.
The app's own server client and album model asked it over a link that delays and slows every byte, and a stand-in gave the pictures.
"Today" is commit 9ad6934 and "now" is this change, both built for release, and the two took turns.
Each number is the median, with the smallest and the largest: five runs at 10 Mbit/s and three at 1 Mbit/s.
A time depends on the Mac; the bytes and documents read do not.

At 10 Mbit/s with a 100 ms round trip:

| Pictures | Opening the album, today | Now | One picture's new address a minute later, today | Now |
| --- | --- | --- | --- | --- |
| 81 | 215 ms (204 to 231) | 197 ms (193 to 234) | 206 ms (197 to 216) | 109 ms (107 to 115) |
| 675 | 961 ms (909 to 967) | 197 ms (183 to 202) | 880 ms (862 to 938) | 111 ms (108 to 114) |
| 2,700 | 3,365 ms (3,323 to 3,813) | 211 ms (191 to 250) | 3,090 ms (3,055 to 3,218) | 107 ms (106 to 111) |
| 5,400 | 7,227 ms (7,189 to 7,648) | 223 ms (216 to 227) | 6,382 ms (6,124 to 6,602) | 109 ms (108 to 111) |

At 1 Mbit/s with a 300 ms round trip:

| Pictures | Opening the album, today | Now | One picture's new address, today | Now |
| --- | --- | --- | --- | --- |
| 81 | 1.05 s (1.04 to 1.05) | 0.85 s (0.85 to 0.86) | 1.03 s (1.03 to 1.04) | 0.32 s (0.32 to 0.32) |
| 675 | 6.37 s (6.36 to 6.38) | 0.85 s (0.85 to 0.87) | 6.30 s (6.29 to 6.34) | 0.32 s (0.31 to 0.32) |
| 2,700 | 24.60 s (24.54 to 24.77) | 0.87 s (0.86 to 0.90) | 24.50 s (24.49 to 24.63) | 0.32 s (0.32 to 0.32) |
| 5,400 | 49.45 s (49.33 to 50.39) | 0.89 s (0.89 to 1.08) | 49.37 s (49.25 to 49.45) | 0.32 s (0.32 to 0.32) |

What an opening costs, which no other work on the Mac moves:

| Pictures | Sent to the iPhone, today | Now | Documents the server read, today | Now |
| --- | --- | --- | --- | --- |
| 81 | 87,838 bytes | 65,297 bytes | 87 | 67 |
| 675 | 729,574 bytes | 65,355 bytes | 703 | 89 |
| 2,700 | 2,919,652 bytes | 65,373 bytes | 2,803 | 164 |
| 5,400 | 5,842,852 bytes | 65,421 bytes | 5,603 | 264 |

The documents still grow with the number of guests, whose names and counts each page reads: 200 of the 264.


### Slower than before: going straight to the end

Someone who scrolls to the last picture at once waits for every page in turn, where the whole album was one reply.
The bytes are the same, 5.84 MB at 5,400 pictures, and each page adds a round trip.

| Pictures | 10 Mbit/s, 100 ms, today | Now | 1 Mbit/s, 300 ms, today | Now |
| --- | --- | --- | --- | --- |
| 81 | 219 ms | 339 ms | 1.04 s | 1.36 s |
| 675 | 875 ms (867 to 916) | 1,330 ms (1,318 to 1,349) | 6.33 s | 7.58 s |
| 2,700 | 3,454 ms | 5,146 ms | 24.64 s | 29.32 s |
| 5,400 | 6,940 ms (6,777 to 7,991) | 10,589 ms (10,484 to 10,860) | 49.39 s | 58.88 s |

Today the page showed nothing for that whole time, and now it shows its first pictures at once and the numbers of the rest.

### Twenty members at once

Each of 20 members opened the album at the same moment, over connections with no delay, so that what is timed is the server.
The number is the middle member's wait.

| Pictures | The pinned local backend, today | Now | A later local backend, today | Now |
| --- | --- | --- | --- | --- |
| 81 | 52 ms | 43 ms | 73 ms | 61 ms |
| 675 | 485 ms (480 to 510) | 72 ms (70 to 84) | 414 ms | 44 ms |
| 2,700 | 4,073 ms (3,435 to 5,862) | 384 ms (327 to 440) | 2,105 ms | 55 ms |
| 5,400 | 12,788 ms (12,487 to 13,887) | 546 ms (492 to 589) | 3,838 ms (3,658 to 4,978) | 63 ms (63 to 64) |

At 5,400 pictures the pinned backend refused 20 of the 100 openings before, and refuses none now.
The project pins the November backend; the later one, of December, reads an index a page at a time and refused nothing in either version.
The pinned backend was measured five times and the later one three.

### Slow cores

The client on the Mac's efficiency cores alone, a stand-in for an old iPhone and not a measurement of one, at 10 Mbit/s with a 100 ms round trip, three runs each:

| Pictures | Opening, today | Now | One address, today | Now | To the end, today | Now |
| --- | --- | --- | --- | --- | --- | --- |
| 675 | 968 ms | 192 ms | 949 ms | 108 ms | 977 ms | 1,495 ms |
| 5,400 | 7,485 ms | 243 ms | 6,762 ms | 112 ms | 7,424 ms | 11,523 ms |

### Save the Whole Album

An album of 5,400 pictures of 1 MB each was saved for three minutes, one run of each version side by side:

| Connection | Saved in 180 s, today | Now | Album replies in that time, today | Now |
| --- | --- | --- | --- | --- |
| 1 Mbit/s, 300 ms | 3 | 21 | 23.37 MB | 0.12 MB |
| 10 Mbit/s, 100 ms | 178 | 200 | 23.37 MB | 0.35 MB |

With small pictures the whole of it ran to its end: all 5,400 were saved in the album's order, none twice, in 29 questions to the server and 5.84 MB of replies.

### The page itself

The app's own page in a simulator, both builds in turns, three runs each at 10 Mbit/s with a 100 ms round trip, from the tap to the last of the 15 pictures on the first screen:

| Pictures | First opening, today | Now | Opened again, today | Now |
| --- | --- | --- | --- | --- |
| 81 | 6.68 s (6.67 to 6.68) | 6.65 s (6.63 to 6.67) | 6.02 s (6.01 to 6.03) | 0.22 s (0.21 to 0.23) |
| 675 | 7.29 s (7.28 to 7.29) | 6.67 s (6.65 to 6.68) | 6.62 s (6.58 to 6.62) | 0.22 s (0.22 to 0.24) |
| 5,400 | 11.92 s (11.87 to 11.92) | 6.67 s (6.66 to 6.69) | 11.25 s (11.23 to 11.26) | 0.23 s (0.23 to 0.23) |

A first opening is still mostly the 7 MB of its 15 pictures, which this does not change; the size of the event no longer adds to it.
Opened again, the pictures come from the copies on the iPhone (`album-pictures-kept-128.md`), and this change takes away the wait for the list that was left there: 11.25 s became 0.23 s only with both.

At 50 Mbit/s with 5,400 pictures, three runs each:

| What | Today | Now |
| --- | --- | --- |
| First screen | 3.25 s (3.23 to 3.26) | 2.09 s (2.07 to 2.11) |
| Straight to the last picture, slower than before | 3.16 s (2.37 to 3.62) | 8.13 s (8.12 to 8.17), 26 pages |
| Ten screens down, one a second: cells still blank at the stops | 218 (201 to 220) | 210 (204 to 225) |
| Memory at most while scrolling | 181 MB (181 to 238) | 50 MB (47 to 51) |

Most of the memory is the earlier change's, which decodes a cell's picture no larger than the cell.
With the app on the Mac's efficiency cores, throttled, in two runs each, the first screen took 8.22 s and 3.83 s before and takes 2.33 s and 2.24 s now.

## Bad conditions

- The pages joined are the whole album: 10 pages, 595 entries and 62 gaps, compared entry by entry with `reads:album`.
- The connection was cut for 5 seconds between two pages: the page came by itself 1.2 s after the connection was back at 675 pictures and 1.4 s at 5,400, and what was already shown stayed.
- Pictures 10 and 90 were removed between two pages: both became numbered gaps, the one on the page already read too, and the count was right.
  A picture has no other way to be out of sight: the server knows removed and withdrawn, and both take it from the album for good.
- A late picture landed at place 6 between two pages: the album showed itself numbered as `reads:album` numbers it, after 3 questions and 539 ms at 675 pictures and 627 ms at 5,400.
  With 1,060 entries read, a late picture at place 8 took 12 questions, 2.45 MB and 4.8 s, and the page kept its old numbers until all of it had come.
- A guest of another event was refused the page and the addresses, and a member who named a picture of another event got no address for it.
- Before the reveal both were refused, for everyone.
- A new app on a server without the new functions opened 675 pictures in 1,036 ms against 935 ms and 5,400 in 7,115 ms against 6,986 ms, since it asks one question more.
  Saving one picture there took 1,117 ms against 905 ms and 6,568 ms against 6,286 ms, in one run.
  The page itself, against a stand-in that answers a missing function under the status 560, showed its first screen of 675 pictures in 7.38 s (7.38 to 7.39) and in 0.95 s (0.91 to 0.96) when opened again.
  Before `ConvexHTTPClient` took that status for an answer, it showed nothing there within 90 s.
- The connection was cut on the page itself for 5 seconds while its first pictures came, at 675 pictures and 10 Mbit/s, three runs each: the first screen was whole 7.10 s (7.09 to 7.11) after the connection was back, with nothing tapped, where before no picture came within 60 s.
  That is the earlier change's doing, and it holds with the pages.
- A connection lost before the event's page has asked for its album leaves the album unopened until the page is opened again, before and now.
- An event from before the count opened three times in 220, 204 and 202 ms at 675 pictures, reading 764, 89 and 89 documents, and in 310, 234 and 210 ms at 5,400, reading 5,664, 264 and 264.

## Tests

- `Backend/tests/album-pages.test.ts` holds the pages to `reads:album` entry by entry, the documents a page reads to its own pictures, the count of an event from before it, a removal and a late picture between two pages, who is refused, and the addresses of named pictures.
- `AlbumPicturesTests` holds the number of questions to the server and what each asked for: one page to open, one address to save one picture, 20 at a time to save them all, 60 for a page left open, and none again when a reply is slower than its addresses last.
  It also holds the numbers after a late picture, the gap on a page read before, the page that comes by itself after a lost connection, and the older server.
- `EventClientTests` holds the fall back to the whole album to a first page the server failed, and to nothing else.
- `ConvexHTTPClientTests` holds a failed function's answer to be one under either status.
- `LocalBackendTests` has the app's own client ask the real functions for a first page, a later one and addresses before the reveal, and each is refused as sealed; the runs above read a revealed album from them with the same client.
- `AlbumPageTests` opens the section itself with 200 pictures: it is as long as the album from the start, with 60 of them read, and the rest come as it is scrolled.
- `AlbumCopiesOnThePhoneTests` holds the copies to the same rule for an answer with addresses as for the album.
- Each was run against code with its rule taken out and failed there, and then ran ten times in a row.
- The screen tests of the Group Film (`GroupFilmUITests`), which this change does not edit, pass, and one of them does not do so every time.
  `testTheHostSwitchesTheWebAlbumOnAfterTheRevealAndOffAgain` taps Load with the keyboard still up, so the keyboard goes away with the form: in two runs with this change XCTest then waited out its animations (the stall of `main-ci-flakes-074.md`), and in two of 14 later runs, one with this change and one with the change it starts from, the test read the keyboard's frame just after it had gone.
  All of it happens before there is an album; the six runs on the version before both changes passed.
  Closing the keyboard first, as `closeKeyboard` does in `HostingUITests`, should end both; it was not tried here.

## Not proven

- Nothing here ran against the deployed services or on an iPhone.
  Convex's cloud has a network between its functions and its database that the local backend does not, which should make a read of the whole event cost more there and not less.
- What a production deployment answers for a function it does not have was read in the source of the pinned backend, which hides the function's name there, and not seen from a deployment; the tests give the app that answer, and the runs above against an older server gave it the local backend's own.
- Twenty members were 20 connections from one Mac to one backend on it.
- The page after next is read when a cell 30 places before the end comes on the screen; nobody has said on an iPhone whether a fast scroll on a slow connection should read further ahead.

## What a deployment needs

- Nothing by hand: the deployment builds the index `by_event_and_capture_time` from the pictures already there, and an event from before the count is counted at the first opening of its album.
- The server and the app may go out in either order.
  An app from before asks `reads:album`, which stays, and a new app falls back to it.
- `reads:album` can go only once no installed version asks for it.
- After a deployment goes back to functions from before the count and forward again, a picture stored in between is missing from the count.
  The app still reaches every picture, and only the number it shows of those left to save is short.
