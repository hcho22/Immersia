# Pictures Sent Once 135

Leaving the app while Group Film pictures were being sent sent them again, once more for each time the app was left.
With 27 pictures at 5 Mbit/s and the app left three times, the last picture was stored after 666 seconds and 422 MB had left the phone.
It is now stored after 192 seconds and 119 MB, and each picture leaves the phone once.

## What was slow

`GroupFilms.startUploads` begins a pass of the upload queue only when none runs.
`GroupFilms.enteredBackground` does not use it: each time the app leaves the screen it begins a pass of its own, beside the one that runs and beside those of earlier leaves.
Every pass read the whole queue as it began and sent all of it, so two passes sent the same pictures at the same time over the same connection.
The server keeps one picture whichever copy arrives first, so nothing was stored twice; the time and the data were wasted.

## What changed

Only `UploadQueue.run` changed, in `Packages/ImmersiaServer`.
Passes that run side by side now share the queue: each sends the first picture that no other has on its way.
Two pictures are on their way at once at most, however many passes run.
A pass ends only when what the others have of its pictures has arrived or failed, so the time iOS gives is held for them too.
A picture that has been on its way for 15 seconds, and for twice as long as the one before it took, is taken to have a connection that hangs.
It goes once more over another connection, once nothing else is left, and does not count among the two.
Of two copies the first to arrive counts, and the other reports nothing.

`GroupFilms.swift` is unchanged.
Leaving the app still begins one pass, and that pass still reads the queue itself, so a picture queued after the running pass had read it is sent in the time after leaving.
The return to the app, the network's return and the half-minute timer still begin a pass only when none runs.
The sender, the server and the mini-app are unchanged; the mini-app never sent after it was left.

An earlier version of this change let a leave join the running pass and begin one more after it.
A connection that hung just before the app was left then used up the whole time after leaving, and one picture took 615 seconds where it had taken 15.
That is why passes still run side by side.

A pass does not take up pictures queued while it runs.
The originals of the pictures it sent go only when it ends, and Development develops again a picture whose original is there and which has left the queue, so a pass that went on for longer would make that more frequent.

Two at once is the number that ran side by side before when the app was left once.
Without that bound, three passes at 5 Mbit/s that iOS stopped after 30 seconds had stored 7 pictures instead of 9, since each went slower and all were lost together.

The bytes that have left do not tell a connection that hangs from a slow one.
URLSession reported a 4 MB picture in three steps, with silences of up to 4.2 seconds at 5 Mbit/s and 21.3 seconds at 1 Mbit/s.

## How it was measured

On an Apple M5 Pro with macOS 26.7.3, in a Release build, on 26 December 2026.
A command-line program compiled the shipping text of the app's functions (`startUploads`, `uploadPass`, `countWaiting`, `becameActive`, `enteredBackground` and `BackgroundTime`) with each version's `UploadQueue` and the real `PictureUploader`.
Around them stood a link of a fixed speed shared evenly by what is being sent, a server that answers as `Backend/convex/pictures.ts` does, and an iOS that gives an app 30 seconds after it leaves and then stops it.
A picture is 4 MB and its viewing copy 0.4 MB, so 27 pictures are 118.8 MB.
The link and the clock ran 25 to 400 times faster than life, and the seconds below are those of life.
One process ran one round of one case, and both versions ran at the same time.
Each row has five runs of each version against commit `594bd89c`, and other work ran on the Mac at the same time.
The app was away for 10 seconds each time at 5 Mbit/s, 5 seconds at 20 and 25, and 20 seconds at 1.

