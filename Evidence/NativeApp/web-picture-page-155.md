# Web Picture Page 155

On the web album, opening one picture now reads that picture and nothing else of the album.
Before, the server read every picture of the event and sent the whole album to the Worker, which used one entry of it and the album's counts.

## What it cost, and what it costs

One picture's page through the Worker, with nothing answered from Convex's cache:

| Pictures in the event | Documents read before | after | Bytes read before | after | Reply to the Worker before | after |
| --- | --- | --- | --- | --- | --- | --- |
| 675, a usual event | 703 | 7 | 478,038 | 3,212 | 134,258 bytes | 516 bytes |
| 2,700 | 2,803 | 7 | 1,909,339 | 3,212 | 538,961 bytes | 517 bytes |
| 5,400, the largest allowed | 5,603 | 7 | 3,817,839 | 3,213 | 1,081,661 bytes | 518 bytes |

The page is the same text both ways, for every picture opened.
It is still one request from the browser, one from the Worker to Convex and one query, so function calls do not change.

In time, the median with the fastest and slowest of seven openings each:

| Pictures in the event | Before | After |
| --- | --- | --- |
| 675 | 30 ms (30 to 37) | 8 ms (7 to 9) |
| 2,700 | 218 ms (210 to 225) | 18 ms (18 to 19) |
| 5,400 | 983 ms (849 to 1,057) | 31 ms (31 to 33) |

On the local backend the new page still takes longer in a larger event, though it reads the same 7 documents.
The first form of this change, without the two index reads for the version, had not.
Convex's cloud was not timed.

At Convex's published $0.22 for a gigabyte of database reads and $0.132 for one of egress, the money is small either way.
A thousand events a month of 675 pictures, with 100 pictures opened in each, read at most 47.8 GB before, $10.52, and 0.3 GB after, $0.07; what Convex sends the Worker goes from 13.4 GB, $1.77, to 0.05 GB, under a cent.
"At most", because Convex answers a repeated link from its cache for some seconds, and a cached answer reads nothing.
At the usual 675 pictures nobody will see the time saved; in a large event a tap no longer waits for the whole album to be read.

## The change

- The album's links to its pictures carry the picture's number, `/j/<code>/v/<picture>?n=<number>`.
  The number is a picture's place in the whole album, which only a read of the whole album can count.
- For such a link the Worker (`Backend/worker/src/index.ts`) sends the picture's id and number to `/web/page` with the code.
- `web.page` (`Backend/convex/web.ts`) then reads the Join Code, the event, its Host, the latest arrival, the latest removal, that picture and its shooter: 7 documents.
  It does so after the same checks as before, so before the reveal, with the web album off, and for a replaced code, a deleted event or an ended album the answer is the same with the picture named or not.
  A removed picture, another event's picture and an id that is no picture give an empty album, which the Worker shows as "This picture is no longer in the album."
- Two indexes on the pictures were added, by event and `storedAt` and by event and `removedAt`.
  Both fields were there already, so no stored record changes.
  Each picture takes two more index entries.
- No stored field or route was added.

A link with no number, or with one that is not a whole number from 1 to 999999, reads the whole album as before.

The number shown on that one page is the one in the link.
Someone who edits their link sees their own number on that page's heading and on its picture's description, and nowhere else.
A link kept from before a late picture arrived keeps the number it had then, where before it was counted again.

The album's page and its download still read the whole album, and 2 documents more than before, 705 for 675 pictures.
Since [Web Album List 164](web-album-list-164.md) only the first of them does, and each later one reads 3 documents.
The page shows all of it, and a part of the download gains too little to notice and would need an index.

## Going back to the album at once

"Back to the album" goes back in the browser's history only to an album with the same pictures ([Going Back to the Web Album 134](web-album-return-134.md)).
The album and the picture's page each said how many pictures the album held, and a page that is given one picture cannot count them: a first form of this change read 5 documents, said "1 of 1" on every picture's page, and so the link always loaded the album again.
The tests did not see it, because their model of a browser's tab followed a link without what comes after the `?`; it follows the whole address now, and 8 of its tests then failed on that form.

