# Discard Answers First 159

Discarding one clip of a developed Movie held the whole Film screen until the Movie was made again without it.
For a full Super 8 Film that was 0.8 to 1.4 seconds on a fast Mac and 4.9 seconds on its slow cores, once for every clip discarded.
The screen now comes back after 1 to 5 milliseconds, and the Movie is made again behind it.
The Movie a person gets is the same, and so is what a discard removes before it answers.

## What was slow

`FilmProcessor.discard` did two things before it returned.
It recorded the discard and removed the clip, its original, its copies and every Movie that held it.
Then it assembled, proved and recorded a new Movie of the clips that were left.
The first part is what a person asked for and takes 1 to 5 milliseconds.
The second took the other 99 percent of the time, and while it ran the Film screen showed "Removing private media" in place of the clips, then began again at its top.
Three clips discarded in a row therefore made three Movies, and the next discard threw the first two away.

## What changed

- `FilmProcessor.discard` returns once the clip is gone.
  By then it has started the Movie's rebuild as the job that holds the Film, as Rebuild Movie does, and it returns that job for the caller to follow.
- A discard, a stop for leaving the screen and Delete Film each stop that job, and a stopped job no longer frees a Film that the next job holds.
- `JournalModel` keeps a mark for the rebuild of each Film.
  The Film is busy while the mark is there, and the screen stays awake.
  The next discard takes the mark over, so the rebuild it stopped clears nothing and says nothing.
- The Film screen keeps its clips, its place in the list and its header.
  The clip's row says "Discarded" at once, and the Movie's place says "Preparing Movie", which are words the app had before.
  That place is as large as the Movie, so no row moves when the Movie comes back.
- A rebuild that stopped because Immersia left the screen goes on when Immersia is back, without a word.
- A discard asked for during Save Developed to Photos still waits for Photos, since nothing can stop that save.
  The screen says "Removing private media" for that wait, as before, and shows the clips again once the clip is gone.

Photos and Instant prints have no Movie to make again, and their discard is as it was.

## Before and after

On an Apple M5 Pro with macOS 26.7.3 and Xcode 27.3, in optimized builds, on 28 December 2026.
The same benchmark was built against the packages of commit `e885179` and against those of this change, neither of them altered for the measurement.
One process made one change on its own copy of the Film; the two builds took turns and changed places each round, five runs each unless a row says otherwise.
The recordings are synthetic, 1440 x 1080 HEVC at 30 frames a second with stereo sound, 200 seconds in all, and every Film was developed by the build without the change.
"Held" is how long the person waits: from the call until `discard` returns.

| Discard | Held before, median (spread) | Held after, median (spread) | Times faster | Movie ready before | Movie ready after |
| --- | --- | --- | --- | --- | --- |
| The middle of 20 clips | 0.770 s (0.767 to 0.777) | 0.0013 s (0.0012 to 0.0016) | 592 | 0.770 s | 0.771 s |
| The middle of 60 clips | 0.927 s (0.920 to 0.938) | 0.0020 s (0.0018 to 0.0022) | 464 | 0.927 s | 0.929 s |
| The middle of 200 clips | 1.418 s (1.412 to 1.425) | 0.0044 s (0.0041 to 0.0046) | 322 | 1.418 s | 1.424 s |
| The only clip | 0.0008 s (0.0007 to 0.0009) | 0.0008 s (0.0007 to 0.0009) | 1.0 | none | none |
| Ten of 60 clips, each as soon as the one before answered | 8.53 s (8.37 to 8.99) | 0.021 s (0.020 to 0.024) | 399 | 8.53 s | 0.875 s |
| Ten of 60 clips, two seconds apart | 8.50 s (8.47 to 8.50) | 0.073 s (0.047 to 0.086) | 116 | 8.50 s | 0.88 s of rebuild after the last |

In the two rows of ten, "held" is the sum of the ten waits.
The longest single wait among them was 0.016 s after, and 1.0 s before.
A single discard does the same work as before, so its Movie is ready at about the same time.
Ten in a row recorded one Movie in place of ten, a number a busy computer cannot move.
In every row both builds made the same Movie, frame for frame.

