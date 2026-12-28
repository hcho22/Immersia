# Upload Pass 141

While a pass over the upload queue ran, a Group Film picture the server had already stored was developed again, asked for again and counted again, and the event's page went on counting it as waiting.
Each picture is now done with as soon as the server answers for it.
A Roll of 27 on a slow link takes 27 developments and 27 upload requests, where it took 50, and the count on the page follows each picture.

## What was wrong

`GroupFilms.uploadPass` deleted originals and raised the count of sent pictures only once the last picture of the pass had been answered for.
Until then a stored picture was out of the queue with its original still there, which is what Development looks for.
So the half-minute timer developed it and queued it again.
The next pass asked the server for it again, was told it is stored, and counted it as sent a second time.
[Pictures Sent Once 135](pictures-sent-once-135.md) found this and left it as a fault of its own.

## What changed

- `UploadQueue.run` tells the app of each result as it comes, once however many copies of the picture went.
  The app then deletes the picture's original and counts, before the next picture is sent.
- The original goes on the same condition as before, the server's confirmation of the whole picture (V2-FR-36), only sooner.
- The queue keeps the picture until the app has dealt with it, so Development never finds one that has an original and is not queued.
  Meanwhile no pass sends it again or waits for it, and it no longer counts as waiting.
- A refusal is dealt with at once too.
  One that means the event has ended empties the queue in the middle of the pass, and the pass asks for none of the pictures that are gone.

Leaving the app, the server, what is sent and what is stored on the phone are unchanged.

## How it was measured

On 27 December 2026, in Debug builds on one iPhone 17 simulator with iOS 27.2, on an Apple silicon Mac that other work shared.
The app at commit `0902dbc9` and the change were built with the same measuring test and ran in turn, twice each.
The test drives the app's own `GroupFilms`, its half-minute timer included, against the Debug stand-in server behind a simulated link.
A picture is stored once the link has given it its full time, and two sent at once get half the link each.
A development was counted by the moment each queued copy was made, so nothing was added to the app for the count.

| A whole Roll, app open | Before, both runs | After, both runs |
| --- | --- | --- |
| 27 pictures at 2.4 s each: developments | 50 and 51 | 27 and 27 |
| - upload requests | 50 and 51 | 27 and 27 |
| - pictures counted as sent | 50 and 51 | 27 and 27 |
| - "All your pictures are sent" after | 92.6 s and 92.7 s | 68.2 s and 68.2 s |
| 6 pictures at 12 s each: developments | 10 and 10 | 6 and 6 |
| - upload requests | 10 and 10 | 6 and 6 |
| - pictures counted as sent | 10 and 10 | 6 and 6 |
| - "All your pictures are sent" after | 90.6 s and 90.5 s | 73.4 s and 73.4 s |

The server had the last picture after 68 to 70 seconds for the 27 and 73 to 75 for the 6, in both versions.
Before the change the page said so 15 to 25 seconds later; after it, at once.
In the first run of the 27 before the change, the page said "27 waiting to send, 0 sent" for 65 seconds, then "23 waiting to send, 27 sent" for 22 seconds.
After it, the page moved with each picture and never counted one twice.

Leaving the app half a picture into a pass over 8 gives the same result in both versions, since [135](pictures-sent-once-135.md) had already dealt with it: 6 pictures stored after 30 seconds at 4.4 seconds a picture, 3 at 8.8 and 2 at 14, each asked for once.

## What it is worth

Each needless request is two function calls on the server, the action and the mutation it runs; it sends no picture again and makes no storage request.
If every Roll of 1,000 events of 25 Rolls a month were sent in one pass of 27 pictures at 2.4 seconds each, that would be about 1.2 million calls, or about $2.60 a month at the published $2.20 per million, past the free first million.
A pass shorter than the half-minute timer makes few or none, so a real month would cost less.
The gain is mostly the guest's: a count that is true, and about half the developments on a slow link.

It costs one more reading of the queue's folder for each picture sent, 378 small files in all for a Roll of 27, away from the main thread.

## What holds it

Two tests in `UploadPassesTests` run the real queue with a sender and an app that the test holds:

- `testAPictureSentTwiceIsDealtWithOnceAndStaysQueuedMeanwhile`: a picture whose connection hangs goes twice, and the app is told of it once.
  Until the app has dealt with it the picture stays in the queue, no longer waits, and no pass sends it a third time or waits for it.
- `testClearingAnEventDeletesThePictureBeingDealtWith`: deleting an event meanwhile takes that picture too.

Two tests in `GroupFilmsTests` run the app's own Group Films in the simulator:

- `testEachPictureIsDoneWithBeforeTheNextOneIsSent`: while the second picture is being sent, the first is counted, its original is gone, the second's is not, and a Development started then queues nothing.
- `testAnEventDeletedDuringAPassLeavesNothingAndAsksForNoOtherPicture`: the second picture of three is refused because the event is gone, and the third is never asked for.

The two in `GroupFilmsTests` failed on the app without the change.
At least one of the two in `UploadPassesTests` failed on each of six breaks: the app told of both copies, not told at all, the picture out of the queue before the app is told, a pass under way or a later one that takes the picture up again, and clearing an event that passes it over.
All four passed ten rounds in a row with the change.
That each file leaves the phone once when the app is left is held by the tests of [135](pictures-sent-once-135.md).

The package's suite passed, 110 tests with 4 skipped, which need a local backend.
The hosted `ImmersiaTests` passed, 251 tests, without the two StoreKit suites.
The 4 Group Film screen tests passed, and 4 of the mini-app's 5.
The fifth, `testAGuestGoesFromTheLinkToTheShootingScreenWithANameAndOneTapAndIsNeverAskedToSignIn`, stops at iOS's camera question, before a picture is taken: on iOS 27.2 the question's Allow button holds a second button of the same name, and the test taps by that name alone.
It stopped at the same line on the app at commit `594bd89c`, without this change, and was left as it is.

## What stays as it was

A Host who deletes an event while their own iPhone is sending pictures to it can be told that its Host deleted it, when the server refuses a picture in the moment before the app has forgotten the event.
That was so before for the last picture of a pass, and for the half-minute check; it can now follow any picture of a pass.

## What is not proven

No physical iPhone and no real server or storage was used, so what iOS allows after leaving, and a real mobile link, are not known; S04 of [the manual validation plan](manual-validation.md) covers both.
The simulated pictures are small, so the time and heat a phone saves by not developing them again were not measured.
