# Damaged Waiting Picture 160

In a Group Film, a developed picture damaged while its copy waited to be sent was sent as it was, and its original was then deleted.
Such a copy is no longer sent.
The picture is made again on the phone and sent, and its original goes only once the server holds the picture as it was developed.

## What was wrong

The upload queue keeps its own copy of each developed picture until the server confirms it, for as long as the phone has no connection.
It kept no checksum of what it took.
The uploader told the server the checksum of whatever the file held as it was sent, so the server found a damaged file whole and confirmed it.
On that word the phone deletes the original (V2-FR-36), the only copy the picture could have been developed from again.
[Damaged Instant Print 158](damaged-instant-print-158.md) closed the same fault one step earlier, where a stored Instant print is read to be queued, and named this one as left.

## What changed

- The queue records the SHA-256 of the developed picture and of its viewing copy as it takes them, from the bytes it was given.
- Before the uploader tells the server anything of a queued picture, it compares the checksums it is about to announce with that record.
  A picture that differs, or whose files cannot be read, is not announced.
- Such a picture still counts as waiting, so neither the page nor the mini-app says that every picture is sent.
- Development, which runs every half minute while the app is open, takes it up again as it does any picture that is not queued.
  A Disposable or 6×6 picture is developed again from its original, and an Instant print is read again from the stored one, which 158 holds to its own record.
  The new copy takes the place of the changed one and goes with the next pass.
- A copy that can never be made again, such as an Instant's whose stored print is damaged too, stays unsent with its original kept, and the shooter reads the notice of 158.
- A picture that an earlier build queued has no recorded checksums, so it is made again once before it is sent.
- A copy whose manifest cannot be read is cleared and made again.
  Until then it is not counted as waiting, as no picture is before it is queued.
  Before, it was neither sent nor counted, for good.
  [Pictures That Stay 164](pictures-that-stay-164.md) has since had it counted meanwhile too: a picture counts as waiting from the moment it is saved.

A file that changes after the comparison, while it leaves the phone, differs from what was announced, and the server refuses it as before.

## What was shown

On 28 and 29 December 2026, in Debug builds on an iPhone 17 simulator with iOS 27.2, against the Debug stand-in server.
Main at `fa9347c0` and the change went through the same steps in a trial test, which is not kept.
It joined a Group Film, took three pictures without a connection, changed one byte in the middle of the second one's waiting copy, gave the connection back, and let the app's own half-minute timer run with the event's page open.

The times are counted from the moment the connection was back.

| | Main | With the change |
| --- | --- | --- |
| First pass, 26.6 to 27.7 s | The page says "All your pictures are sent" | The page says "1 waiting to send, 2 sent" |
| Second pass, 57.4 to 57.7 s | None: nothing waits | The page says "All your pictures are sent" |
| Pictures 1 and 3 | Sent as they were developed | The same |
| Picture 2, damaged | Sent damaged | Not sent in the first pass, then sent as it was developed |
| Picture 2's original | Deleted after the damaged picture was confirmed | Deleted after the picture as developed was confirmed |

The Disposable and the Instant gave the same result.

## What holds it

- `testACopyDamagedWhileItWaitsIsNotSentAndThePictureGoesOnceDevelopedAgain` in `GroupFilmsTests` changes one byte of a waiting copy, for a Disposable and for an Instant, in the app's own Group Films.
  The server hears nothing of the damaged copy, the original stays and the picture counts as waiting; after the timer's next turn the server is told the checksum of the picture as it was developed, and only then does the original go.
- `testAPictureWhoseCopyIsNotAsItWasQueuedIsSentOnlyOnceQueuedAgain` in `UploadQueueTests` runs the real queue and uploader with a changed or missing viewing copy, a missing developed file, a changed manifest, and a manifest from an earlier build.

Against main's three source files the first of them fails for both Cameras: the damaged picture is announced, its original is gone, nothing counts as waiting, and the picture as developed never goes.
The second fails against each of five breaks: nothing compared, only the developed file compared, an unreadable file left as it is, an unreadable manifest left as it is, and a changed copy left in the queue.

Hosted tests ran on an iPhone 17 simulator with iOS 27.2, and package tests on a Mac:

- All 13 tests of `GroupFilmsTests`, which share the stand-in changed below, passed ten rounds in a row.
- `testAPictureWhoseCopyIsNotAsItWasQueuedIsSentOnlyOnceQueuedAgain` passed ten rounds in a row.
- `swift test` in `Packages/ImmersiaServer` ran 111 tests with no failure and skipped the 4 that need a local backend.
- The hosted suite without its two StoreKit classes ran 298 tests, and its one failure was the test fault below, fixed since.

The first ten rounds failed, each on the Instant's original, and the fault was the test's.
Its stand-in server kept one count of used exposures for every event, so the Instant's Roll began at exposure 2 while the test looked for exposure 1.
The real server counts by event, and so does the stand-in now.

## What stays as it was

- The capture time beside a waiting picture has no checksum of its own.
  Damage that leaves the manifest readable with another time would be sent with that time.
- A changed copy whose original is gone already cannot be made again, so it stays unsent and counts as waiting.
  An original goes only after the server's word and its copy right after it, so this needs the app stopped between those two.
- Only what waits in the queue is held to a record here.
  The original itself is not compared with anything before a Disposable or 6×6 picture is developed from it.

## What is not proven

No physical iPhone and no real server was used.
How often a waiting file is damaged on a real iPhone is not known; it needs a fault in the phone's storage while a picture waits for a connection.