| Upload speed | Times left | Last picture stored before, median (spread) | After | Ratio | Data before | Data after | Most times one picture was sent, before | After |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 Mbit/s | 0 | 975 s (973 to 984) | 977 s (975 to 979) | 1.0 | 118.8 MB | 118.8 MB | 1 | 1 |
| 1 Mbit/s | 1 | 1,848 s (1,848 to 1,858) | 953 s (953 to 954) | 1.9 | 233.2 MB | 118.8 MB | 2 | 1 |
| 1 Mbit/s | 3 | 3,532 s (3,523 to 3,566) | 955 s (955 to 958) | 3.7 | 448.8 MB | 118.8 MB | 4 | 1 |
| 1 Mbit/s | 6 | 5,907 s (5,899 to 5,973) | 957 s (955 to 961) | 6.2 | 752.4 MB | 118.8 MB | 7 | 1 |
| 5 Mbit/s | 0 | 202.3 s (202.0 to 203.4) | 202.3 s (202.0 to 203.2) | 1.0 | 118.8 MB | 118.8 MB | 1 | 1 |
| 5 Mbit/s | 1 | 363.5 s (363.3 to 365.2) | 191.8 s (191.8 to 192.3) | 1.9 | 228.8 MB | 118.8 MB | 2 | 1 |
| 5 Mbit/s | 3 | 666.2 s (665.1 to 676.6) | 192.2 s (192.2 to 192.6) | 3.5 | 422.4 MB | 118.8 MB | 4 | 1 |
| 5 Mbit/s | 6 | 1,070 s (1,068 to 1,078) | 192.5 s (192.0 to 192.8) | 5.6 | 677.6 MB | 118.8 MB | 7 | 1 |
| 20 Mbit/s | 0 | 55.7 s (55.3 to 58.6) | 55.6 s (55.4 to 56.9) | 1.0 | 118.8 MB | 118.8 MB | 1 | 1 |
| 20 Mbit/s | 1 | 92.1 s (92.0 to 99.8) | 48.6 s (48.5 to 49.4) | 1.9 | 228.8 MB | 118.8 MB | 2 | 1 |
| 20 Mbit/s | 3 | 165.6 s (165.1 to 170.5) | 48.6 s (48.6 to 49.2) | 3.4 | 413.6 MB | 118.8 MB | 4 | 1 |
| 20 Mbit/s | 6 | 257.9 s (256.7 to 262.3) | 48.6 s (48.6 to 49.2) | 5.3 | 651.2 MB | 118.8 MB | 7 | 1 |
| 25 Mbit/s | 0 | 45.6 s (45.5 to 46.8) | 45.7 s (45.6 to 46.9) | 1.0 | 118.8 MB | 118.8 MB | 1 | 1 |
| 25 Mbit/s | 1 | 76.0 s (73.6 to 78.9) | 40.3 s (40.1 to 41.4) | 1.9 | 224.4 MB | 118.8 MB | 2 | 1 |
| 25 Mbit/s | 3 | 128.1 s (125.5 to 133.2) | 39.9 s (39.5 to 40.9) | 3.2 | 400.4 MB | 118.8 MB | 4 | 1 |
| 25 Mbit/s | 6 | 193.6 s (191.9 to 196.7) | 40.5 s (40.3 to 40.9) | 4.8 | 611.6 MB | 118.8 MB | 7 | 1 |

Leaving once is a little quicker than not leaving at all, since a second picture uses the link while the first waits for the server's answers.
The count of sent pictures was wrong before for the same reason: 27 pictures sent with three leaves counted as 96, and now count as 27.
In every case each time asked of iOS was given back once, in both versions.

## Bad conditions

All with 27 pictures at 5 Mbit/s and one leave unless the row says otherwise, five runs of each version.

