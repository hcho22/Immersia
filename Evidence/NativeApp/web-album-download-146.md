# Web album download 146

Someone viewing a Group Film's web album can download it as a ZIP, in parts of 20 pictures.
Every byte of it went through the Worker's own script, and a download that broke off looked like a finished one.
Cloudflare's runtime now moves the pictures itself, the browser is told the size, and a broken download fails.

Everything here ran on 2026-12-28 against local stand-ins: the Worker in workerd, Cloudflare's open-source runtime, on an Apple M5 Pro with macOS and Node 26.
Nothing ran on Cloudflare.
"Before" is the Worker of `main` at `e885179a`, and "after" is that commit with this change.

## What was slow, and what was wrong

`zipStream` read each piece of a picture in JavaScript and wrote it to a `TransformStream`.
Cloudflare's free plan allows a request 10 ms of processor time.

The runtime does not know the length of such a stream.
It dropped the `content-length` the Worker set, so the browser could not show how much was left.
When the script ended the stream with an error, the browser was told the download had finished, although the ZIP does not open whole.
The comment in the code and a test said the opposite, and the test passed because Node's streams behave differently from Cloudflare's.

## What changed

- The archive is written to a `FixedLengthStream` of the size `zipSize` works out, and each picture is piped into it.
  The script writes only the ZIP's own headers.
- A picture whose stored file is not the size on record is refused before a byte of it is sent, in a download and when it is opened or saved alone.
  A wrong size the store does not announce is caught by the archive's fixed length.

The next picture is still asked for only once the one before it has gone out.
Asking sooner would be quicker on a fast link, and would let one more picture leave after the Host switches the album off.

## Before and after

One script started both Workers in the same run, against a deployment and a store that answer from memory.
The part is 20 pictures of 4 MB, 80,001,822 bytes, from an album of 675.
Times are medians with the lowest and highest.

| One part of 20 pictures | Before | After |
| --- | --- | --- |
| Pieces the script reads | 19,560 | 0 |
| Pieces the script writes | 19,581 | 41 |
| Bytes the script handles | 160,001,822 | 1,822 |
| workerd's processor time in its own code | 262 ms (243 to 296) | 13 ms (11 to 25) |
| The same with the system's | 333 ms (302 to 386) | 30 ms (23 to 43) |
| workerd's memory at most | 87 MB | 54 MB |
| `Content-Length` | Absent | 80,001,822 |
| Requests to the deployment and to storage | 21 and 20 | 21 and 20 |
| Time at 1 Gbit/s with 60 ms to each | 3,175 ms (3,173 to 3,187) | 3,176 ms (3,171 to 3,178) |

**The download is not quicker for the person.**
The archive has the same SHA-256 from both, and `unzip -t` finds no fault.
So have all four parts of a second album, of 67 places with two removed pictures, one without a checksum, three HEIC files and pictures of 1 byte to 12 MB: `unzip` and `ditto` open each part, and all 64 pictures in them are as they were stored.
The 41 writes are a header before each picture, an entry for each in the ZIP's directory, and its end record.
The runtime hands the script about 4 KB at a time, and every run of the counts gave the same numbers.
The processor time is all of workerd's, from `ps`, over six rounds of ten parts each, the two Workers taking turns; the two download times are of five parts each, also in turn.
The computer was busy with other work, which moved every time here and none of the counts.

What a browser is told when the third of five pictures cannot be sent whole:

| The third picture | Before | After |
| --- | --- | --- |
| Shorter than recorded | Finished | Failed |
| Longer than recorded | Finished | Failed |
| Gone from storage | Finished | Failed |
| Refused by the deployment | Finished | Failed |
| Cut off by storage half way | Finished | Failed |
| Shorter, from a store that names no size | Finished | Failed |
| Whole, from a store that names no size | Finished | Finished |

`curl` ends with status 0 for "finished" and 18 for "failed".

With the album switched off during the second of six pictures of 1 MB, read at 0.5 MB a second, 54 times on each Worker in turn:

