# Development Memory 113

Developing a full photo Roll held on to every photo's working memory until the last one was done.
Core Image and ImageIO hand back objects that are released only when an autorelease pool drains, and Swift drains one only where the work suspends.
A photo Roll develops from the first photo to the last without once suspending, so nothing was released in between.

Development now drains a pool after each photo it renders, saves or checks, and after each frame of a clip.

## What it saves

A release build on the project's Mac, through `FilmProcessor.develop`, with 12-megapixel photos and the memory the system counts against the process, read on 24 December 2026:

| | Peak before | Peak after |
| --- | --- | --- |
| A Disposable Roll, 27 photos | 1,182 and 1,153 MB | 551 and 556 MB |
| A 6×6 Roll, 12 photos | 591 and 568 MB | 343 and 337 MB |
| One 60-second Super 8 clip | 513 MB and still rising | 389 MB |

Processor time was the same: 2.3 s for the 27 photos and 17 s for the clip, both ways.
iOS closes an app that holds too much memory, and it does so sooner on an iPhone with less of it.

## What was tested

- A new test, `DevelopmentMemoryTests`, develops 18 photos and compares the memory after the last five with the memory after photos 2 to 6. Over five runs each way, twelve more photos left 77 to 107 MB behind with the pools and 315 to 427 MB without them. The test's limit is about 210 MB.
- Without the pools the test failed three times out of three. With them it passed ten times in a row.
- Every test of `FilmPersistence` (43) and `FilmRuntime` (88) passed with the pools.
- Of the 149 tests of `RenderCore` one was skipped and one failed, `testAClipWithSeveralSecondsOfSoundDevelopsEveryFrameAndAllOfItsSound`, which fails the same way on this Mac without the change. The tests that hold prints to stored bytes passed, so the pictures are the same.

## What only an iPhone can show

The figures are a Mac's.
An iPhone has a different graphics memory and its own limit, so its peaks will differ.