| Condition | Before | After |
| --- | --- | --- |
| Left for good after 5 s; iOS stops the app 30 s later | 2 pictures stored, 21.7 MB sent | 4 stored, 21.7 MB |
| The same at 20 Mbit/s | 10 stored, 85.1 MB | 18 stored, 85.0 MB |
| Left three times for 4 s, then for good | 3 stored | 9 stored |
| The same six times at 2 Mbit/s | 1 stored | 5 stored |
| Left during the first picture's first bytes | 390.0 s, 237.6 MB | 194.5 s, 118.8 MB |
| Left during the last of 10 pictures' last bytes | 74.7 s, 48.4 MB | 74.2 s, 44.0 MB |
| The server takes 3 s to answer; left 3 times | 702.1 s (696.7 to 798.6), 435.6 MB | 205.8 s (205.3 to 218.0), 118.8 MB |
| The connection drops 10 s after leaving and is back 5 s after the return | 263.2 s, 123.6 MB | 263.2 s, 123.6 MB |
| The album ends 3 s after leaving | 3.9 MB sent after the end | 3.9 MB sent after the end |
| Withdraw Before Reveal 3 s after the return | 4.5 MB sent after it | 4.5 MB sent after it |
| 10 Group Films, 270 pictures, 20 Mbit/s, left 3 times | 1,919 s (1,877 to 1,922), 4,510 MB | 484 s (483 to 486), 1,188 MB |
| Storage turns every picture away; left while a pass sends | 18.4 MB sent in the 30 s | 18.4 MB sent in the 30 s |
| Storage turns the one waiting picture away at 25 Mbit/s; left while no pass runs | 24.0 MB sent in all | 24.0 MB sent in all |
| The same with 3 pictures waiting | 72.0 MB sent in all | 72.0 MB sent in all |
| No connection at all | Nothing sent | Nothing sent |
| A picture queued while the pass sends its last one, then the app is left | Stored 18.7 s after leaving, 13.2 MB | 11.4 s, 8.8 MB |
| A picture still developing as the app is left | Stored 28.7 s after leaving, and in some runs not before iOS stopped the app | 14.4 s, in every run |
| One picture, left once while it is sent | 12.6 s, 8.8 MB | 7.5 s, 4.4 MB |
| The same at 2 Mbit/s | 33.7 s, 8.8 MB | 20.7 s, 8.8 MB |
| The same at 1 Mbit/s | 68.9 s, 8.8 MB | 55.9 s, 8.8 MB |

A connection that stops moving, while new ones would work, is the case the earlier version made worse.

| Condition | Before | After |
| --- | --- | --- |
| It hangs 5 s before the app is left for 10 minutes, one picture | 15.2 s (15.1 to 16.4) | 22.5 s (22.5 to 22.6) |
| The same with 2 pictures | 22.4 s | 22.6 s |
| The same with 3 pictures | 30.0 s (29.9 to 30.5), all stored while away | 30.0 s (29.9 to 30.5), all stored while away |
| The same with 10 pictures at 20 Mbit/s | 30.3 s, 74.8 MB | 19.3 s, 44.0 MB |
| The same with 27 pictures | 781.9 s, 6 stored while away | 782.4 s, 6 stored while away |
| The same, left for 2 minutes | 300.8 s, 6 stored while away | 301.2 s, 6 stored while away |
| The same, left for 20 s | 304.9 s, 187.7 MB | 205.2 s, 121.7 MB |
| Every connection hangs 2 s after the app is left for 10 minutes, one picture | 610.1 s | 22.6 s |
| The same with 3 pictures | 625.0 s | 625.0 s |
| 5 pictures queued as the app is left for 2 minutes; the connection says nothing on return | 180.4 s, 54.5 MB | 165.7 s, 45.7 MB |

With 27 pictures and every connection hanging just after the app is left, how many were stored while away depends on whether the hang falls between two files.
Over eight moments of leaving, two runs each, that was 2.3 pictures before and 2.4 after.

One condition is slower: a lone picture whose connection hung before the app was left is stored about 7 seconds later, with the same data.
The other pass waits the 15 seconds before it sends the picture again, where it had sent it again at once, and it is still stored in the time after leaving.

A lone picture on a connection below about 2.3 Mbit/s, the first since the app opened, still goes twice when the app is left, as before.
It takes longer than 15 seconds and there is none before it to compare with.

On an iPhone the connection to storage may be one that several uploads share.
With real URLSession uploads to a local server, a hang was gone round over HTTP/1.1: all 3 pictures were stored within 10 seconds of leaving before, and within 29 seconds after.
Over HTTP/2 both versions sent the second picture over the connection that hung, and neither stored any before URLSession gave up.

A pass whose connection hangs still ends: URLSession ends a request that has seen no byte for 60 seconds, the uploader reports the server as out of reach, and the queue stops that pass.
This was run on the real clock with a local server that never answers, once taking the whole picture and once reading nothing.
Both times the pass ended after 60 seconds, the pass that followed sent all three pictures at once and nothing was left waiting, in both versions.

