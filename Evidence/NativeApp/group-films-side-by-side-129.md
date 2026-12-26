# Group Films Side By Side 129

Coming back to the app asks the server about every Group Film the iPhone holds.
It asked about them one after another, and waited for each answer before the next question.
With 10 Group Films and a 300 ms round trip to the server that took 6.07 seconds, and the event opened last, the one at the top of the list, had its news last.
Development and uploads of waiting pictures began only after all of it.
The app now asks about up to five Group Films at once, the newest first, and one at a time again as soon as the server does not answer.
The same return takes 0.62 seconds, and a waiting picture's upload begins 0.77 seconds after it instead of 6.21.

## What changed

- `GroupFilms.refresh` asks about every place side by side, at most five at a time, and then starts Development and uploads, as before.
- A place takes two questions, its standing and the member's view, and they go together.
  The standing is acted on first: where it says removed, deleted or gone, the member's view is dropped unread.
- Once the server does not answer for one place, because the connection dropped or the server has too much to do, no place is asked about beside another any more.
  The places without an answer are asked about once more, until one of them has no answer again, and then the places not asked about yet follow, each alone, as before this change.
- A new pass takes over from one that is still running, which then asks about no further place.
- An answer that comes late never replaces one that was asked for after it, for a member's view and for a Host's view.
- An answer changes only its own place, and only while the iPhone still holds that place as the same person.
- A Host's own view is asked for after the member's view, so the newest answer is the last one written.
- A picture that was still developing when its place was removed, withdrawn or deleted no longer waits to upload afterwards.
- In a pass the guest sessions start one at a time (below).
  An event's own page and an upload start theirs at once, as before.

## What could go wrong, and what holds it

A first version of this change asked about eight places at once and sent pictures before it asked.
Reading it against the version before showed what it put at risk, and each point was taken out of the code where that was possible.
The tests are in `App/Immersia/Tests/GroupFilmsTests.swift`, class `GroupFilmsRefreshTests`, unless the line names another file, and each was seen to fail against a copy with that point broken.

| What could go wrong | What holds it now |
| --- | --- |
| A removed guest's waiting picture is offered to the server before the phone has learned of the removal, or before a withdrawal is told | Uploads start after every place has been asked about, as before; `testAPassSendsPicturesOnlyOnceEveryPlaceHasAnswered` |
| A pass asks more at once than the server takes | Five places are 10 questions of the 16 Convex's smallest deployment runs at once; after the first refusal the pass goes one at a time; `testAPlaceABusyServerTurnedAwayIsAskedAboutOnceMoreAlone` |
| One dropped connection costs several places their news | They are asked about once more, each alone; `testAfterADroppedConnectionPlacesAreAskedAboutOneAtATime` |
| With no network the pass keeps asking | It waits no oftener than it has places, and gives up at most a tenth of a second later than before (below); `testWithNoAnswerAtAllAPassWaitsNoOftenerThanItHasPlaces` |
| An event opened right after a launch waits behind the sessions of all the others | Only a pass has a line, one of its own; `testAnEventsPageNeverWaitsBehindTheLine` in `EventClientTests` |
| Old news replaces newer news | Each answer knows when it was asked for; `testInWhateverOrderAnswersComeEveryPlaceEndsWithTheNewestNews`, `testAViewTheHostAskedForEarlierNeverReplacesANewerOne` and `testTheHostsOwnViewHasTheLastWordOnTheirEvent` |
| An answer for one person reaches the place of another, and deletes that person's waiting pictures | The place must still be held by the same person; `testAnAnswerForWhoeverHeldThePlaceBeforeLeavesTheNewGuestsPicturesAlone` |

`testInWhateverOrderAnswersComeEveryPlaceEndsWithTheNewestNews` lets the answers of two passes and an event's page go in 40 different orders.
One event is deleted meanwhile, one guest is removed with a picture waiting, one owes a withdrawal and has a later picture waiting, and one event is never answered for.
In every order the removed guest's picture is never offered, the withdrawal is told before the later picture, and every other place ends with the newest news.

The access rules are the server's and are not changed: it checks every question, every upload and every picture again.
As before, a network that returns and the half-minute timer can start uploads while a pass still runs, and the server refuses what may no longer be sent.
Nothing new is stored: `places.json` and the upload queue keep their shape, so the version before reads what this one wrote.

An event's own page can still start a guest session while a pass starts another, as before this change.
A place's two questions go together even when places are asked about one at a time, so the way back is one place at a time and not one question at a time.

## How it was measured

The app's own `GroupFilms.refresh` ran in a Release build on an iPhone simulator with iOS 27.2, against a stand-in for the server on the same Mac.
The stand-in answers over TLS like the real server, and delays and shapes every byte to a set round trip and bandwidth.
The version before is commit 759ab2e, and the version after is commit 16da587.
The two versions took turns, one launch each a round, and every number is the median of five rounds with the lowest and highest in brackets unless it says otherwise.
"Return" is the app coming back while its guest sessions are good, and "first check" is the first one after a launch, when a guest has no session yet.

