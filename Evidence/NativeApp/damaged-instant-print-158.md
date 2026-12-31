# Damaged Instant Print 158

In a Group Film, an Instant print damaged on the iPhone after it developed was sent as it was, and its original was then deleted.
Such a print is no longer sent.
Its original stays on the iPhone, and the shooter is told.

## What was wrong

An Instant print develops at the camera and is stored with the SHA-256 of its file.
`EventPictureDevelopment.developed` read that file back to send it and never compared the two.
The phone then told the server the checksum of whatever it had read, so the server found the damaged file whole and confirmed it.
On that word the phone deletes the original (V2-FR-36), the only copy the picture could have been developed from again.
Saving a personal Film's print to Photos and removing its original both make the comparison already.

## What changed

`developed` compares the bytes it read with the print's record before it hands them on, and refuses a print that differs.
The app treats that as it treats any picture that cannot be developed: it tries three times, half a minute apart, then says so on the event's page.
The Roll's other pictures are sent as before.

## What was shown

On 28 December 2026, in Debug builds on an iPhone 17 simulator with iOS 27.2, against the Debug stand-in server.
Main at `e885179a` and the change were built with the same trial test, which is not kept.
It joined an Instant Group Film, took three pictures, damaged the stored files of two prints, opened the event's own page and let the app's half-minute timer run.

| Stored print | Main | With the change |
| --- | --- | --- |
| Whole | Sent with its recorded SHA-256, original deleted | The same |
| Cut in half | Sent with another SHA-256, original deleted | Not sent, original kept |
| One byte changed | Sent with another SHA-256, original deleted | Not sent, original kept |
| What the page says | "All your pictures are sent" | After 60 seconds: "This iPhone could not develop a picture of Garden Party. It stays on this iPhone and is not sent undeveloped." |

## What holds it

`testADamagedInstantPrintIsNotSentAndItsOriginalStays` in `GroupFilmsTests` runs the app's own Group Films with the same two kinds of damage beside a whole print.
On main it fails on each kind of damage and on the missing notice.

## What stays as it was

- The damaged print is not made again from its original.
- With another picture sent, the page says "All your pictures are sent" under the notice, as main does for a Disposable picture that cannot be developed.
  [Pictures That Stay 164](pictures-that-stay-164.md) has since ended that.
- The upload queue keeps its own copy of each developed picture until it is sent.
  A copy damaged there is still sent, from any Camera, and its original deleted.
  [Damaged Waiting Picture 160](damaged-waiting-picture-160.md) has since ended that.

## What is not proven

No physical iPhone and no real server was used.
How often a stored print is damaged is not known.