The app was killed 5, 10, 15, 20 and 25 seconds after it was left, in a pass, and opened again, once on each version.
Each time the server ended with 27 pictures, each stored once, and the queue was empty.

160 random runs of leaves, returns, lost and hung connections, new pictures and withdrawals were made three times on each version.
No picture was lost, no original left before the server had its picture, no sent picture was counted twice and none was left waiting.
Together they sent 7,067 MB where 15,091 MB were sent before.
Their last picture came 30 seconds sooner at the median, and in none of the 160 was the median of three runs more than 10 seconds later.

On background cores, a stand-in for an old iPhone and not a measurement of one, 27 pictures at 5 Mbit/s with three leaves took 726 s (663 to 741) before and 224 s (194 to 231) after.
Without a leave they took 256 s and 251 s there.

## What holds it

Eight tests in `UploadPassesTests` run passes of the real queue side by side with a sender that holds each picture until the test lets it through, and a clock the test moves.
They require each picture sent once and two at a time; that a pass ends only once what another has on its way has arrived; that a picture queued during a pass goes in the pass begun on leaving, and not in the one that runs; that a picture whose connection hangs holds up no other and goes once more; that a pass goes round two that hang; that a picture sent twice is reported once; that a picture as slow as the one before it is not sent again; and that what one pass lost the other sends.
They passed ten rounds in a row, and the package's suite passed.

Each was seen to fail with the queue as it was, where four passes sent every picture four times.
They were also run against nine smaller breaks, and at least one failed on each:

- no second copy of a picture whose connection hangs;
- one that hangs counted among the two;
- the second copy reported too;
- 15 seconds alone, without the time the last picture took;
- no bound of two;
- a pass that takes up what is queued while it runs;
- a pass that only waits for the one before it;
- a pass that ends while another has the rest on its way;
- a failed copy that keeps its picture from being sent again.

Three tests in `GroupFilmsTests` run the app's own Group Films in the simulator, with storage that counts each file sent to it and holds it until the test lets it through.
`testLeavingTheAppWhilePicturesAreSentSendsEachOnceTheLastOneShotToo` queues a fourth picture during a pass, leaves the app three times, and requires each file once at storage, a count of four sent, and every original gone.
`testTheTimeAfterLeavingCoversTheRunningPassAndGoesBackOnce` requires the time held while a pass that was already running still sends, and given back once, also when iOS says it is up.
`testLeavingTheAppTriesAPictureStorageTurnsAwayInOnePass` requires a picture that storage turns away sent the uploader's three times after leaving and no more, and its original kept.

The three passed ten rounds in a row on an iPhone 17 simulator with iOS 27.2, and the hosted suite passed there, 202 tests, without its two StoreKit suites.
The mini-app was built there too.
They were also run against five breaks, and at least one failed on each:

- With the queue as it was, the first test found the first three pictures' files sent four times each and the fourth's three times.
- With a pass that ends while another has the rest on its way, the second found the time given back while the picture was still being sent.
- With a time that does not remember it was given back, the second found it given back twice.
- With twenty passes after leaving, the third found the picture sent 60 times.
- With a leave that only waits for the running pass, the first found the fourth picture never sent, and the third found nothing sent at all.

## What stays as it was

A Film left with Leave Film during a pass is still sent, each file once, since pictures of a guest who left stay in the album (V2-FR-56).
An original goes only when the pass that sent it ends.
Development that runs before then develops a picture again that the pass has already sent, and puts it back in the queue.
A probe with three pictures showed it: every file was sent once, since the server answers that it holds the picture, but the count of sent pictures read 4.
It is a fault of its own, in code this change does not touch.

## What is not proven

No physical iPhone and no real storage were used.
How much time a real iPhone gives, and what it does to a connection of an app it has stopped, are assumptions of the stand-in.
Whether real storage takes each upload over a connection of its own decides if a hang can be gone round; where it does not, both versions wait for URLSession.
The stand-in link shares its speed evenly and does not lose or delay packets as a phone network does.
