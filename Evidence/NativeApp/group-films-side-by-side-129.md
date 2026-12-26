# Group Films Side By Side 129

Coming back to the app asks the server about every Group Film the iPhone holds.
It asked about them one after another, and waited for each answer before the next question.
With 10 Group Films and a 300 ms round trip to the server that took 6.06 seconds, and the event opened last, the one at the top of the list, had its news last.
Development and uploads of waiting pictures began only after all of it.
The app now asks about up to eight Group Films at once, the newest first, and starts Development and uploads before it asks.
The same return takes 0.62 seconds, and a waiting picture's upload begins 0.16 seconds after it instead of 6.27.

## What changed

- `GroupFilms.refresh` starts Development and uploads first, then asks about every place side by side, at most eight at a time.
- A place takes two questions, its standing and the member's view, and they go together.
  The standing is acted on first: where it says removed, deleted or gone, the member's view is dropped unread.
- An answer changes only its own place, and an answer for a place that has left the iPhone meanwhile changes nothing.
- One dropped connection can now cut off eight places instead of one, so the places the server did not answer for are asked about once more, and only once.
- A pass that is running is not doubled.
  A return from the background, or Guest places moved to an Account, starts a new pass, and the older one asks about no further place.
- A picture that was still developing when its place was removed, withdrawn or deleted no longer waits to upload afterwards.
- Guest sessions start one at a time (below).

## How it was measured

The app's own `GroupFilms.refresh` ran in a Release build on an iPhone simulator with iOS 27.2, against a stand-in for the server on the same Mac.
The stand-in answers over TLS like the real server, and delays and shapes every byte to a set round trip and bandwidth.
The version before is commit 9ad6934.
The two versions took turns, one launch each a round, and every number is the median of five rounds with the lowest and highest in brackets unless it says otherwise.
"Return" is the app coming back while its guest sessions are good, and "first check" is the first one after a launch, when a guest has no session yet.

| Group Films, link | Before, seconds | After, seconds | Ratio |
| --- | --- | --- | --- |
| 1, 300 ms, return | 0.60 (0.60 to 0.61) | 0.30 (0.30 to 0.31) | 2.0 |
| 10, 300 ms, return | 6.06 (6.05 to 6.10) | 0.62 (0.62 to 0.62) | 9.8 |
| 30, 300 ms, return | 18.24 (18.18 to 18.53) | 1.25 (1.24 to 1.26) | 14.6 |
| 1, 60 ms, return | 0.13 (0.13 to 0.13) | 0.07 (0.06 to 0.07) | 1.9 |
| 10, 60 ms, return | 1.30 (1.29 to 1.31) | 0.14 (0.13 to 0.15) | 9.3 |
| 30, 60 ms, return | 3.93 (3.93 to 3.94) | 0.31 (0.29 to 0.32) | 12.7 |
| 10, 300 ms and 1 Mbit/s, return | 6.23 (6.23 to 6.24) | 0.65 (0.64 to 0.65) | 9.6 |
| 30, 300 ms and 1 Mbit/s, return | 18.69 (18.68 to 18.71) | 1.32 (1.31 to 1.34) | 14.2 |
| 1, 300 ms, first check | 1.53 (1.53 to 1.54) | 1.54 (1.54 to 1.59) | 1.0 |
| 10, 300 ms, first check | 9.08 (9.07 to 9.09) | 3.64 (3.64 to 3.67) | 2.5 |
| 30, 300 ms, first check | 27.91 (27.87 to 27.98) | 10.34 (10.33 to 10.38) | 2.7 |
| 10, 60 ms, first check | 1.96 (1.96 to 1.97) | 0.78 (0.76 to 0.79) | 2.5 |

The number of requests is the same in every row: 2 a place on a return, and 3 on a first check.
What fell is how many of them wait for another: a return with 10 Group Films is 20 round trips before and 2 after, which a hosted test holds.

A Host's return with 10 events they host took 9.80 seconds (9.79 to 9.80) before and 1.86 (1.85 to 1.86) after.
With one event it took 1.53 seconds and takes 1.22.
A Host's own view of an event is still asked for after the event's standing, and the two lists of the Account's events still follow at the end, one after the other.

## The server's limits

The functions the app calls have no rate limit of the project's own.
Convex's documentation gives its smallest deployment 16 queries at once, and eight places with two questions each are 16.

A run of the project's own Convex functions on Convex's local backend showed a limit nothing states.
`guests:startSession` reads every session its guest has and adds one, so two of them for the same guest conflict, and Convex retries and at times gives up with an error.
With eight places at once on a first check, 1 to 6 of every 90 replies failed so in each of ten runs.
With the sessions started one at a time and all else side by side, none of 450 failed in five.
So a guest's sessions start one at a time, in the order of the places, and the first check after a launch gains less than a return does.
Returns of guests and Hosts, eight places at once, had no failure in 300 and 450 replies.

## Bad conditions

All with 10 Group Films and a 300 ms round trip unless the line says otherwise.

- No network, every connection refused: a return gives up after 0.07 seconds (0.05 to 0.09) before and 0.15 (0.13 to 0.25) after, since each place is asked about once more; with 30 it is 0.14 and 0.50.
- A network that never answers, one run each: a return gave up after 579 seconds before and 219 after with 10 Group Films, and after 159 and 99 with 3.
- The connection cut 200 ms into the return: 6.32 seconds before, with news for 9 of 10 places; 1.45 after, with news for all 10, for 36 requests instead of 19.
- One place answering an error: 5.81 seconds before and 0.93 after, and the other nine have their news in both.
- One place answering 5 seconds late to each question: 16.12 seconds before and 5.31 after; the newest event's news was there after 16.12 seconds and after 0.62.
- Every guest session run out: 12.23 seconds before and 3.67 after, since the new sessions start one at a time.
- A picture waiting to upload: its upload was asked for 6.27 seconds into the return before and 0.16 after, and 9.32 and 0.47 into a first check.
- Slow cores, a 60 ms round trip, the app moved to the Mac's efficiency cores: 1.26 seconds before and 0.14 after.
  That stands in for an older iPhone and is not a measurement of one.

## What is not shown

- No real iPhone, mobile network or hosted Convex deployment was measured.
- The local backend answers within milliseconds, so conflicts on the hosted service may be rarer or more frequent than the counts above.
- With one Group Film and a network that never answers, the check gives up later than before, because the place is asked about once more; this was read from the code, not measured, and nothing on the screen waits for it.
