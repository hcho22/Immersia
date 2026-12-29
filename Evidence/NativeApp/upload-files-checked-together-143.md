# Upload Files Checked Together 143

To confirm an upload, the server reads the developed picture and its viewing copy back from storage and checks both.
It read one, waited for it, and then read the other, so every confirmation waited for storage twice.
It now reads both at once.
With storage 60 ms away, confirming a 4 MB picture with its 0.4 MB viewing copy takes 158 ms instead of 230 ms; with storage 200 ms away, 418 ms instead of 641 ms.

## What changed

`confirmUpload` in `Backend/convex/pictures.ts` starts both checks together and judges them as before.
A file that does not match is still judged before one that is missing, so a wrong file is deleted whether or not the other arrived.
The full picture's CRC-32 is still the one kept.
When storage answers, the reads, the bytes, the function calls and the stored data are the same, and no app needs to change.

## How it was measured

The functions ran on Convex's own local backend, at the release the repository's tests pin, on an Apple M5 Pro that other work shared, on 28 December 2026.
Storage was a local stand-in that waits a set time before each answer and sends each file at a set rate, and counts its reads.
The untouched code, `main` at commit `e885179a`, was measured alone first.
Then its `pictures.ts` and the changed one, on that same commit, were deployed side by side and called in turn, with the order changed each round.
Each figure is the median of 12 calls, with the fastest and slowest, timed from the request to the whole answer.

| Storage | Before, alone | Before, in turn | After, in turn | Ratio |
| --- | --- | --- | --- | --- |
| No delay | 19.3 ms (17.5 to 24.5) | 23.6 ms (19.7 to 39.3) | 23.0 ms (20.6 to 66.5) | No difference shown |
| 60 ms to the first byte, 50 MB/s | 227.8 ms (225.6 to 236.3) | 229.6 ms (225.5 to 250.1) | 157.7 ms (155.1 to 168.1) | 1.46 |
| 200 ms to the first byte, 20 MB/s | 642.7 ms (638.5 to 660.8) | 641.1 ms (638.1 to 662.6) | 418.3 ms (416.2 to 428.9) | 1.53 |

Every call made 2 reads of 4,400,000 bytes in all.
Before, at most 1 read was open at once in every call.
After, 2 were open at once in every call with a delay, and in 3 of the 12 without one, where the first read can end before the second begins.

## What it is worth

Convex bills an action's time and memory.
For 1,000 events of 675 pictures a month, at 60 ms, confirming takes about 1.8 GB-hours of action time instead of 2.7.
The first 20 are free, so nothing is saved at that size, and past them it would be about $0.28 a month at $0.33 a GB-hour.
The phone learns about 70 ms sooner that it may delete its copy, which nobody is likely to notice.

## Bad conditions

The answer "stored" lets the phone delete its own copy, so the two ways were compared in every state the files can be in.
Each file was made whole, wrong in its bytes, wrong in its size, missing, answered by storage with an error, or cut off halfway, and the viewing copy also left out: 42 pairs.
Each pair was confirmed with both files answered at once, with the picture 400 ms later and with the viewing copy 400 ms later: 126 cases.

- In all 126, both ways gave the same answer, left the picture in the same state and deleted the same files.
- Neither way ever said "stored", or marked the picture stored, unless every file the phone had named was whole.

Two files of 25 MiB, the largest the server accepts, are now in memory together.
Both ways confirmed them 20 times of 20, with and without a delay.
The comment at `MAX_PICTURE_BYTES` says to measure this again before raising that limit.

One case costs more.
When storage answers the picture's read with an error or cuts it off, the viewing copy is now read as well.
The storage client repeats a read answered with an error 10 times, so an error on both files makes up to 21 reads before the same error, where it made 11.

## What holds it

Three tests in `Backend/tests/upload.test.ts`, each of which failed once against code it should reject and then passed ten times in a row.

| Test | Failed against |
| --- | --- |
| A picture and its viewing copy are read back together: storage answers nothing until two reads are waiting | The code before this change, with 1 read waiting |
| A picture is not stored while its viewing copy is missing | A missing viewing copy ignored |
| A viewing copy that does not match is deleted although the picture itself is missing | A missing file judged before a wrong one |

The backend's type check, its 214 function tests and its 24 tests on Convex's local backend passed.

## What is not proven

Neither Convex's cloud nor Cloudflare R2 was measured, and the delays and rates are chosen.
The stand-in gives each read its own rate.
Where the two share one connection's rate the gain is smaller, by up to the time the viewing copy takes to arrive.
