# Group Films Side By Side 129

Coming back to the app asks the server about every Group Film the iPhone holds.
It asked about them one after another, and waited for each answer before the next question.
With 10 Group Films and a 300 ms round trip to the server that took 6.05 seconds.
Development and uploads of waiting pictures began only after all of it.
The app now asks about up to five Group Films at once, in the same order as before, and one at a time again as soon as the server does not answer.
The same return takes 0.61 seconds, and a waiting picture's upload begins 0.76 seconds after it instead of 6.20.

## What changed

- `GroupFilms.refresh` asks about every place side by side, at most five at a time, and then starts Development and uploads, as before.
- They are asked about in the order they were joined, as before, so no event is asked about later than it was.
- A place takes two questions, its standing and the member's view, and they go together.
  The standing is acted on first: where it says removed, deleted or gone, the member's view is dropped unread.
- For a Host's place the Host's view goes together with the standing, and the Host's view as a member follows them, as before.
- Once the server does not answer for one place, because the connection dropped or the server has too much to do, no place is asked about beside another any more.
  The places not asked about yet follow one at a time, one question after another until a place is answered for.
- Up to then each place has been asked about once, and now Development and uploads start.
  Only after that are the places without an answer asked about once more, one at a time and in the order they were joined, and no picture waits for it.
- A phone that could not get a sign-in token for a moment is told it is not signed in.
  That counts as no answer, so the place is asked about once more.
  It says nothing of the server or the connection, so places are still asked about side by side after it.
  Any other refusal is the server's word.
- A new pass takes over from one that is still running, which then asks about no further place.
- An answer that comes late never replaces one that was asked for after it, whether it is a member's view or a Host's view.
  It never undoes leaving or a new guest name either, where the server took that change after the question was asked.
- An answer changes only its own place, and only while the iPhone still holds that place as the same person.
- A picture that was still developing when its place was removed, withdrawn or deleted no longer waits to upload afterwards.
- A withdrawal the server is still owed is told before any later picture of that event is sent, whatever starts the upload, and while it cannot be told the picture waits.
  Only one is on its way at a time for an event.
- In a pass the guest sessions start one at a time (below), each beside its place's standing.
  An event's own page and an upload start theirs at once, as before.

## What could go wrong, and what holds it

A first version of this change asked about eight places at once and sent pictures before it asked.
Reading it against the version before showed what it put at risk, and each point was taken out of the code where that was possible.
A second reader then broke the next version in seven ways, which are the rows marked with a star, and three of those were in the app before this change too.
Measuring that again event by event showed one more: it asked about the newest events first, so on a first check at 300 ms the oldest of 10 had its news after 3.32 seconds instead of 0.91, and the oldest of 30 after 9.95 instead of 1.52.
The tests are in `App/Immersia/Tests/GroupFilmsTests.swift`, class `GroupFilmsRefreshTests`.
Each rule was broken in a copy of the code, 45 breaks in all, and each break made at least one of these tests fail.

