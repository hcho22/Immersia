# Web Album List 164

A web album's download comes in parts, and each part read every picture of the event again to find its own.
Now only the first page does, and each later part reads 3 documents instead of 705 for an album of 675 pictures.
At today's size nobody will notice, and it lowers no bill today.
It matters for the largest event, whose whole download read 1.03 GB.

## What it cost, and what it costs

Through the Worker, each request by another code of the event, so that Convex could not answer the check from its cache:

| Pictures in the event | Request | Documents before | after | Bytes before | after |
| --- | --- | --- | --- | --- | --- |
| 675, a usual event | The first page | 705 | 705 | 479,422 | 479,422 |
| 675 | Each part after it | 705 | 3 | 479,422 | 925 |
| 5,400, the largest allowed | The first page | 5,605 | 5,605 | 3,819,223 | 3,819,223 |
| 5,400 | Each part after it | 5,605 | 3 | 3,819,223 | 925 |

Worked out from those, a visit that opens the page and downloads every part:

| Pictures in the event | Parts | Documents before | after | Bytes before | after |
| --- | --- | --- | --- | --- | --- |
| 675 | 34 | 24,675 | 807 | 16.8 MB | 0.5 MB |
| 5,400 | 270 | 1,518,955 | 6,415 | 1.03 GB | 4.1 MB |

The first page makes one more function call than before, and so does each part.
With nothing in the cache the two calls took 0.7 to 2 ms longer than the one: a median of 6.8 ms instead of 6.1 for 27 pictures (40 asks each) and 41.1 ms instead of 39.1 for 675 (60 each).
For 5,400 the difference was lost in the spread: 1,182 ms instead of 1,243 (8 each).

## The change

`web:page` (`Backend/convex/web.ts`) decided whether the album may be shown and listed it, in one query.
Convex answers a repeated query from its cache, at no charge for the reads, only while the question is the same and nothing it read has changed.
The one query could not be kept: it takes the link's code, and it reads the clock to know the event's state.

- `web:page` still decides, at every request, from the Join Code, the event and its Host: 3 documents.
  For an album that may be shown it names the event in place of listing the pictures.
- `web:pictures` is new and only lists.
  It takes the event's id and reads no clock, so every visitor and every part shares one answer until a picture or a name changes.
- The `/web/page` route (`Backend/convex/http.ts`) asks the first and then, only with the id it has just been given, the second.

The Worker gets the same answer as before, so either can be deployed first.
The album's version ([Web Picture Page 155](web-picture-page-155.md)) is read with the list, so the two are always of one moment, and a later part does not read it again.
One picture's page is as it was, 7 documents.

`web:pictures` checks nobody.
It is internal, so nothing outside the deployment can call it, the route is its only caller, and the route's answer never carries the event's id.
It is not shared with the app's album (`reads.ts`), which names a removed picture where the web album must not.

A picture removed, a guest removed or the album switched off between the two queries shows as it does in an answer already on its way.
Each picture of a part is still asked for by itself, so switching off stops the very next one.

## What was checked

The code before this change (`f4c22c41`) and this change ran side by side in one deployment of Convex's own local backend, at the release the tests pin, and the Worker in workerd, on 30 December 2026.
Documents and bytes are from Convex's own function log.

- The two routes' answers were compared byte for byte: 662 answers, none different, none with an event's id in it.
  They cover an event that is scheduled, open, paused, full, ended, revealed, near its album's end, past it, gone and deleted, each with the web album on and off; the current code, a replaced one, another event's, an unknown one and malformed ones; the whole album and one picture; removed pictures, late pictures, a new guest name, a Host who left, and an album with no pictures.
  Each was asked twice, so the second list was a kept one.
- A new test in `local-backend/stage3.test.ts`, on Convex's own backend, opens the page, waits 18 seconds and asks for a part: the check reads 3 documents and the list comes from the cache.
  The wait matters, since Convex reuses even an answer that read the clock for up to 17 seconds.
  The test then switches the web album off, and the next page lists nothing and does not ask for the list.
  It failed against the code before this change, against a list that reads the clock, and against a check that ignores the switch.
- `web-album.test.ts` now also holds that the album's answer does not carry the event's id, and failed against a route that sent it.
- `npm run --prefix Backend typecheck`; `npm test --prefix Backend`, 214 of 214; `npm run --prefix Backend test:local-backend`, 25 of 25.
  The two edited tests then passed ten rounds in a row each.

## What was not checked

- Convex's cloud.
  Its cache is shared between customers on the smaller plans, so a list may be dropped sooner there, and the next part then reads the album once more.
  Section J of [the manual validation plan](manual-validation.md) opens the web album on it.
