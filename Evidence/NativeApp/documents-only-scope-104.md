# Documents-Only Scope 104

A pull request that changed only documents still ran all five validation parts whenever it touched the product package, because of one file: the package's ZIP.
From this change the ZIP and the records under `Evidence/` count as documents, as Markdown already did.

## What it cost

`AGENTS.md` asks for the ZIP to be made again after any change under `2026-09-29-film-camera-experience-v1/`, and `Scripts/validation-scope.sh` counted that ZIP as code.
So a change of Markdown there, such as moving the pinned iPhone test candidate, ran harness, ui-text, ui-flows and app on four GitHub Macs, to test an app it had not touched.

Read from the start and end times of the jobs from 21 November to 24 December 2026:

| Where | Mac minutes in the four parts |
| --- | --- |
| 18 pull request runs, on 13 pull requests | 5,193 |
| Of those, since 14 December (11 runs) | 3,420 |

That is 13% of the 39,295 Mac minutes validation used in that time.
GitHub had no Mac for 42 of the parts asked for since 14 December, and each one refused added a wait and another attempt.
Of the last 118 merges to `main`, 22 changed only documents and the ZIP, and 15 more changed only Markdown.

Most of this is also saved where an earlier result stands in for a part (`part-results-reused-106.md`).
Replayed over the runs since 14 December with that in place, this change leaves out another 3 of the 210 Mac jobs that remain, about 210 minutes: the runs with no earlier result to stand in for them.

## Why the four parts cannot tell the difference

Only `Scripts/verify-document-package.sh` reads the ZIP: it compares it with the folder, in the packages part, which still runs.
No build, test or script reads a file under `Evidence/`; `Scripts/verify-product-name.sh` leaves the directory out by name.
Markdown under `App` and the harness probe still counts as code, since Xcode bundles what it finds in their source directories.
A push to `main` still needs all five parts, less those with a result for the very files they read (`part-results-reused-106.md`).

## What is given up

The simulator tests ran on these pull requests over an app they had not changed, and an intermittent failure could show there by chance.
A change of anything those tests read still runs them, on its pull request and on `main`.

## What was tested

`Scripts/Tests/test_validation_scope.py` holds the seven files of pull request 125, a real change of the pinned candidate, to the packages part alone, and holds a ZIP or an `Evidence` directory anywhere else to all five.
The rule was broken four ways, going back to the earlier one among them, and the tests failed each time.