| What could go wrong | What holds it now |
| --- | --- |
| A removed guest's waiting picture is offered to the server before the phone has learned of the removal | Uploads start after every place has been asked about, as before; `testAPassSendsPicturesOnlyOnceEveryPlaceHasAnswered` |
| * A withdrawal is turned away once, a later picture is sent, and the withdrawal told afterwards destroys it on the server; so before this change too | Every upload passes one place in the code that tells an owed withdrawal first; `testAPictureTakenAfterAWithdrawalWaitsUntilTheServerWasTold` and `testAWithdrawalIsToldOnceAtATimeAndOneMadeMeanwhileAfterIt` |
| * Leaving, or a new guest name, is undone on the phone by a member's view asked for before it; so before this change too | The person's own change counts as newer than every question asked before it; `testLeavingAndANewGuestNameAreNotUndoneByAViewAskedForBefore` |
| A pass asks more at once than the server takes | Five places are 10 questions of the 16 Convex's smallest deployment runs at once; after the first refusal the pass goes one at a time; `testAPlaceABusyServerTurnedAwayIsAskedAboutOnceMoreAlone` |
| * A crowded server costs more places their news than before | Every place without an answer is asked about once more, whatever became of the one before it; `testEveryPlaceABusyServerTurnedAwayIsAskedAboutOnceMore` |
| One dropped connection costs several places their news | They are asked about once more, one at a time; `testAfterADroppedConnectionPlacesAreAskedAboutOneAtATime` |
| * One failed request for a sign-in token costs a whole group of places its news | It counts as no answer, and the pass goes on side by side; `testAPlaceIsAskedAboutOnceMoreWhicheverQuestionHasNoAnswer`, `testPlacesStaySideBySideWhereASignInTokenCouldNotBeHad` and `testARefusalIsTheServersWordAndPlacesStaySideBySide` |
| * One question that fails late holds the pictures up for longer than before | No place is waited for twice before the pictures start; `testAPlaceTheConnectionFailedForHoldsNoPictureUp` |
| * A network that goes silent, also after the first answers of a first check, is waited for oftener than before | What is asked together is one wait, and each place after it is one; `testASilentNetworkIsWaitedForNoOftenerThanThereArePlaces` and `testAPlaceWithoutAStandingWaitsForNoGuestSession` |
| * Guest sessions start side by side, or a view without an answer counts as one, and no test notices | `testAFirstCheckStartsOneGuestSessionAtATime` and `testAPlaceIsAskedAboutOnceMoreWhicheverQuestionHasNoAnswer` |
| The oldest events have their news later than before, because the newest are asked about first | The order is the one before this change again; `testTenPlacesAreAskedAboutInTwoRoundTripsInTheOrderTheyWereJoined` |
| Events that failed together have their news later than they need to, because they are asked about again in the order they happened to fail | They follow in the order they were joined; `testEveryPlaceABusyServerTurnedAwayIsAskedAboutOnceMore` |
| A Host's event has its news later than before where its view as a member fails late | The Host's view is asked for beside the standing and shown before the other; `testAHostHasTheirOwnViewFirstAndEndsWithTheNewerOne` |
| An event opened right after a launch waits behind the sessions of all the others | A pass starts the sessions itself, one after another, so nothing else can stand in a line behind them |
| Two passes run beside each other | The earlier one asks about no further place, for the first time or once more; `testAReturnTakesOverFromThePassBefore` and `testAReturnTakesOverFromAPassThatAsksOnceMore` |
| Old news replaces newer news | Each answer knows when it was asked for; `testInWhateverOrderAnswersComeEveryPlaceEndsWithTheNewestNews`, `testAViewTheHostAskedForEarlierNeverReplacesANewerOne` and `testAViewAskedForEarlierNeverReplacesTheNewerOneOfTheOtherKind` |
| An answer for one person reaches the place of another, and deletes that person's waiting pictures | The place must still be held by the same person; `testAnAnswerForWhoeverHeldThePlaceBeforeLeavesTheNewGuestsPicturesAlone` and `testAHostsViewLeavesThePlaceOfWhoeverHoldsItMeanwhileAlone` |

`testInWhateverOrderAnswersComeEveryPlaceEndsWithTheNewestNews` lets the answers of two passes and an event's page go in 40 different orders.
One event is deleted meanwhile, one guest is removed with a picture waiting, one owes a withdrawal and has a later picture waiting, and one event is never answered for.
In every order the removed guest's picture is never offered, the withdrawal is told before the later picture, and every other place ends with the newest news.

Why no picture waits longer than before can be read from the order of the questions.
Until the uploads start each place is asked about once, and every wait is for one of a chain of different questions that were also asked, and waited for, one after another.
The same holds for the news of each event, since every question in its chain was also asked before that event's news came.
It does not hold where one fault, such as a cut connection, reaches several questions that are on their way together: those events are asked about again after the others (below).
Fault mixes made at random agree (below).

