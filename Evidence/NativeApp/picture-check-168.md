# The Picture Check 168

Every Group Film picture, from the app and from the mini-app, is now checked for nudity on the iPhone that took it before it can be sent.
A picture at 0.5 or more stays on the iPhone, out of the album, and only the person who took it is told (V2-FR-75, [ADR 0041](../../2026-09-29-film-camera-experience-v1/adr/0041-each-group-film-picture-is-checked-on-the-iphone-before-it-is-sent.md)).
Before this, nothing filtered a picture: a report, the Host or support removed it after the reveal.

## What was built

- **The model.** Yahoo's open_nsfw in Core ML with 8-bit weights, 6,056,457 bytes compiled, in the app and in the mini-app.
  `Probes/PictureCheck/README.md` says where it came from and how it was made.
- **The check.** `PictureCheck.swift` scores the original and the 1600-pixel copy of the developed picture, each squashed to 256 by 256 and an Instant without its white card, and takes the average.
  The model is loaded once for each pass of Development, runs on the processor alone, off the main thread, and is let go after.
- **Where it sits.** `GroupFilms.developPending` checks each picture right after it is developed, before it enters the upload queue.
- **The rule at the door.** Each queued picture carries the version of the check it passed, and the sender refuses one that lacks it, whatever starts the upload.
  A picture queued by an app from before the check is developed and checked first.
- **A failed check.** It is tried again as Development is, and after three failures the picture stays on the iPhone and the page says so.
- **What is kept.** The number of each exposure held back, in this iPhone's record of its place in the event.
  The score is never written down.
- **What the person sees.** A note and a count before the reveal; after it the picture under "Held back", with Save to Photos (the share sheet in the mini-app) and Delete.
  The picture is developed again from its original to be shown, so no second copy is kept.
- **When it goes.** On Delete, Withdraw Before Reveal, being removed, deleting the identity or the event, and the album's end.
- **The words.** The sharing rule on the Join Confirmation and on Load Film ends "Each picture is checked on your iPhone for nudity before it is sent."
  Settings has a Licenses row, and the mini-app a Licenses button, with Yahoo's notice.

## What the check can and cannot do

These numbers were measured before the cutoff was chosen, on a Mac, over pictures developed as the Disposable, the Instant and the 6×6:

| Pictures | At 0.5 |
| --- | --- |
| Nudity or sex | 72 in 100 held back |
| Parties, dances and groups | 3 in 1,000 held back wrongly |
| Swimwear, beaches and pools | 7 in 100 held back wrongly |
| Underwear | 19 in 100 held back wrongly |

So more than a quarter of the pictures it is there for pass.
It does not look for violence, hate, drawings, text or age, and it does not recognize known illegal pictures; those are left to reports, the Host and support.
It reaches no picture already in an album or sent by an older version of the app.

## Scores on iOS and on a Mac

The scores the model was chosen on were measured on a Mac.
iOS rounds its half-precision numbers differently, so the same pictures were scored in the iOS 27.2 simulator too, on the processor alone.
Over 80 crops of the four paintings, 20 of them between 0.2 and 0.8, the two differ by 0.007 at most and by 0.001 on average, and never in the verdict at 0.5.
One even skin color, (220, 170, 140), which is no picture, scores 0.214 on the Mac and 0.167 on iOS, so the test allows that color more room than the others.

## Results

On an iPhone 17 simulator with iOS 27.2, on a Mac with Xcode 27.

The whole suites, run once on the first complete version:

- The hosted tests passed: 329 run, 0 failures. The two StoreKit suites were left out, since they need an iOS 26.2 simulator, which that Mac does not have; CI runs them.
- The server package's tests passed: 114 run, 5 of them skipped: four need the local stand-ins for the server, and one a disk that protects a locked file.
- The App Clip with the model and its license was 10,946,003 bytes uncompressed in each of its three variants, under the project's 12,000,000 and Apple's 15,000,000. The plan expected about 10.6 million.
- The Release build held none of the test code, the pictures to check at launch included.

After the changes that a review asked for, on top of the merged privacy pages:

