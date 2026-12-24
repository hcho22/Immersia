# Clip Encoder Variance 102

RenderCore's `FilmStockRenderTests.testColorFilmStockDevelopsExactlyAsAFilmWithoutOne` failed now and then on `main` with nothing changed near it (first noted in `disposable-daylight-098.md`).
It developed one 16mm recording twice, as the color Film Stock and as a Film without a Film Stock, and compared every frame read back from the two Developed Clips byte for byte.
This record says which stage made the frames differ and what the test compares now.
Everything here was measured on 2026-12-24 on an Apple M5 Pro with macOS 26.7.3 and Xcode 27.3.

## The cause

The system's hardware H.264 encoder does not always write the same frames the same way.
On a busy machine it now and then writes a second version, which differs from the sixth frame on.
Both are proper encodes of the same frames, and their sizes are within 1.2 percent of each other.
The frames Development gives the encoder were the same every time.

A copy of `developClip` that kept a hash of each stage, with one source movie, every round compared with its process's first:

| Developed Clip | Rounds | Source frames differed | Rendered frames differed | Frames read back differed |
| --- | --- | --- | --- | --- |
| 320 x 240, frames given as fast as the encoder takes them | 747 | 0 | 0 | 7, by up to 5 levels |
| 320 x 240, 1 to 20 ms between frames | 1,701 | 0 | 0 | 0 |
| 1920 x 1440, 16mm | 16 | 0 | 0 | 9, by up to 35 levels |
| 1920 x 1440, Super 8 | 16 | 0 | 0 | 16, by up to 61 levels |

At 320 x 240 each file was also read twice, and the two readings were the same in all 2,448 rounds, so the decoder is not the cause.

The encoder alone, given the same nine fixed pixel buffers with none of this repository's code in the program:

| Encoder | Encodes | Second version |
| --- | --- | --- |
| Hardware, `developClip`'s settings | 2,400 | 21 |
| Hardware, a constant quality in place of a bit rate | 1,500 | 2 |
| Software | 600 | 0 |

- Trigger: a busy machine.
  The old test passed 30 of 30 runs on a quiet one, and failed 3 of 136 runs beside other renders and encodes.
  Those three failures have the same shape as the table's: frames 0 to 4 alike, frames 5 to 8 up to 4 levels apart.
- The failing runs took longer because XCTest printed every byte of both clips in the failure, a 25 MB log against 1 KB, not because anything rendered or encoded slowly.
- What would disprove this: rendered frames that differ between two runs of the same Development.

## What changed

- The test compares three 16mm frames as the look renders them, pixel for pixel, with nothing encoded in between, and still compares the two 6×6 masters byte for byte.
- It also develops one clip without a Film Stock and checks that it reads back in color, so `developClip` taking no Film Stock for black-and-white still fails it.
- It fails when a 16mm or a 6×6 Film without a Film Stock gets the black-and-white look, when such a 16mm Film gets slightly stronger grain, and when only `developClip` takes no Film Stock for black-and-white.
- Run side by side on one busy machine, the old test failed 5 of 100 runs and the new one 0 of 94.
- No retry, no wait and no tolerance was added, and no product code changed.
  Development makes each clip once and keeps it, so a person never has two encodes of one clip to tell apart.

## What stays

- `TreatmentVersionDevelopmentTests.testAMovieFromBeforeTheUpdateDevelopsItsClipsWithVersionTwo` and the movies of `PreviewDevelopmentTests.testEachCamerasPreviewIsItsDevelopmentAndTheRollDevelopsAsIfNeverPreviewed` (FilmRuntime) also compare separate encodes.
  Their clips last 0.2 s, four frames at most, and end before the frame where the second version begins.
  Neither failed in 156 runs under load, and the encoder alone wrote four frames the same way in 2,100 encodes, with 3 second versions in 1,500 encodes of nine frames beside them.
  A clip of six frames or more in either could bring this failure back.
- Why the encoder chooses one version or the other is inside the system and not shown.
