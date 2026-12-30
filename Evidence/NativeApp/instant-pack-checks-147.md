# Instant Pack Checks 147

An Instant print develops at the camera while the person waits for it.
Its Development also checked every earlier print of the pack again, so the wait grew with every print.
Each print now checks only itself, and the tenth takes no longer than the second.

## What was slow

`DevelopmentWorker` goes through all of a Film's captures.
For each it reads the stored master, decodes it whole and compares it with its record, and only then reveals it.
On a Disposable or a 6×6 that happens once, for the whole Roll.
On the Instant it happens after every exposure, and the prints already revealed went through it each time: 55 checks for a pack of ten.

## What changed

Development passes over an Instant print that is already revealed.
`finishVerifiedDevelopment` reveals a print in the same transaction that proves its stored master, and nothing else in the app reveals one, so there is nothing left to do for it.

A print that was stored but not yet revealed, as after a stop, is still checked before it shows.
Every other Camera develops as before.

## How it was measured

On an Apple M5 Pro with macOS 26.7.3 and Xcode 27.3, in Release builds, on 28 December 2026.
One benchmark was built against the packages of commit `e885179a` and against the same packages with the change, neither altered for the measurement.
That commit already prepares saved captures before Develop Film ([record 136](prepared-captures-136.md)), which leaves the Instant out and so took none of this cost away.
The benchmark develops a pack of ten through `FilmProcessor.develop`, one print after each save, from synthetic 12-megapixel JPEG files of about 4.2 MB.
The two builds took turns for five packs each, every pack in a process of its own, and changed places each round.
Checks were counted with the Development observer, and file reads at the call that opens a file to hash it.
Other work ran on the Mac at the same time, which moves the times but not the counts.

| Each pack | Before | After |
| --- | --- | --- |
| Prints checked for the 1st, 5th and 10th print | 1, 5, 10 | 1, 1, 1 |
| Prints checked for the whole pack | 55 | 10 |
| Master files read whole to be hashed, whole pack | 165 | 30 |
| Bytes hashed, whole pack | 136 MB | 25 MB |

The counts were the same in all five packs, and the bytes within 0.2 percent.

| Time, median (lowest to highest) | Before | After |
| --- | --- | --- |
| 1st print | 113 ms (97 to 135) | 104 ms (100 to 111) |
| 2nd print | 84 ms (69 to 107) | 68 ms (66 to 70) |
| 5th print | 114 ms (106 to 121) | 69 ms (57 to 72) |
| 10th print | 182 ms (166 to 195) | 56 ms (52 to 68) |
| Whole pack | 1,272 ms (1,233 to 1,343) | 685 ms (636 to 714) |
| Processor instructions, whole pack | 6,889 million (6,787 to 7,047) | 4,616 million (4,416 to 4,770) |

The first print is the slowest after the change because each pack began in a new process.

## The same prints

One pack of nine developed prints and a tenth waiting was copied and finished by each build.
All ten masters were the same byte for byte, all ten prints were revealed and the Development was complete in both.

## One difference

An earlier print's file that is damaged or missing used to stop the next one.
Now the next print develops, so the next exposure no longer notices.
Each build was given an earlier print with one byte changed, one cut in half and one missing.

### In a personal Film

These still notice, the same in both builds and for all three:

| What the person does | What happens |
| --- | --- |
| Saves the print to Photos | Refused, and nothing reaches Photos |
| Removes the original | Refused, and the original stays |
| Saves the original to Photos, after which it would be removed | The copy is saved, the removal is refused, and the original stays |

A removal finished at launch keeps the original too, but says nothing.
Viewing a print notices only a missing file: a changed or cut one is shown as it is.
So no original of a personal Film goes while its print is damaged.

### In a Group Film

A print that no longer matches its record is not sent, its original stays, and the shooter is told ([record 158](damaged-instant-print-158.md)).
At the commit measured that comparison did not exist yet, and both builds sent such a print and removed its original.
The next print's failure never held a send back, so this change neither caused that nor made it more likely.
A missing print was not sent, and its original stayed, in both builds.

## Tests

`InstantPackDevelopmentTests` (FilmRuntime) holds it by which files are read, never by a clock:

- Each print of a pack of ten reads its own master and no other.
- A damaged earlier print does not stop the next, and its original is kept.
- A print stored but not revealed, then damaged, is refused and stays sealed; whole again, it is revealed.

The first two failed against the code without the change.
The third failed against a change that passed over any print whose file is there.
All three then passed ten times in a row, and all 131 tests of FilmRuntime passed with the change on main at 47746fcd.
No App source changed, so the app's hosted tests are left to CI.

## Not shown

- No iPhone ran this, so the wait on a phone is not known.
- The time from the shutter to the print on screen was not measured, only the Development within it.
- A power cut was not tried.
- The Group Film steps were run one after another as the app makes them, without the app or the real server.
