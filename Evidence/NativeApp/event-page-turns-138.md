# An Open Event Page Turns by Itself 138

A Group Film's page left open now shows that the event has opened, that shooting has ended or that the album has revealed within about 2 seconds of the server's answer being ready, with nobody touching the phone.
Before, it stayed at "less than a minute" until the person pulled it down, left it or came back to the app.

## What was slow

- `GroupFilmEventView` asked the server when it appeared, when it was pulled down and when the app came back to the front, and at no other time.
- Its countdown runs on the phone, so a person watching it saw it reach the reveal and then nothing.
- The server decides an event's phase from its own clock at each question, so without a question the page cannot know.

## The change

- `LocalPlace.nextTurn` is the time the event next changes by the clock: it opens, shooting ends or the album reveals.
- `GroupFilms.askAtTheTurn` waits for that time and 0.2 to 2 s more, at random, and then calls the same `sync` that pulling the page down calls.
  If the answer has not turned, or there is none, it asks again after 1, 2, 4, 8 and 16 s and then every 30 s.
- The wait states a tolerance of 0.1 s, since iOS ends one without a tolerance late, the later the longer it is (below).
- The page runs it as one task, only while the app is in front and the shooting screen does not cover the page, and starts it again when the time it waits for changes.
- The Rolls sheet hangs on the screen that raises it, no longer on the Buy Rolls button.
  The button goes when shooting ends, and it would have closed a sheet the Host was using; a refresh when the app came back could already do that.

A second look at the first version of this change found that a page that turns by itself meets moments a person used to choose, and these parts answer them:

- An album that does not come is asked for again by the page, after 1, 2, 4, 8 and 16 s and then every 30 s, only while the app is in front, and not once the server has said no.
  All of an event's open pages now ask for the album in the same seconds, and a busy server refuses some of them ("200 guests and a full album", below).
  The words and Try Again show meanwhile, as they did.
  One task asks for as long as the album does not come.
  A version that started a task for each question stopped asking in the app's hosted test, since SwiftUI drops a task's restart when its id changes several times in one frame.
- What the Host is reading stays where it is on the screen (`KeepsPlace`) while the album comes in above it.
  The page remembers where its Host's part and the list of guests begin, and scrolls by as much as the one being read has moved.
- "Your Film is ready" shows once the album is there and the person can see it: the app in front, no sheet of the page's own over it, and the album's place on the screen.
  Until then the page does not mark it as seen, and shows the album's place without its pictures.
- The Host's editor of the times keeps the event as it was when the editor opened.
  A Start Time moved while the event opens is refused in words when saved, where the row left the form unsaid.

Only the server's answer turns the page: `EventSummary.phase` is read from it and nothing in the app can write it.
Every check of who may see an album, and when, still runs on the server at each question, as it did.

## How it was measured

The real `GroupFilmEventView` ran in the iOS 27.2 simulator's own runtime, in optimized builds of `0902dbc9` and of the change, at the same time on one Apple M5 Pro that other work shared.
A stand-in server works the phase out from the time at each question, as `Backend/convex/lib/phase.ts` does, and answers after 150 ms.
Every wait was real, and each page was watched for at least 35 s after its turn.
The numbers are seconds from the turn until the page has the turned event, as median (lowest to highest), over 25 pages in five rounds unless it says otherwise.
"Questions" are the requests one page made after the turn; before it, both builds made the same four as they opened.
The five rounds ran before one task came to ask for an album that does not come.
One more round after that, five pages for each case and 200 guests, gave the same: 0.72 (0.49 to 1.66) for the reveal, 1.13 for the opening, 1.35 for the end of shooting and 1.34 for the 200 guests.

| What happened | Before | After | Questions, before and after the change |
| --- | --- | --- | --- |
| The album reveals | Never | 1.23 (0.41 to 2.14) | 0, now 3 |
| The event opens | Never | 1.18 (0.55 to 2.05) | 0, now 2 |
| Shooting ends | Never | 1.31 (0.50 to 2.05) | 0, now 2 |
| Pulling the page down, for comparison, 5 pulls | 0.15 (0.15 to 0.16) | 0.16 (0.15 to 0.16) | Not changed |
| An hour left before the reveal, page open for 57 s | No question | No question | 0 and 0 |

Up to 2 s of the wait is the random part, which is there to keep an event's guests apart.

## Bad conditions