## In the app

The app's own Film screen was timed in an iOS 27.2 simulator, in debug builds, from the tap on "Discard" until the clips could be used again.
A screen test discarded three clips one after another, on five Films of 20 clips, one of 60 and one of 200, in each build.

| Film | Before, median (spread) | After, median (spread) | Discards |
| --- | --- | --- | --- |
| 20 clips of 10 s | 0.822 s (0.775 to 0.989) | 0.014 s (0.011 to 0.048) | 15 each |
| 60 clips | 1.077 s (0.992 to 1.103) | 0.042 s (0.040 to 0.046) | 3 each |
| 200 clips | 1.687 s (1.619 to 1.702) | 0.032 s (0.029 to 0.049) | 3 each |

A simulator runs on the Mac's processor, so those times say nothing about an iPhone.
The recordings of the two show the difference: before, the clips gave way to "Removing private media" and the screen came back at its top; after, the list stayed where it was, the clip read "Discarded" and the Movie's place read "Preparing Movie".
Frames of the first discard, 20 a second, show no removal screen and no row out of place.

## Bad conditions

Twenty clips of 10 s unless it says otherwise.

| Condition | Before | After |
| --- | --- | --- |
| Background cores (`taskpolicy -c background`), the middle of 200 clips | Held 4.89 s (4.22 to 4.92) | Held 0.014 s (0.014 to 0.015), the Movie ready after 4.88 s (4.72 to 4.89) |
| Background cores, ten of 60 clips without a pause, 3 runs | Held 28.0 s (26.4 to 28.4) in all, ten Movies | Held 0.076 s (0.067 to 0.078) in all, one Movie, ready after 2.92 s |
| Originals chosen to go and still there, 20 different clips | Held 13.6 s (13.4 to 13.7), 6,840 pictures decoded | Held 0.0015 s (0.0012 to 0.0018), the Movie ready after 13.6 s, 6,840 pictures decoded |
| A Movie the comparison with its clips cannot prove, so it is decoded whole | Held 6.54 s (6.48 to 6.56), 3,420 pictures decoded | Held 0.0013 s (0.0012 to 0.0021), the Movie ready after 6.55 s, 3,420 pictures decoded |
| No space left while the new Movie is written, 3 runs on a small volume | The discard failed after 0.6 to 1.4 s with the clip gone, the other 19 kept and no Movie; Rebuild Movie made it once there was space | The discard answered after 0.003 to 0.004 s; the rebuild failed with the same words, and the rest is the same |
| The process killed at 60 moments of two discards in a row | No fault found | No fault found |
| Immersia left 0.1 s after the discard and back 2 s later, in the simulator, 5 runs | The Movie was there on return, since a simulator lets an app in the background run on | The Movie was ready 0.850 s (0.836 to 0.855) after the return, with no alert |
| A clip discarded while Photos is still writing the Movie | "Removing private media" until Photos is done, then the new Movie is made, then the clips show | The same words until Photos is done, then the clips show while the new Movie is made |

A next discard now has to stop the rebuild of the one before it, and waits for that.
How long was measured at 8 moments of a rebuild of 20 clips, at 8 of the two long rebuilds in the table above, and on background cores at 6 of a rebuild of 200 clips and 3 of a long one, two or three runs each.
Medians were 0.002 to 0.13 s, and 0.009 to 0.22 s on background cores; the longest single one was 0.25 s.
Apart from the leaving in the table, nothing measured made a person wait longer than before.
There the person finds "Preparing Movie" where the Movie could have been ready, for as long as one rebuild takes.

A rebuild that is stopped halfway has done work for nothing.
That is never more than before, since before it was finished and then thrown away.

## What a discard still does, and where