The access rules are the server's and are not changed: it checks every question, every upload and every picture again.
As before, a network that returns and the half-minute timer can start uploads while a pass still runs, and the server refuses what may no longer be sent.
Where a place has no answer when the uploads start, a removed guest's picture can be offered before the phone knows of the removal, as before, and the server refuses it.
Nothing new is stored: `places.json` and the upload queue keep their shape.
The version before opened a folder this one had written, with 5 events and 2 waiting pictures, and read every field of both the same.

An event's own page can still start a guest session while a pass starts another, as before this change.
Where the server refuses guest tokens the phone still holds, the places asked about together each start a new session at once.
Two of those can conflict on the server, and a place whose session failed so is asked about once more, alone.
The phone cannot see whether a withdrawal whose connection dropped still arrives at the server later, so it tells it again and sends the later picture only after an answer.
A first copy that the network delivered after that answer would still take the later picture, as before.

## How it was measured

The app's own `GroupFilms.refresh`, with the app's own network code, ran in an optimized build as a Mac program against a stand-in for the server on the same Mac.
The stand-in answers over TLS like the real server, and delays and shapes every byte to a set round trip and bandwidth.
The version before is commit 759ab2e, and the version after is commit a0b9ddb.
The two versions took turns, one launch each a round, and every number is the median of five rounds with the lowest and highest in brackets unless it says otherwise.
A time is how long Development and uploads of waiting pictures wait for the pass, which is also when every place has its news unless a line says otherwise.
"Return" is the app coming back while its guest sessions are good, and "first check" is the first one after a launch, when a guest has no session yet.

| Group Films, link | Before, seconds | After, seconds | Ratio |
| --- | --- | --- | --- |
| 1, 300 ms, return | 0.60 (0.60 to 0.61) | 0.30 (0.30 to 0.30) | 2.0 |
| 10, 300 ms, return | 6.05 (6.04 to 6.08) | 0.61 (0.61 to 0.62) | 9.9 |
| 30, 300 ms, return | 18.17 (18.15 to 18.22) | 1.84 (1.83 to 1.84) | 9.9 |
| 1, 60 ms, return | 0.13 (0.13 to 0.13) | 0.06 (0.06 to 0.07) | 2.0 |
| 10, 60 ms, return | 1.27 (1.25 to 1.29) | 0.14 (0.13 to 0.14) | 9.4 |
| 30, 60 ms, return | 3.76 (3.74 to 3.79) | 0.41 (0.40 to 0.41) | 9.2 |
| 10, 300 ms and 1 Mbit/s, return | 6.17 (6.15 to 6.19) | 0.67 (0.66 to 0.70) | 9.2 |
| 30, 300 ms and 1 Mbit/s, return | 18.54 (18.50 to 18.55) | 1.93 (1.91 to 1.98) | 9.6 |
| 1, 300 ms, first check | 1.52 (1.52 to 1.53) | 1.22 (1.22 to 1.22) | 1.2 |
| 10, 300 ms, first check | 9.09 (9.07 to 9.10) | 3.34 (3.33 to 3.35) | 2.7 |
| 30, 300 ms, first check | 27.88 (27.85 to 27.95) | 10.02 (10.02 to 10.03) | 2.8 |
| 10, 60 ms, first check | 1.89 (1.88 to 1.90) | 0.70 (0.69 to 0.71) | 2.7 |

The number of requests is the same in every row: 2 a place on a return, and 3 on a first check.
What fell is how many of them wait for another: a return with 10 Group Films is 20 round trips before and 2 after, which `testTenPlacesAreAskedAboutInTwoRoundTripsInTheOrderTheyWereJoined` holds.
An earlier version of this change was measured the same way in a Release build on an iPhone simulator with iOS 27.2, and a return with 10 Group Films took 6.07 seconds before and 0.62 after there.

A Host's return with 10 events they host took 9.67 seconds (9.66 to 9.71) before and 1.82 (1.82 to 1.85) after.
With one event it took 1.52 seconds and takes 1.21.
The two lists of the Account's events still follow at the end, one after the other.