| Condition | Before | After |
| --- | --- | --- |
| No connection at the reveal, back 20 s later, from its return | Never | 12.55 (11.54 to 13.07) |
| The same, with each request hanging for 60 s, 5 pages | Never | 42.22 (41.48 to 42.82) |
| The server answers after 5 s | Never | 5.82 (5.22 to 6.98) |
| The iPhone's clock 5 minutes ahead, 20 pages | Never | 14.75 (0.60 to 28.24), and nothing before the server's reveal |
| The iPhone's clock 5 minutes behind, 5 pages | Never | 300.96 (300.51 to 301.59), as its own countdown ends |
| The Host moves the reveal later while the page is open, from the new time | Never | 1.48 (0.39 to 2.17) |
| The Host moves the reveal 15 s earlier while the page is open, from the new time | Never | 16.13 (15.40 to 17.12), at the old time |
| The event is deleted a second before the reveal | Never | 0.95 (0.40 to 2.17), two questions at once and none after them |
| The guest is removed a second before the reveal | Never | 1.07 (0.42 to 2.06), two questions at once and none after them |
| Shooting ends and the album reveals a second apart | Never | 0.70 (0.11 to 1.95) after the second |
| The page opens in the last half second before the reveal | Never | 1.11 (0.41 to 1.75) |
| The app is away across the reveal, from its return | 0.20 (0.19 to 0.22) | 0.19 (0.18 to 0.20) |
| Efficiency cores only (`taskpolicy -c background`), the reveal, 5 pages | Never | 1.27 (0.56 to 2.12) |
| 200 guests with the page open at one reveal | Never | 1.26 (0.40 to 2.18), 600 questions in 3 s |

"Never" means not within the time watched, at least 30 s, and over 40 s for the clocks and the hanging requests.

- An iPhone whose clock is ahead asks until the server's time comes: 28 to 30 more questions over the 5 minutes, and two each half minute after that.
  It turns within 30 s and the round trip of the server's turn, whatever its clock says.
- The 200 guests' questions came at 261, 318 and 21 in the first three seconds, and at most 52 in any tenth of a second.
- A page that comes back after a turn can ask two more questions than before, since the page's own question and the app's question on its return can overlap.
  None of these 25 pages did, and 2 of 25 did in the same measurement on `914fd0ca`, before the app asked about an event's standing and its page side by side.
  A page opened after a turn this iPhone has not learnt can do the same.

## 200 guests and a full album