- The hosted tests of the check, the held pictures, the hand-off from the mini-app and the Group Films passed: 41 run, 0 failures. They score the four paintings and the plain pictures with the model in the app.
- The six screen tests of the held pictures, their section and actions, the license, Load Film and the Join Confirmation passed in the app, and all nine of the App Clip's passed.
  One of the nine has the App Clip's own model check two paintings at launch: it holds back the nude and sends the portrait.

On top of the change that lets support block a person from every Group Film:

- The App Clip is 11,017,895 bytes uncompressed in each of its three variants, still under both limits.
- The hosted tests of the Group Films passed in ten rounds of 93, and the screen tests of the Group Film and of the App Clip in three rounds each, with no failure.
- In the running app, its own model held back La Grande Odalisque and sent the Mona Lisa.

Findings on the way:

- The App Clip's Licenses button was 44 points tall to the eye only, and the accessibility audit found its small hit area. The frame now belongs to the button's label.
- The text-size test of landscape Settings stopped at L and XL. Settings is one row longer, which put the test's next drag on the Dynamic Island: the Island takes a finger put on it, and the list does not scroll. The test's drags in landscape now begin 70 points in, past the Island. The app was not at fault.
- A held picture that could not be developed once kept saying so after a later try worked. Each try now shows its own result. No test covers this one.
- With several pictures held back, the same two sentences stood beside each of them. They are now said once, above the pictures.
- A picture withdrawn while it is being checked was already left out of the held ones; a test now holds that.
- A picture taken while another was being developed and checked waited up to half a minute, until the app next looked. Nothing was lost or sent unchecked. Development asked for during a pass now starts as soon as that pass ends, and a test holds it. A repeated run of the App Clip's screen test found it.
- Sending had the same wait: a picture that passed its check while an earlier one was being sent waited up to half a minute, and the App Clip sends only while it is open. Sending asked for during a pass now starts again as soon as that pass ends, and a test holds it. A review found it.
- The text-size test of landscape Settings opened the Subscription page in one of 36 repeated runs. A drag began on plain text 14 points above that row, and iOS 27.2 gave the finger to the row, which opened when it lifted. The test's drags in landscape now begin 30 points clear of every control where the list leaves that room.
- The same test then stopped once in ten more rounds, 120 runs of it in all. The list's top edge came out below its bottom edge, and the crash report names that line. The likely cause is XCTest answering with portrait frames for a moment: the recording shows the screen stayed sideways, and the frames themselves were not logged. The test now reads the screen in one snapshot, and reads it again when it does not read as sideways. The app was not at fault.
- Once that was fixed, the same test opened the Privacy policy in two of its next ten rounds. Links stand 16 points apart there, so no place was 30 points clear, and both drags began in the gap between two links. The simulator's log shows a real request to open the page as the finger lifted. In both, the list began to scroll 0.151 and 0.153 seconds after the finger went down, which is when iOS hands a resting finger to the control near it (0.15 seconds). Of 108 such drags in one round's log, most began to scroll 0.138 to 0.150 seconds after the finger went down. The landscape drags now move without resting first, so the list scrolls about 0.05 seconds sooner.
  Measured apart, 140 drags with no rest at and beside the Terms of use row all scrolled and opened nothing. So did 140 that rested 0.05 seconds. Of 420 that rested 0.15, 0.3 or 0.6 seconds, one opened a page and about half did not scroll; 1,080 that rested 0.06 to 0.2 seconds opened none, and 478 of them did not scroll. Why those did not scroll is not known.
  A person's own drag can probably do the same, rarely: it would have to begin beside a row and start the list scrolling at that same moment. Nobody has tried it on an iPhone.
- The note kept with the chosen model had the scores of its last two paintings under each other's names. The test's expected scores were right, and `Probes/PictureCheck/README.md` says which is which.

## What this does not show

- The time and memory of the check on a real iPhone, and a photograph of a painting held back there: PC01 and PC02 in the [manual plan](manual-validation.md#the-picture-check-on-real-iphones-and-the-real-server).
- Whether App Review accepts the check as the filtering that guideline 1.2 asks for (RK-V2-06).