| Rule | Where it holds now |
| --- | --- |
| A discard is acknowledged only once the clip, its original, its copies and every Movie that holds it are off the disk (PRD 2.1 FR-16) | `FilmProcessor.discard` returns after the record is written and the files are removed, as before; only the new Movie comes later |
| A removal that fails is reported, and the clip does not come back | The discard fails with the error it had, and starts no rebuild |
| No picture or player on the screen holds the clip | The row and the player change in the same update of the screen, on the discard's answer; until then the Film is hidden from its viewers, as before |
| A Movie is shown only once it is whole, proven and recorded | The rebuild is a Development like any other, with the same proof and the same transaction |
| Originals go only after their clip and the Movie were decoded whole (PRD 2.1 FR-08) | The rebuild, as before; `finishRemovingOriginals` leaves the Film alone while it runs |
| A sound change, an export, a Development or a choice about originals does not run beside the making of a Movie | The Film is busy until the rebuild ends, and each refuses with the error it had |
| Delete Film stops what runs and leaves nothing | It stops the rebuild first |
| Nothing is developed while Immersia is off the screen | The rebuild stops when the app leaves, and at once if the app left during the discard; it goes on only once the app is active again |
| A discard waits for work that is under way on its Film and cannot be stopped | A save to Photos, as before, with the same words on the screen |

## What is different for a person

- A discard's rebuild now stops when Immersia leaves the screen, as Rebuild Movie does, and is made again from the start once Immersia is back.
  Before, a discard went on for as long as iOS let it, so its Movie could be ready on return.
  If Immersia is closed while it is away, the Film offers Rebuild Movie at the next launch, as it did before when Immersia was closed during a discard.
- A rebuild that fails now says so in an alert after the clip is shown as discarded, with the same words as before.

## Ended in the middle

`Probes/DevelopmentProcessExit` ends a real process at nine points of a discard and reopens the store as a launch does.
The points are the discard recorded with its files still there, the rebuild begun, its treatments assigned, the Movie being written, the Movie written and not recorded, the Movie recorded, its cleanup, a second discard stopping the first one's rebuild, and the second discard recorded with its files still there.
After each, the clips left, their originals and their choices were byte for byte what they were, the discarded clip's bytes were in no file of the app's folder, and the Film had a whole Movie or made one of exactly the clips left.
The same test on the commit before found the same state at the eight points it has; it has no rebuild for a second discard to stop.

A separate sweep ended the process with a kill signal at 60 moments of two discards in a row, 0 to 1.2 s in after the change and 0 to 2 s before it, on a full Movie of 20 different clips.
It searched every file for the discarded clips and compared every other clip with the one before.
Neither build had a fault.

## What holds it

- `MovieChangeTests` holds a rebuild open and requires that the discard has answered with its clip gone, that ten discards record one Movie, that the next discard answers only after the rebuild it stopped has ended with its files still there, that a stopped rebuild does not free the Film the next one holds, that leaving the screen and Delete Film stop it, that a removal that fails is still reported, and that other Films are not held up while nothing is prepared beside it.
  Counts and order hold these tests, never a clock.
- `DevelopmentStopTests` requires the same of the app: the Film shows again while its Movie is made, what would touch the Movie is refused, the stopped rebuild leaves the next one's mark and says nothing, a rebuild stopped by leaving is made on return without a word, a discard during a save to Photos shows its wait, and Delete Film says nothing.
- `PopulatedWorkflowTests` discards clips on the Film screen while a rebuild is held, and requires the other clips' rows in their place.
- `DevelopmentProcessExitTests` has the nine points above.

Each was run against code it must reject, which was the build before, or a copy with one fault: the discard waiting for the Movie, the next discard not waiting for the rebuild it cancelled, a stopped job freeing the Film, a rebuild going on after the app left or after Delete Film, a failed removal hidden, a capture prepared beside the rebuild, a stop for leaving that is reported and not made up for, a stop heard of after the return that waits for the next one, the clips left on the screen while a discard waits for Photos, no rebuild at all, no discard at all, and a relaunch that leaves the files a kill left.
Each failed there.

Eight package tests that read the Movie straight after a discard now await its rebuild first, because that order changed on purpose; what they require of the Movie is unchanged.
Two of the app's read a rebuild's failure from the alert, where the discard threw it before.

## What is not proven

- No physical iPhone was used, so the time on one is not known.
  Background cores stand in for a slow processor, not for an old iPhone.
- A power cut was not tried, only the end of the process.
- VoiceOver's place in the list was not followed with VoiceOver on.
  The rows keep their place, which a screen test holds.