The questions of 200 pages at one reveal went to `Backend`'s own functions on a local Convex server, with 2,000 pictures in the album, which is 2.02 MB for each page.
Each row is three rounds.
The last version asks for the album a page of 60 pictures at a time, as an open pull request does (#153).

| | Pages left without the album, of 200 | Until a page has its album, median | The longest wait |
| --- | --- | --- | --- |
| Each page asks once | 4, 1 and 6 | 12.4, 12.1 and 13.0 s | 21.3, 21.3 and 22.1 s |
| It asks again when the album does not come | 0, 0 and 0 | 12.5, 11.8 and 12.7 s | 23.3, 20.8 and 22.5 s |
| It asks for 60 pictures at a time | 0, 0 and 0 | 1.4, 1.4 and 1.5 s | 2.4, 2.4 and 2.6 s |

- One album alone took 0.27 to 0.47 s, so the wait is the server's queue of whole albums: it runs 16 questions at once and refused those that waited too long ("Too many concurrent requests").
- Asking again leaves nobody without the album, and does not make the queue shorter.
  Reading the album a page at a time does.
- Nothing the server answers a guest says how many guests an event has, so the page cannot spread a large event's questions more widely than a small one's.

## In the running app

The app and the mini-app ran on an iPhone 17 simulator on iOS 27.2 with an event that revealed 45 s or 2 minutes later, and nothing touched the screen once its page was open.
The stand-in server noted when each question reached it, and the test looked at the page about once a second, so the last column is an upper bound.

| The page left open | The first question after the reveal | The page has turned when looked at |
| --- | --- | --- |
| Before the change, the app | None in 5 s; one at 5.82 s, as the test pulled the page down | Not after 5 s: "The album reveals in less than a minute" |
| The app, three runs | 1.94, 0.89 and 1.29 s | 2.93, 1.05 and 2.06 s |
| The app, after a wait of 2 minutes, in the first version | 0.34 s | 1.00 s |
| The app, while the screen was recorded | 0.35 s | Not timed |
| The mini-app | 1.49 s | 2.45 s |

An app and a mini-app sent to the home screen and back before the reveal turned too, in a build whose wait had no tolerance yet (below).
The page showed "Your Film is ready" and then the album, and its picture 5 s after the reveal is the same, pixel for pixel, as the page before the change once it is pulled down.

What a second look found in the first version was tried again on the same simulator, with nothing but the turn to change the page:

| A person is | The first version | Now |
| --- | --- | --- |
| A Host reading their guests, 20 of them, as the album reveals | Guest 10 goes from 436 to 891 points down a window 874 points tall | Guest 10 stays at 423, and the screen is the same byte for byte |
| Typing a new name as the album reveals | The sheet and the typing stay, and "Your Film is ready" never shows | The sheet and the typing stay, and it shows once the sheet is closed |
| A Host with a moved Start Time, not saved, as the event opens | The Start Time leaves the form, and Save closes it without a word | It stays, and Save says "Check the details and try again." with the form still open |

The app's hosted tests without its two StoreKit classes, `GroupFilmUITests`, `RollsUITests` and the mini-app's `MiniAppUITests` with its camera allowed beforehand passed.
In an earlier run one screen test stopped at its 3 minutes on XCTest's own animation stall ([101](age-question-ios27-101.md)): loading a Group Film takes its form away with the keyboard up.
Loading one 18 times on each build met that stall once before the change and once after it.

## A wait with no tolerance ends late

The first version of this change waited with `Task.sleep(for:)` alone, and in the running app its page turned 4.9 s after the reveal on a recording.
The benchmark does not show it, since its process is not an app.
A small app in front on the same simulator slept once for each length:

| Wait | No tolerance, late by | Wait | 0.1 s of tolerance, late by |
| --- | --- | --- | --- |
| 10 s | 0.45 s | 14 s | 0.04 s |
| 20 s | 0.77 s | 26 s | 0.08 s |
| 45 s | 2.82 s | 60 s | 0.07 s |
| 2 min | 6.76 s | 2 min 30 s | 0.07 s |
| 5 min | 19.83 s | 6 min 40 s | 0.04 s |
| 10 min | 39.75 s | 9 min 20 s | 0.03 s |

## Seen on the way, and not changed

- The shooting screen waits for the event's End Time with no tolerance, so it can stop shooting late by as much.
  Measured since, it stopped on time while the header counts, and it no longer depends on that ([165](end-time-on-time-165.md)).
- The album's grid lets a picture that is taller than wide out of its square, over its neighbours.
  Its cells take such a picture's own height, and the tests' pictures are all square.
- Until the album shows, the event's page sits about 5 points right of its margin, since its column is only as wide as its longest line and is centred.
  It moves to the margin when the album comes, at a pull too.

[Album Squares 162](album-squares-162.md) has since ended the last two.

## Tests

`EventTurnTests` (the app) holds each condition with a clock and a stand-in server that the tests move, and waits for no turn.
Each test was seen to fail with the behaviour it names broken:

| Broken on purpose | What failed |
| --- | --- |
| The page does not wait at all | The page left open for its last hour never waits for the reveal |
| The page waits on while the app is away, or under the shooting screen | A page whose app is away, or that the shooting screen covers, still waits |
| A changed End Time does not start the wait again | The page never waits for the new End Time |
| The first question comes in one instant for everyone | 200 guests ask within a thousandth of a second |
| The page asks once and gives up | No second question after 1 s |
| The questions end with the page's task | A Host's page learns the first of its answers only |
| A removed guest's page keeps asking | It asks about the guest's standing three times in place of once |
| The page does not wait for the event to open | The page never waits for the opening |
| The app's own wait ends at once | It ends before its time |
| A page that comes back after a turn asks at once | A guest back on the page 10 minutes after a turn waits for nothing before asking |
| What is being read is not held in place | The guests' list is elsewhere on the screen as shooting ends and as the album reveals |
| The album is asked for once | No second question for it |
| The album is asked for while the app is away | A page whose app is away still waits to ask |
| The album is asked for after the server's no | A second question after a refusal |
| "Your Film is ready" plays under a sheet, or out of sight | It is marked as seen with nobody seeing it |
| The editor of the times follows the event | The Start Time leaves the form as the event opens |
| The page does not know of the Host's sheets | It counts itself as uncovered under the Rolls sheet |
| The Rolls sheet hangs on the Buy Rolls button, as it did | The sheet closes as shooting ends |

### The purchase tests after them

On CI all eight tests of `RollShopStoreKitTests` and `StoreKitSubscriptionTests` first ran out of time after these tests, though each passes without them.
The Host's page shows the event's join code, which asks StoreKit where the app came from (`AppInstall`), and no hosted test had shown that page before.
The simulator has no App Store account and no local StoreKit session was open yet, so storekitd logged "Sending authentication request for receipt renewal" and appstored began an interactive sign-in, which nobody answered.
From then on storekitd logged "Enumerating unfinished transactions" or "Enumerating current transactions" for each purchase test and never answered.
storekitd outlives the test process, so the new process that XCTest starts after a timeout met the same wait.
`EventTurnTests` now gives `AppInstall` its answer before a page opens, so these tests never reach the App Store.
Any other hosted test that shows the join code has to do the same.

## Not shown

- No iPhone and no real server ran this.
  The efficiency cores of a Mac stand in for a slow processor, not for an old iPhone.
- The guests of the 200-guest event were 200 pages in one process on one Mac, each with a stand-in server, so their questions are counted and their spread is real, but no server carried them.
- The local server is one process on a Mac, not Convex's cloud, whose own limits and queue differ.
- The system's share sheet over the page is not one the page knows of, so "Your Film is ready" can play under it.
- An iPhone whose clock is behind turns late by as much as its clock is, at the moment its own countdown ends, since the server's answers carry no time of their own to correct it by.
- A Host who ends an event early, or brings a time forward, is noticed by a page already open only at the old time or at its next question.
  The page did not notice it before either.