| Group Films, link | Before, seconds | After, seconds | Ratio |
| --- | --- | --- | --- |
| 1, 300 ms, return | 0.61 (0.61 to 0.61) | 0.31 (0.30 to 0.31) | 2.0 |
| 10, 300 ms, return | 6.07 (6.07 to 6.08) | 0.62 (0.61 to 0.62) | 9.8 |
| 30, 300 ms, return | 18.24 (18.20 to 18.26) | 1.87 (1.85 to 1.88) | 9.8 |
| 1, 60 ms, return | 0.13 (0.12 to 0.13) | 0.06 (0.06 to 0.07) | 2.2 |
| 10, 60 ms, return | 1.25 (1.24 to 1.26) | 0.14 (0.14 to 0.14) | 8.9 |
| 30, 60 ms, return | 3.80 (3.76 to 3.85) | 0.43 (0.42 to 0.45) | 8.8 |
| 10, 300 ms and 1 Mbit/s, return | 6.18 (6.17 to 6.19) | 0.67 (0.66 to 0.67) | 9.2 |
| 30, 300 ms and 1 Mbit/s, return | 18.55 (18.54 to 18.56) | 1.92 (1.91 to 1.93) | 9.7 |
| 1, 300 ms, first check | 1.53 (1.53 to 1.54) | 1.53 (1.53 to 1.54) | 1.0 |
| 10, 300 ms, first check | 9.11 (9.10 to 9.13) | 3.64 (3.64 to 3.65) | 2.5 |
| 30, 300 ms, first check | 27.95 (27.93 to 28.00) | 10.35 (10.34 to 10.37) | 2.7 |
| 10, 60 ms, first check | 1.89 (1.87 to 1.91) | 0.76 (0.75 to 0.77) | 2.5 |

The number of requests is the same in every row: 2 a place on a return, and 3 on a first check.
What fell is how many of them wait for another: a return with 10 Group Films is 20 round trips before and 2 after, which a hosted test holds.
Asking about eight places at once instead of five took the same 0.62 seconds with 10 Group Films and 1.25 with 30.

A Host's return with 10 events they host took 9.72 seconds (9.69 to 9.73) before and 1.83 (1.83 to 1.84) after.
With one event it took 1.51 seconds and takes 1.21.
The two lists of the Account's events still follow at the end, one after the other.

## The server's limits

The functions the app calls have no rate limit of the project's own.
Convex's documentation gives its smallest deployment 16 queries at once, and five places with two questions each are 10.

A run of the project's own Convex functions on Convex's local backend showed a limit nothing states.
`guests:startSession` reads every session its guest has and adds one, so two of them for the same guest conflict, and Convex retries and at times gives up with an error.
With eight places at once on a first check, 1 to 6 of every 90 replies failed so in each of ten runs.
With the sessions started one at a time and all else side by side, none of 450 failed in five.
So a pass starts its guest sessions one at a time, in the order of the places, and the first check after a launch gains less than a return does.
Returns of guests and Hosts, eight places at once, had no failure in 300 and 450 replies; five at once ask less, so those runs were not repeated.

## Bad conditions

All with 10 Group Films and a 300 ms round trip unless the line says otherwise.

- No network, every connection refused: a return gives up after 0.06 seconds (0.05 to 0.08) before and 0.11 (0.09 to 0.23) after; with 30 it is 0.17 (0.16 to 0.43) and 0.26 (0.24 to 0.60), and with one 0.02 in both.
  This is the only condition measured that is slower than before: a place asks its two questions together where it stopped after the first, and one place is asked about twice.
- A network that never answers, one run each: a return with one Group Film gave up after 39 seconds in both versions, with 3 after 159 before and 99 after, and with 10 after 579 before (measured at commit 9ad6934, whose code for this is the same) and 399 after.
- A server that takes four questions at once and refuses any more: 6.49 seconds (6.48 to 6.50) before and 3.26 (2.94 to 3.32) after, with news for all 10 in both, for 26 to 28 requests instead of 20.
- The connection cut 200 ms into the return: 6.29 seconds (6.27 to 6.31) before, with news for 9 of 10 places; 3.86 (3.85 to 3.89) after, with news for all 10, for 30 requests instead of 19.
- One place answering an error: 5.76 seconds (5.75 to 6.33) before and 2.14 (1.84 to 2.17) after, and the other nine have their news in both.
- One place answering 5 seconds late to each question: 16.07 seconds before and 5.31 after; the newest event's news was there after 16.07 seconds and after 0.62.
- Every guest session run out: 12.12 seconds before and 3.64 after, since the new sessions start one at a time.
- A picture waiting to upload: its upload was asked for 6.21 seconds into the return before and 0.77 after, and 9.23 and 3.80 into a first check.
  With one Group Film it was 0.76 and 0.46 into a return, and 1.68 and 1.69 into a first check.
- Slow cores, a 60 ms round trip, the app moved to the Mac's efficiency cores: 1.28 seconds before and 0.15 after.
  That stands in for an older iPhone and is not a measurement of one.

## What is not shown

- No real iPhone, mobile network or hosted Convex deployment was measured, so how much faster a return is there is not known.
  What the app does when that service refuses or does not answer is held by the tests above.
- The local backend answers within milliseconds, so conflicts on the hosted service may be rarer or more frequent than the counts above.
