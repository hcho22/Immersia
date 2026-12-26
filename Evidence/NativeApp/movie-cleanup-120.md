# Movie Cleanup 120

A person who develops a Super 8 or 16mm Film can choose to remove its originals.
The removal decoded the whole Developed Movie again for every clip, so a Film of many clips stayed "Preparing Movie" for minutes after its Movie was ready.
It now proves the Movie once and each clip at most once, and removes all the chosen originals together.
At the end of a Development, which has just decoded them all, it decodes nothing.

Everything here was measured on 2026-12-24 and 2026-12-25 on an Apple M5 Pro with macOS 26.7.3 and Xcode 27.3, in optimized builds.
"Before" is the packages at `9ad6934`.

## What was slow

`DevelopmentWorker.cleanup` asked for a full decode of the clip and of the Movie inside its loop over the clips, and the removal then hashed both again.
A Film of 20 clips decoded its Movie 20 times.
The time grew with the number of clips times the length of the Movie.

There are three ways into it: the end of a Development whose originals are to go, Save Originals to Photos, and Remove from Immersia without saving.

## Before and after

One benchmark was linked against the packages of each commit, neither of them edited, and took turns between the two, each run in its own process on its own copy of one Film.
The clips are synthetic, 1920 x 1440 HEVC at 30 frames a second with stereo sound, as an iPhone records them.
Times are medians with the lowest and highest run.

| What ran | Runs | Before | After | Times faster |
| --- | --- | --- | --- | --- |
| Develop Film, 72 clips on a full 200 s Super 8 | 1 before, 3 after | 483.6 s | 48.6 s (48.5 to 50.4) | 9.9 |
| - its removal | 1 before, 3 after | 433.7 s | 0.19 s (0.19 to 0.21) | 2,236 |
| Develop Film, 20 clips of 1 s on Super 8 | 5 | 19.5 s (18.9 to 19.9) | 6.5 s (6.3 to 8.8) | 3.0 |
| - its removal | 5 | 12.6 s (12.4 to 12.8) | 0.04 s (0.04 to 0.05) | 286 |
| Develop Film, 5 clips of 4 s on 16mm | 5 | 12.1 s (11.0 to 14.2) | 6.8 s (6.6 to 8.2) | 1.8 |
| - its removal | 5 | 4.7 s (4.6 to 4.8) | 0.04 s (0.03 to 0.05) | 120 |
| Save Originals to Photos, 5 clips of 4 s | 5 | 6.0 s (5.9 to 6.1) | 3.5 s (3.3 to 3.6) | 1.7 |
| Remove without saving, 20 clips on a full 200 s | 2 | 125.8 s (125.4 to 126.1) | 12.3 s (12.1 to 12.5) | 10.2 |
| Remove without saving, 10 clips on a full 200 s | 3 | 65.4 s (65.0 to 66.1) | 12.2 s (12.2 to 12.4) | 5.3 |
| Remove without saving, 5 clips of 4 s | 5 | 3.6 s (3.6 to 3.8) | 1.3 s (1.3 to 1.4) | 2.7 |

The run of 72 clips before the change takes 8 minutes, so it was made once here; an earlier one took 487.9 s.

"The removal" in a Development is the time from the reveal to the end, in which the Movie is ready and the Film's screen still waits.
The rest of a Development is not changed here.

The work itself was counted too, which a busy computer cannot move:

| What ran | Full decodes before | after | Picture frames decoded before | after | Data hashed before | after |
| --- | --- | --- | --- | --- | --- | --- |
| Develop Film, 72 clips on a full 200 s | 361 | 217 | 274,104 | 16,560 | 46.5 GB | 2.2 GB |
| Develop Film, 20 clips of 1 s | 101 | 61 | 9,240 | 1,680 | 1.6 GB | 0.2 GB |
| Save Originals to Photos, 5 clips of 4 s | 20 | 16 | 3,360 | 1,920 | 0.4 GB | 0.2 GB |
| Remove without saving, 20 clips on a full 200 s | 40 | 21 | 75,600 | 7,200 | 13.1 GB | 1.2 GB |
| Remove without saving, 10 clips on a full 200 s | 20 | 11 | 39,600 | 7,200 | 6.8 GB | 1.2 GB |

After the runs of one Film by either build, the Developed Clips and the Movie had the same SHA-256.
Each Development of its own gives a Film new grain, so whole Developments cannot be compared that way; the change touches no rendering.

## Memory

`Checksum` read a file a megabyte at a time, and each piece stayed in memory until the code next waited for something.
Hashing a full Movie therefore held all 200 MB of it, and removing every original in one pass, as this change first did, added 400 MB to what a Development of 72 clips had reached.
Each piece is now let go as soon as it is hashed, which helps every file the app hashes.

| Highest memory of the process | Before | After |
| --- | --- | --- |
| Develop Film, 72 clips on a full 200 s | 1,126 MB | 278 to 312 MB |
| Develop Film, 20 clips of 1 s | 221 to 236 MB | 117 to 137 MB |
| Remove without saving, 20 clips on a full 200 s | 504 to 618 MB | 42 to 43 MB |

