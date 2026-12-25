# Newest Main 131

Every push to `main` started a run of its own, and each run asked GitHub for up to five Macs.
The account gets five Macs at once, so when several pull requests merge close together their runs wait behind each other, and most of them prove a `main` that has already been replaced.
On 25 December 2026 five merges between 15:36 and 16:27 UTC each held places in that queue.

## What changed

Runs of `main` now share one concurrency group (`.github/workflows/native.yml`).
One run is active and only the newest push waits for it.
A newer push replaces the one that waits, which GitHub marks cancelled with no job started.
A run that has started is never stopped, so `main` keeps getting results however quickly merges follow each other.
A pull request's runs keep their own rule (record 105), and a run started by hand is a group of its own.

## What it saves

The runs of the 30 days to 25 December were replayed through the rules that choose the parts (`Scripts/validation-scope.sh` and `Scripts/validation-reuse.py`, as they stand today), with each part at its median length.

| | Parts run | Mac hours | `main`'s own share |
| --- | --- | --- | --- |
| Every push to `main` runs | 290 | 276.4 | 53.8 |
| Only the newest waiting push runs | 274 | 262.6 | 40.0 |

Eight of the 51 runs of `main` would have been replaced.

## What it costs

Record 105 gave each push to `main` a run of its own, so that a break names the merge that made it.
That is given up when merges follow each other faster than their runs.

- A failure on `main` can come from any merge since the last run of `main` that ended, not only from the newest.
  To find which, start the workflow by hand on a branch at the commit in question: such a run is never replaced and runs every part.
- A replaced run shows as cancelled on its commit.
  It says nothing about that commit.
- "Re-run all jobs" on an old run of `main` takes the waiting place like any other run, and so replaces a newer push that waits.
  The automatic reruns do not do this: they leave a run alone when its commit is no longer the newest on `main` (`Scripts/no-runner-jobs.py`).

## How it was shown

A temporary workflow with the same `concurrency` rule for a push and one short Linux job ran on a temporary branch, which was pushed four times within four seconds on 25 December.
The first push's run started its job.
The second and third pushes' runs were cancelled within three seconds of being made, each as the next push arrived, and neither started a job.
The fourth waited as pending while the first ran.
Its job started one second after the first run's job ended, and it was the newest push.
No Mac was used.
