# Job Setup 111

Every validation part began by writing 1.2 GB of evidence to its Mac's disk that nothing on it reads, and the packages part built MinIO from source each time.
From this change the Macs check the repository out without `Evidence/`, and the packages part keeps its MinIO build from run to run.

## What it cost and what it costs now

Measured on 24 December 2026 on one of GitHub's `macos-26` Macs, on a branch made for it (run 51696452313, job `setup`).

| Step | Before | Now | How often |
| --- | --- | --- | --- |
| Checkout | 47 s, and 47 s a second time | 5 s | Each of five parts |
| MinIO: Go's setup and the build | 169 s | Under 1 s to restore, and 3 s once to save | The packages part |

A full run therefore saves about 3.5 Mac minutes on checkouts and 2.8 on MinIO, of the 290 to 316 it takes, about 2%.
In the runs read for the audit behind this change a checkout took 31 to 47 seconds and the MinIO build 121 to 170, so the usual saving is nearer 5 minutes.
The five checkouts run side by side, so a pull request's checks end only about 40 seconds sooner for them, and the packages part about three minutes sooner for MinIO.

## The rules

- The checkout asks Git for file contents only as they are needed (`filter: blob:none`) and writes everything but `Evidence/`.
  The names of the records are still listed, so `git ls-files` and the keys of `Scripts/validation-reuse.py` are the same as in a whole checkout.
- The build of MinIO is kept in GitHub's cache under the machine's kind and a hash of `Scripts/install-r2-stand-in.sh`, which names MinIO's version, so a change of the script builds it again.
  GitHub drops it after seven days without use, and the next run then builds it.
- A pull request reads the copy `main` made and can write only its own, so none can replace the one `main` uses.
- `.github/workflows/r2-stand-in.yml` keeps `main`'s copy.
  On every push to `main` a Linux machine looks for it, in a few seconds, and only when it is missing one Mac builds it, in about three minutes.
  Without it nothing would: a merge whose pull request passed the packages part runs no packages part on `main` (`Scripts/validation-reuse.py`), and a pull request's own copy is of no use to the next one.
- The MinIO it finds is started once for its version before the tests use it, and a broken one fails there by name.

## What is given up

A script or test that begins to read `Evidence/` fails on CI with the file missing; nothing does today, and `Scripts/verify-product-name.sh` leaves the directory out by name.
A copy kept for up to seven days stands in for a build from source, so MinIO's source disappearing would show that much later.

## What was tested

The two checkouts were compared file by file on the Mac: they differ in `Evidence/` and Git's own settings alone, and the five document, name, map, site and parts checks passed in the smaller one.
MinIO was built, saved, removed, restored and started, and gave the same version and commit.

The workflow that keeps `main`'s copy ran twice on a branch of its own (run 51709632600).
The first time it found no copy, and one Mac built and saved it in 2 minutes 53 seconds.
The second time it found the copy in 4 seconds on Linux and started no Mac.