## The server's limits

The functions the app calls have no rate limit of the project's own.
Convex's documentation gives its smallest deployment 16 queries at once, and five places with two questions each are 10.

A run of the project's own Convex functions on Convex's local backend showed a limit nothing states.
`guests:startSession` reads every session its guest has and adds one, so two of them for the same guest conflict, and Convex retries and at times gives up with an error.
With eight places at once on a first check, 1 to 6 of every 90 replies failed so in each of ten runs.
With the sessions started one at a time and all else side by side, none of 450 failed in five.
So a pass starts its guest sessions one at a time, in the order of the places, and the first check after a launch gains less than a return does.
Returns of guests and Hosts, eight places at once, had no failure in 300 and 450 replies.

The app's own refresh, before and after, was then run against those same functions, six runs each in turns, with 5, 10 and 30 events and no delay on the network.
On a first check, on a return and for a Host all 4,662 replies to each version were answers, and no pass was slower than before.
A first check of 30 events took 0.44 and 0.35 seconds, and a return 0.07 and 0.03.
Where the server refuses every token the phone still holds, up to five sessions start at once and conflict.
That took 0.22, 0.26 and 0.66 seconds with 5, 10 and 30 events instead of 0.08, 0.16 and 0.52, and one of 270 session starts failed, whose event had its news when it was asked about again.
With a round trip of 300 ms the same is 12.07 seconds before and 1.82 after, since fewer questions wait for another.

## Bad conditions

All are returns with 10 Group Films and a 300 ms round trip unless the line says otherwise, and "asked again" is when the pass has also asked about the places without an answer once more.

- No network, every connection refused: the pictures wait 0.02 seconds before and after, and with 30 Group Films 0.05 (0.04 to 0.06) and 0.06 (0.05 to 0.09); asked again after 0.04 and 0.11.
- A network that never answers, one run each: with one Group Film the pictures wait 39 seconds in both versions, with 3 they wait 159 before and 39 after, and with 10 they wait 579 before and 339 after.
  Asked again after 99, 219 and 939 seconds, which nothing waits for.
  The figures after with 10 are from commit 56d8117, which asks in the same way here.
- One place answering 5 seconds late to each question: 16.06 seconds before and 5.31 after, and the newest event's news is there after 16.06 seconds and after 0.92.
  With 2, 3 and 5 Group Films it is 11.21, 11.82 and 13.03 seconds before and 5.30 after in all three.
- One place answering an error: 5.75 seconds before and 2.13 after, asked again after 2.43, and the other nine have their news in both.
- The connection cut 200 ms into the return: 6.25 seconds (6.25 to 6.27) before, with news for 9 of 10 places; 2.63 (2.62 to 2.64) after, and news for all 10 after 4.45, for 30 requests instead of 19.
- A server that takes four questions at once and refuses any more: 6.46 seconds (6.46 to 6.51) before and 2.27 (2.27 to 2.27) after, with news for all 10 after 6.46 and 3.57 (3.56 to 3.90), for 26 to 28 requests instead of 20.
- Every guest token refused: 12.07 seconds before and 1.82 after.
- A picture waiting to upload: its upload was asked for 6.20 seconds into the return before and 0.76 after, and 9.22 and 3.48 into a first check.
  With one Group Film it was 0.76 and 0.45 into a return, and 1.67 and 1.37 into a first check.
- Slow cores, a 60 ms round trip, the program held on the Mac's efficiency cores: 1.27 seconds before and 0.14 after.
  That stands in for an older iPhone and is not a measurement of one.

The rest was run against a stand-in inside the program, which fails and delays single questions, with a 300 ms round trip.

- One question that fails after 5 seconds: with 2, 3, 5 and 10 Group Films the pictures wait 5.61, 6.21, 7.42 and 10.47 seconds before and 5.00 after in all four.
  Failing after 2 seconds it is 2.61, 3.22, 4.43 and 7.48 before and 2.00 in all four after.
