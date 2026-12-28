# Member View Reads 144

When Immersia becomes active it asks the server for the member's view of every Group Film it holds, for the 12 months an album is kept.
That reply read every picture row the member had sent, only to fill two lists no app reads.
It now reads 4 documents and about 1.5 KB however many pictures the member sent, where a full Disposable Roll took 31 documents and 20.6 KB.

## What was read for nothing

`joining:memberView` (`Backend/convex/joining.ts`) read the member's rows of `pictures` and returned the exposure numbers as `storedExposures` and `removedExposures`.
`MemberView` in `Packages/ImmersiaServer` declares both, and nothing reads them: not the app, the App Clip or the web Worker, on `main` or any other pushed branch. Only tests did.
What still waits to upload comes from the phone's own upload queue, as V2-FR-34 and V2-FR-35 ask.

## The change

The function no longer reads the pictures and returns both lists empty.
The two keys stay because `MemberView` requires them, so an installed app fails on a reply without them.
An app built from this change reads an older server's reply as before.
Who may ask, who is refused and every other field are as they were.

## How it was measured

The old function is `main`'s at commit e885179a, and the new one is this change on top of that commit.
Convex's own local backend ran at the release the repository pins, with MinIO in place of R2.
Pictures were sent through the shipping upload functions.
Documents and bytes are from the backend's function log.
One deployment held the old and the new function side by side, and they answered in turn over the same rows.
The untouched function was then counted alone, in a deployment of its own.
Each row below is five calls of each function, every one with a fresh guest token, so Convex's cache answered none.
All five calls gave the same counts.

| Member | Documents before | Documents after | Bytes read before | Bytes read after | Reply before | Reply after |
| --- | --- | --- | --- | --- | --- | --- |
| 27 pictures | 31 | 4 | 20,587 | 1,498 | 639 bytes | 568 bytes |
| 10 pictures | 14 | 4 | 8,568 | 1,498 | 588 bytes | 568 bytes |
| No picture | 4 | 4 | 1,497 | 1,497 | 566 bytes | 566 bytes |
| 27 pictures, one removed, after the reveal | 31 | 4 | 20,278 | 1,527 | 642 bytes | 572 bytes |

- The untouched function alone gave the same counts as in the table.
- In all four cases the two replies had the same keys, and the same value in every field but the two lists.
- A wrong guest token was refused by both with the same code.
- `joining:standing`, which the app asks beside it, reads 4 documents and 1,457 bytes and did not change, so the two questions of a return to the app go from 35 documents and 22,044 bytes to 8 and 2,955 for each event with a full Roll.
- The median call took 1.3 to 1.9 milliseconds before and 1.1 to 1.4 after on this local backend, a difference nobody will feel.

At Convex's published $0.22 per GB of database reads, past the free first one, this saves about $4.20 a month at 1,000 events a month of 25 members with full Rolls, if each member returns 40 times in the 12 months, and $1.05 at 10 times.
How often members return is assumed; nobody has measured it.
Convex's cache answered the same question with the same token up to 16 seconds later, and after 20 seconds it was read again, so quick repeats were already free.

## Tests

- `events.test.ts`, "the member's view reads the same rows whatever the Roll holds", counts the documents before and after a guest sends three pictures, and requires both lists in the reply.
  It fails on the function as it was, and with the read kept but the lists empty it fails on the count, 7 documents where 4 are expected.
- Four tests had used `storedExposures` as proof that a picture arrived, and now read it elsewhere.
  `album.test.ts` and `control.test.ts` read the pictures table, `LocalBackendTests` compares the Host's count of arrived pictures before and after, and `stage3.test.ts` checks the exposure numbers in the revealed album in place of `HandOffServerTests`.
  All four fail on a server that answers "stored" without recording it.
  `HandOffServerTests` keeps its checks of the member's place and name, and fails when the member's view gives a wrong name.
- The function tests passed, 206 of 206, and so did all four stages and the teardown on the local backend, 23 of 23, with the app's Swift client in them.
  The Swift package's own run passed its other 106 tests.
- The three edited function test files, stage 1 and stage 3 each passed ten times in a row.

## Not proven

- No server deployment exists, so there is no bill or dashboard to compare with.
- The app itself was not run; its server client was, against the local backend.
- The Debug build's stand-in server (`DebugGroupFilms.swift`) still fills `storedExposures`, which nothing reads.