## What is still checked

Every check from before still runs, in one transaction for all the originals of a Movie Film:

- each capture is revealed;
- a choice is recorded for its original, and one that waits for Photos stays;
- an original saved to Photos has a receipt for exactly the stored file;
- each clip and the Movie are recorded, are on disk and still have their recorded hash, read from the disk inside the transaction;
- each clip and the Movie were decoded whole, and that decode is of the file with that hash.

A Development's own decode counts for the last one, since the hash ties it to the stored file.
A file changed since then has another hash, and keeps the originals.
Removing on the hash alone would be faster still outside a Development, about 0.4 s for a full Movie in a trial.
It was not done, because PRD 2.1 FR-08 acceptance A03 asks for a decodable, hash-verified clip and Movie before an original goes.

A photo's original still goes on its own, after its own decode.

## One difference

The originals of a Movie Film now go together or not at all.
Before, each went as soon as its own clip was checked, so a Film with a damaged third clip lost its first two originals and kept the rest.
Now it keeps them all, which only errs toward keeping.

## A removal cut off

Before, a removal stopped by leaving the app, or by the app ending, left the remaining originals stored for good.
Their choice was recorded, so no button asked for the removal again, and nothing finished it by itself short of making the Movie again.

- A stop before the transaction leaves every original, with its record and its file.
- A stop after it leaves no original in the Film, and any file not deleted yet is on the list of deletions that the next launch finishes, as it already was.
- `FilmProcessor.finishRemovingOriginals` runs at launch and at each return to the screen, and finishes any removal cut off before its transaction.
  It takes only originals the person already chose to remove, stops when the app leaves the screen, and leaves a Film alone while it develops.
- If it fails for a Film, as with a damaged Movie, it does not try that Film again until the next launch, so a return to the app never decodes the same Movie over and over.

This also finishes removals an earlier version left behind.

## Bad conditions

Five clips of 4 s, once on each build unless it says otherwise.

| Condition | Before | After |
| --- | --- | --- |
| Efficiency cores only (`taskpolicy -c background`), 5 runs, medians | 4.3 s (4.1 to 4.4) | 1.7 s (1.6 to 1.7) |
| The app leaves the screen as the removal at the end of a Development begins | 5 originals left for good | 5 left, gone after the next launch's 1.3 s |
| The same 1 s and 2.5 s into the removal | 4 and 2 left for good | The removal had already ended |
| The process killed at 0, 0.3, 1 and 3 s of Remove without saving | 5, 5, 4 and 1 left for good | 5, 5 and 5 left, gone after the next launch's 1.4 to 1.5 s; ended before 3 s |
| One byte of the Movie changed on disk | Refused after 0.7 s, all 5 kept | Refused after 0.5 s, all 5 kept |
| One byte of clip 3 changed on disk | Refused after 1.8 s, the first 2 originals gone | Refused after 1.2 s, all 5 kept |
| The file of original 2 cannot be deleted, then can | The error is reported; the next launch deletes it, and 3 other originals stay for good | The error is reported; the next launch deletes it, and none is left |
| A volume with no room for one more write | Refused, all 5 kept; they stay when space is freed | Refused, all 5 kept; the next launch with space removes them |

In every case the Developed Clips and the Movie stayed as they were.
A first version decoded the clips before the Movie, and so read every clip before it found a damaged Movie; it now reads the Movie first.
A Film whose first clip is damaged is the one refusal that now takes longer, by one decode of the Movie.

More than 72 clips were not tried: in both builds measured here, such a Development fails before it reaches the removal.

## Tests

- `OriginalRemovalTests` (FilmRuntime) counts the decodes and file reads of all three ways in, stops a removal at each of its decodes, and checks what the next pass takes and leaves.
- `SourceCleanupTests` (FilmPersistence) holds the originals together: one that may not go, or one clip or Movie missing, changed or not verified, keeps them all.
  It also covers a file that cannot be deleted yet.
- `ChecksumTests` (FilmPersistence) hashes a 128 MB file and reads the memory it left behind.
- `DevelopmentStopTests` (the app) leaves the screen as the originals are about to go and comes back.

Each failed against code with the behavior broken: the decode per clip put back, Development's decodes not used, clips removed one at a time, no next pass, a damaged Movie tried at every return, a transaction for each original, no list of deletions, no call when the app returns, and no pool around each chunk read.
Counts and a memory reading hold the tests, never a clock.

## Not shown

- No iPhone ran this.
  The efficiency cores of a Mac stand in for a slow processor, not for an old iPhone's video decoder.
- Photos was a stand-in that accepts each file at once.
- A power cut was not tried, only the end of the process.
- A Development still decodes each new clip twice before the reveal, and Save Originals to Photos still decodes each original twice.
  Neither is part of the removal.