The server now sends the album's version with every album and every single picture: the time of the latest arrival and of the latest removal, each read from the end of an index.
Any picture that joins the album or leaves it changes one of the two, so a removed picture still leaves an album shown from memory as soon as another is opened.
The two times are in the page's source, where the counts were.

One visit in the installed Chrome 159, to an album of 81 pictures: open a picture and tap the link, open another and use the browser's Back, open a third and tap the link, then have a picture removed, open a fourth and tap the link.

| Step | Before | First form | After |
| --- | --- | --- | --- |
| The link | From memory, 6 requests | Loaded again, 23 | From memory, 6 |
| The browser's Back | From memory, 0 | Loaded again, 39 | From memory, 0 |
| The link again | From memory, 0 | Loaded again, 23 | From memory, 0 |
| The link, a picture removed | Loaded again, 22, without that picture | The same | The same |

The 6 requests are pictures that had not arrived when the album was left.

There are no links from one picture to the next or the one before.

## Whichever half is deployed first

A Worker newer than the deployment gets the whole album back with no version, finds the picture in it and counts the album as before.
An older Worker names no picture and passes over the version.
Documents read for one picture's page:

| Worker | Deployment | 675 pictures | 2,700 | 5,400 |
| --- | --- | --- | --- | --- |
| Old | Old | 703 | 2,803 | 5,603 |
| New | Old | 703 | 2,803 | 5,603 |
| Old | New | 705 | 2,805 | 5,605 |
| New | New | 7 | 7 | 7 |

Going back at once works in all four, in Chrome too.
An album page opened before the Worker or the deployment changed, and a picture opened after, do not agree on the version, so the link opens the album as a new page that once.

## How it was measured

On 2026-12-28, on an Apple silicon Mac that other work was loading, so go by the counts and not by the times.
"Before" is the server and the Worker of `main` at `e885179a`, and "after" is this change on that commit.
The functions ran on Convex's own local backend, at the release the tests pin, and the Worker in workerd.
The old and the new Worker opened the same pictures in turn, by the links on their own album pages, on the old deployment and on the new one, seven times each at every size.
The times above are the old Worker on the old deployment and the new Worker on the new one.
Every opening used another code of the same event, so the cache answered none.
Documents and bytes read are from Convex's own function log, and reply bytes were counted between Convex and the Worker.

## What was checked

- `npm run --prefix Backend typecheck`; `npm test --prefix Backend`, 211 of 211; `npm run --prefix Backend test:local-backend`, 24 of 24.
- The new test "one picture asked for by itself is the album's own entry, and reads no other picture" (`web-album.test.ts`) holds the 7 documents, by the count the in-memory backend keeps, and that the version changes when an earlier picture is removed.
- The new test "a picture opened from the album asks for that picture alone, and one with no number, or a wrong one, shows the same page" (`join-page.test.ts`) follows the album's own links and counts the entries the server answered with.
- The new test "the link goes back too while the deployment is older than the Worker, and sends the whole album and no version" (`join-page.test.ts`) takes the version and the single picture out of the server's answers.
- The refusals the web album already had tests for are now also asked with the picture named.
- Each of those fails on the code before the change or on a broken copy of it: the picture read before the switch is checked, another event's picture let through, a removed one let through, the album read as well, any number accepted, the picture never named, links without numbers, a version without the removals or without the arrivals, the album counted from the one picture sent, and no counting where the server sends no version.
- The two in-memory files (63 tests) and the end-to-end file (`local-backend/stage3.test.ts`) then passed ten rounds in a row each.
- The old Worker with its own tests of these two files passed 60 of 60 on the new functions; the new Worker on the old functions failed only the 4 tests that need a single picture answered.
- In Chrome and through the Worker, a removed picture, another event's picture, an id that is no picture and any picture with the web album off were each answered 404, in the same words as before.

## What was not checked

- Convex's cloud and Cloudflare's network.
  Section J of [the manual validation plan](manual-validation.md) opens the web album on them.
- Safari, which never holds the album and always follows the link.