- A network that goes silent after the first answers of a first check: with 1, 2, 3, 5 and 10 Group Films the pictures wait for 1, 2, 3, 5 and 10 time-outs before and for 1, 1, 2, 4 and 9 after.
- 270 mixes made at random, each with 1 to 10 Group Films, a guest or a Host, a return or a first check, and questions that fail once or every time or a network that goes silent from a moment on.
  In no mix did the pictures or the news of any event come later than before by more than a few hundredths of a second, and the median wait of the pictures was 3.63 seconds before and 1.24 after.
  No mix had less news when the pictures started or in the end, and in 144 more events had theirs: 1,085 of the 1,419 instead of 636, for 4,917 requests instead of 3,004.
- A withdrawal turned away once, with a later picture waiting: the server destroyed that picture in 4 of 4 runs before and in none after.
- Leaving, or a new guest name, while a member's view is on its way: undone on the phone before, and kept after.
- A crowded server with room for 10 questions, of which other phones hold a number that changes every 20 ms, with a 60 ms round trip and 1,200 places for each load:

| Held by others | Places without news in the end, before and after | Places without news when the pictures start, before and after | Requests refused a return, before and after |
| --- | --- | --- | --- |
| 0 to 10 | 15.7 % and 8.5 % | 15.7 % and 42.1 % | 1.8 and 7.8 |
| 4 to 10 | 27.0 % and 17.2 % | 27.0 % and 58.2 % | 2.9 and 11.8 |
| 8 to 10 | 55.6 % and 45.5 % | 55.6 % and 78.4 % | 6.1 and 18.9 |

## What is worse than before

- A crowded server is asked more and refuses more, as the table shows.
  The pictures start about twice as early there, after 0.7 seconds instead of 1.3 to 1.6, so fewer places have their news at that moment.
  Counted from the return, as many places have news as before or more at every moment from a quarter of a second to 3 seconds, to within three places in a hundred.
- Where several places are without an answer when the pictures start, a removed guest's picture is more often offered before the phone knows of the removal, and the server refuses it.
- A place without an answer is asked about twice, so a condition that lasts takes more requests: 62 instead of 32 for a Host with 10 events whose own view the server cannot give.
- One fault that reaches several places at once delays the news of those whose turn came early before, since they are asked about again after the others.
  After one failed request for a sign-in token on a first check with 10 Group Films, the second event has its news after 2.74 seconds instead of 1.21 and the third after 2.74 instead of 2.12.
  The first event, which had none before, has it after 2.74, and the others have theirs earlier than before.
  After a connection cut 200 ms into a return with 10, the second to fifth events have their news 1.2 to 2.1 seconds later than before, and the first, which had none, has it too.
  On the server that takes four questions at once, the third to fifth events have theirs 0.3 to 1.0 seconds later.
  An event that is open on the screen asks for itself and does not wait for any of this.
- Where the server refuses every token the phone still holds and answers within milliseconds, a pass takes 0.1 to 0.15 seconds longer, as the local backend showed above.

## Tests

The app's `GroupFilms` and its two test classes, `GroupFilmsRefreshTests` (27 tests) and `GroupFilmsTests` (6), were built as a Mac program and passed ten rounds in a row, with no retry.
The 45 breaks ran in the same program.
The 7 tests of `EventServerTests` passed as a Mac program too, and the one this change added passed ten times in a row and failed once any held token was forgotten.
On iOS each of them ran once at this version, in the pull request's checks: the 33 tests of the two classes passed on an iPhone simulator with iOS 26.2, among the 234 hosted tests that all passed.
The 4 tests of `GroupFilmUITests`, which this change does not edit, passed once on an iPhone simulator with iOS 26.5.
The ten rounds ran only as a Mac program and not on iOS.

## What is not shown

- No real iPhone, mobile network or hosted Convex deployment was measured, so how much faster a return is there is not known.
  What the app does when that service refuses or does not answer is held by the tests above.
- The local backend answers within milliseconds, so conflicts on the hosted service may be rarer or more frequent than the counts above.
