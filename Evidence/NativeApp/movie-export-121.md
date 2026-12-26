# Movie Export 121

Saving a developed Movie to Photos read the whole Movie twice before Photos was asked.
A full Super 8 Movie of 200 seconds took 11 to 12 seconds of that on a fast Mac, however few clips it held.
It now takes about 0.2 seconds, and the file Photos is handed is the same.

## What was slow

The export decoded every frame and the sound of the stored Movie, copied the file, and decoded every frame and the sound of the copy.
Each decode ended by comparing the file's SHA-256 with the one on its record.
Finished prints took the same path: each was decoded where it is stored and again as the file handed over.

## What changed

A developed file's record already proves a whole decode.
`writeAssembledMovie` accepts a Movie only with a `VerifiedMedia` of the same SHA-256, which only a whole decode makes.
`finishVerifiedDevelopment` reveals a print only the same way, and nothing unrevealed can be exported.
Both rules have been in the repository since its Development was first written, so every stored Film meets them.

`FilmExportWorker` now hashes the stored file, compares it with the record, copies it, hashes the copy and compares again.
A file that does not match is decoded as before, and the export is refused with the same error.
An original is still decoded whole twice, where it is stored and in its copy.
A print edited in the Darkroom is new, so it is still made and decoded; only the stored master it is made from is known by its hash.
Nothing new is stored, and no stored file changes.

## How it was measured

On an Apple M5 Pro with macOS 26.7.3, in Release builds, on 24 December 2026.
The same benchmark was built against commit `9ad6934` and against the change, neither of them altered for the measurement.
One process made one export, on its own copy of the Film, up to a stand-in for Photos that does nothing.
The two builds took turns, and changed places each round.
Decodes were counted from outside the app, at AVFoundation's and ImageIO's own functions.
Every Film was made and developed by the build without the change.
Other work ran on the Mac at the same time.

| Export | Before, median (spread) | After, median (spread) | Ratio | Decodes before | Decodes after |
| --- | --- | --- | --- | --- | --- |
| Movie, 200 s, 2 clips, 207 MB | 12.05 s (11.77 to 12.46) | 0.185 s (0.182 to 0.218) | 65 | 2 picture, 2 sound | 0 |
| Movie, 200 s, 20 clips, 208 MB | 11.85 s (11.54 to 12.06) | 0.179 s (0.175 to 0.199) | 66 | 2 picture, 2 sound | 0 |
| Movie, 200 s, 40 clips, 210 MB | 11.82 s (11.57 to 13.62) | 0.189 s (0.187 to 0.214) | 63 | 2 picture, 2 sound | 0 |
| 27 prints, none edited | 1.332 s (1.282 to 1.384) | 0.134 s (0.124 to 0.150) | 9.9 | 54 | 0 |
| 27 prints, 13 edited | 1.537 s (1.493 to 1.605) | 0.673 s (0.660 to 0.709) | 2.3 | 67 | 26 |
| 27 prints, all edited | 1.814 s (1.771 to 1.903) | 1.390 s (1.272 to 1.810) | 1.3 | 81 | 54 |

Each row has five runs of each build.
The decodes left for an edited print are the one that makes it and the one that checks it.
An earlier round of the 20-clip Movie ran while the Mac was busy: 22.0 s (11.2 to 36.1) before and 0.306 s (0.200 to 0.329) after.
In every row the files handed over had the same SHA-256 from both builds.

## Bad conditions

On background cores, a stand-in for an old iPhone and not a measurement of one, the 20-clip Movie took 22.7 s (18.8 to 28.9, three runs) before and 0.418 s (0.409 to 0.706) after.
There 27 unedited prints took 2.17 s (1.73 to 2.71, five runs) before and 0.281 s (0.214 to 0.428) after.

The rest used the 20-clip Movie, once on each build.

| Condition | Before | After |
| --- | --- | --- |
| One byte of the stored Movie changed | Refused in 2.7 s | Refused in 3.1 s with the same error |
| One byte of the copy changed | Refused in 8.3 s | Refused in 2.9 s with the same error |
| The stored Movie missing | Refused at once | Refused at once with the same error |
| The Film deleted 60 ms into the export | Ended with a cancellation; the deletion took 0.08 s | The same; the deletion took 0.15 s |
| Photos fails after taking the file, then a retry | The retry hands over the same bytes | The same |

In the first four Photos was given nothing.
In all five no copy was left behind.

Two of these cost a little more than before.
A damaged stored Movie is hashed once before it is decoded, 0.4 s in this one run.
A hash cannot be interrupted while a decode can, so a cancel can wait for a hash of the file to finish, about a tenth of a second here.

## What holds it

`ExportProofTests` counts the media reads begun before Photos is asked: none for a developed Movie and four for its original, the picture and the sound of the stored file and of its copy.
It also changes one byte of a stored Movie, of its copy and of a stored print, and requires that none reaches Photos and that a retry with the whole file does.
The existing test of a Movie cut short still requires AVFoundation's own error.
No test counts the decodes of an unedited print, because ImageIO's decode is a C function a test cannot watch; the table's counts are the evidence for it.

## What is not proven

No physical iPhone was used, so the time on one, and the memory, are not known.
Photos' own saving comes on top and was not measured.
The hash proves that the bytes are the ones Development decoded, not that a later iOS can still play them.
