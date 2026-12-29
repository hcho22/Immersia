# Damaged Waiting Picture 160

In a Group Film, a developed picture damaged while its copy waited to be sent was sent as it was, and its original was then deleted.
Such a copy is no longer sent.
The picture is developed again from its original and sent, and the original goes only once the server holds the picture as it was developed.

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
  Before, its picture was neither sent nor counted, for good.

A file that changes after the comparison, while it leaves the phone, differs from what was announced, and the server refuses it as before.

## What was shown

On 28 December 2026, in Debug builds on an iPhone 17 simulator with iOS 27.2, against the Debug stand-in server.
Main at `fa9347c0` and the change ran the same trial test, which is not kept.
It joined a Group Film, took three pictures without a connection, changed one byte in the middle of the second one's waiting copy, gave the connection back, and let the app's own half-minute timer run with the event's page open.

AFTER_TABLE

## What holds it

- `testACopyDamagedWhileItWaitsIsNotSentAndThePictureGoesOnceDevelopedAgain` in `GroupFilmsTests` changes one byte of a waiting copy, for a Disposable and for an Instant, in the app's own Group Films.
  The server hears nothing of the damaged copy, the original stays and the picture counts as waiting; after the timer's next turn the server is told the checksum of the picture as it was developed, and only then does the original go.
- `testAPictureWhoseCopyIsNotAsItWasQueuedIsSentOnlyOnceQueuedAgain` in `UploadQueueTests` runs the real queue and uploader with a changed or missing viewing copy, a missing developed file, a changed manifest, and a manifest from an earlier build.

HOLDS

## What stays as it was

- The capture time beside a waiting picture has no checksum of its own.
  Damage that leaves the manifest readable with another time would be sent with that time.
- Only what waits in the queue is held to a record here.
  The original itself is not compared with anything before a Disposable or 6×6 picture is developed from it.

## What is not proven

No physical iPhone and no real server was used.
How often a waiting file is damaged on a real iPhone is not known; it needs a fault in the phone's storage while a picture waits for a connection.
