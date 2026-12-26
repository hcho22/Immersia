# Documents Without a Mac 110

A pull request that changes only documents, or only the product site, still took a GitHub Mac for half an hour.
The checks it needed take about a second and none of them needs a Mac.
They are now a part of their own, `documents`, which CI runs on Linux, and such a pull request runs that part alone.

## What it cost

The smallest set such a pull request could run was the packages part.
That part held the requirement map, product name, product site and documents ZIP checks beside the Swift tests of nine packages and three probes, the backend's tests and `RenderCore`'s tests in a simulator.

- From 21 November to 24 December 2026 the packages part of these pull requests took 1,245 Mac minutes, 3% of the 39,295 that validation used, counting those whose only other file was the documents ZIP (`documents-only-scope-104.md`).
- Since 17 December it took 26 to 41 minutes each time, after waiting for GitHub to find a Mac.

Part of this is also saved where an earlier result stands in for a part (`part-results-reused-106.md`).
Replayed over the runs since 14 December with that and `documents-only-scope-104.md` in place, this change leaves out another 17 of the 207 Mac jobs that remain, about 600 minutes.

## Why the packages part cannot tell the difference

No package, probe or backend test reads a Markdown file, the ZIP, `Evidence/` or `Web/`: a search of their sources and tests found none, and the only fixtures a package copies are its own.
The scripts' own tests read one of them: the product site check's tests try it on copies of `Web/`, so the documents part runs those too.
Markdown under `App` and the harness probe still counts as code, as before, since Xcode bundles what it finds there.

## What runs where

| Change | Before | Now |
| --- | --- | --- |
| Only documents, or only the site and documents | packages, on a Mac | documents, on Linux |
| Anything else, and every push to `main` | Five parts on five Macs | The same five on five Macs, and documents on Linux |

No check was removed.
A part's earlier result still stands in for a run (`part-results-reused-106.md`): packages no longer reads documents, so a merge of documents alone runs nothing on a Mac on `main` either.
The four moved out of packages into documents, and `Scripts/validate-local.sh` run whole does them first.

## What is given up

The package, probe and backend tests ran on these pull requests over code they had not changed, and an intermittent failure could show there by chance.
They still run on a pull request that changes any file they read, and on `main` after it merges.
This goes one step past the choice of 2026-10-13, which kept the packages part for a Markdown-only pull request.

## What was tested

The four checks and the scripts' own tests ran on GitHub's `ubuntu-latest` on 24 December, on a branch made for it (run 51696452313).
All four checks passed there, in about a second together.
Of the scripts' tests only those of `Scripts/collect-failure-evidence.sh` fail on Linux, since that script reads a Mac's own logs, so the scripts' tests stay in the packages part.

`Scripts/Tests/test_validation_scope.py` holds which part a change runs, and `Scripts/Tests/test_validate_local.py` holds what each part runs, that the six together run what the whole does, and that documents starts no Xcode or Swift and runs the same in `dash`, Linux's `sh`.
`Scripts/Tests/test_validation_reuse.py` holds that packages runs again for the site and not for a document.
The rules were broken ten ways, one at a time, and the tests failed each time.