| | Before | After |
| --- | --- | --- |
| Pictures already asked for at that moment | 3 in 50 runs, 4 in 4 | 3 in 44 runs, 4 in 9, 5 in 1 |
| Pictures asked for and allowed after it | 0 | 0 |
| The download | Ended as finished | Failed |

The network holds bytes ahead of a slow reader, so the third picture, and at times one or two more, is already on its way.
How many moves from run to run; the larger numbers came more often after the change, in too few runs to say that it causes them.

A damaged picture opened or saved alone used to arrive as it was stored, as a finished download.
It now gets the same answer as a picture that is gone.

## In Chrome

The installed Chrome 159, without a window and as wide as a phone, opened an album of 60 pictures in three parts from each Worker in turn, three times for each case.
Chrome says itself how each download ended, and the Worker counts how often it was asked for one.

A download started from the album, a picture opened, then "Back to the album" ([134](web-album-return-134.md)):

- The album comes from memory, at the same place, with every picture on the screen, on both Workers.
  It is so with one part under way, with two, with a finished one, with a picture saved meanwhile, with the browser's own Back, and with the album switched off meanwhile.
- The page and the pictures are not asked for again, on both Workers.
  Where the picture was opened before the download had answered, 4 pictures of the album are asked for again, on both.
- The download goes on meanwhile and ends whole, the same file from both.
- Chrome was told the size of the download only after this change.

**Chrome asks again by itself for a download that broke off, up to five times.**
The Worker cannot go on from the middle, so each try starts at the first picture.

| During the download of a part | Before | After |
| --- | --- | --- |
| A picture is cut short once | Asked for once; "finished", a ZIP that does not open whole | Asked for twice; a whole ZIP |
| A picture is removed from the album | The same | Asked for twice; a whole ZIP without that picture |
| The album is switched off | The same | Asked for twice; refused the second time, and the download fails |
| A picture stays damaged in storage | The same, with 3 pictures read | Asked for six times, with 18 pictures read; the download fails |

So a part with a picture that stays damaged cannot be downloaded, where it used to leave a ZIP that does not open whole, and costs up to six times the reads before Chrome gives up.
The other parts, and each whole picture saved alone, are as before.
The server checks each picture's size and SHA-256 when it is uploaded, so this needs a fault in storage after that.

## What was checked

Each new check was run once against code it should reject, then ten times in a row against this change.

| Check | Against | How it failed | Then |
| --- | --- | --- | --- |
| `join-page.test.ts`: the script reads none of a picture's bytes | The Worker before | The picture's reader was taken once, not zero times | 10 of 10 |
| `stage3.test.ts` in workerd: `Content-Length` is the archive's size | The Worker before | The header was absent, not 295204 | 10 of 10 |
| `stage3.test.ts` in workerd: a last picture that is short or gone fails the download | The Worker before | The download ended as whole | 10 of 10 |
| The same test: the damaged picture is not saved alone | This change without the size check in `index.ts` | HTTP 200, not 404 | 10 of 10 |

- The type check passed.
- `npm test --prefix Backend`: 206 passed.
- `npm run --prefix Backend test:local-backend`: 24 passed.
  In a run before that, the two tests of `teardown.test.ts` failed before they reached any of this: they read the list of every running program with Node's limit of 1 MiB, and other programs' long command lines had made it 1.3 MB.
  Both passed once the list was short again, here and on `main`.

## What was not checked

- **Cloudflare's own meter.** Whether a part now stays under 10 ms can be read only on Cloudflare: all of workerd's time here is more than 10 ms, and includes the network work, which Cloudflare may not count in the same way.
  Step 4 of J07 in [the manual validation plan](manual-validation.md) reads it.
- **Safari, Firefox and phones.** Only Chrome on a Mac was used, beside Node and `curl`.
  J07 watches the progress in the others.
- **R2.** MinIO and a small local store stood in for it.
