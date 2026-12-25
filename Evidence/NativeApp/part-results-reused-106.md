# Part Results Reused 106

Native validation ran the same parts over the same files again and again, on GitHub Macs that were hours in coming.
From this change a part that already passed for the very files it reads is left out, on any branch and on `main`.
This record gives the count behind it, the rules, what was tested, and what is given up.

## What was run twice

All 88 Native validation runs from 14 to 24 December 2026 were replayed against the keys this change makes: for each run the merged tree was rebuilt, each part's key was made from it, and the part was counted as left out when an earlier run had passed that part with that key, had ended before this run began and was under seven days old.

| Runs | Parts needed | Mac hours | Parts left out | Mac hours left out |
| --- | --- | --- | --- | --- |
| Pull requests (54) | 270 | 284.0 | 73 | 83.5 |
| Pushes to `main` (34) | 170 | 178.8 | 157 | 169.5 |
| All | 440 | 462.8 | 230 | 253.0 |

The counts of parts are exact for the runs replayed.
The hours are an estimate: each part is counted at its minutes in one whole run, 51608694673 (packages 35.3, harness 70.3, ui-text 70.3, ui-flows 65.4 and app 74.3, together 315.6).
Reruns are not counted, though GitHub's shortage of Macs made many (record 095).

Counted instead from the start and end times of the jobs themselves, over the longer span from 21 November to 24 December, `main` spent 8,921 Mac minutes on parts already green on the very tree it was given, out of 39,295 Mac minutes in all (23%).
In that count a repeat is an identical whole tree, so it leaves out what this change also saves: a part whose own files did not change while others did.

`main` repeats almost everything because a pull request is brought up to date before it merges: the tree the push validates is the tree the pull request already passed on.
Those repeats also hold the queue: this account may run five macOS jobs at a time, and one run of `main` takes all five.

## The rules

`Scripts/validation-reuse.py` names, for each part, the paths it does not read (`NOT_READ`).
Its key is a hash of the path, mode and content of every other file in the commit.
A part that passes uploads a small artifact named after its key, kept seven days, and the `scope` job looks for that name before it starts the part.

What is left out by mistake is never noticed, so each rule errs towards running a part:

- A path no list names counts as read. A new directory, script or package runs every part.
- The workflow and every script a part runs are in its key, so a change to how a part is validated runs it again.
- A record counts only from a run of this repository's own branches. A fork's run can upload an artifact of any name, so it never counts.
- Only a pass leaves a record. A failed part, or one GitHub gave no Mac, runs again.
- When GitHub's API cannot be read, the part runs.
- "Re-run all jobs" and a run started by hand (`workflow_dispatch`) look for no record and run every part.

`local-native` stays the one check to read.
It names each part that did not run and links the run that proved it, and it accepts a run with no parts only when the `scope` job left out every one.

The same keys answer the question on a Mac here: `python3 Scripts/validation-reuse.py affected <commit>` names the parts that read a file changed since that commit.
On 23 December the whole gate was run again here, 47.9 minutes side by side, after a change of seven documents; for that change the command names the packages part alone.

## What is given up

The same files are now validated once rather than twice or more, and that repeat did find things.
Of the 32 runs of `main` that ended from 14 to 24 December, 15 were red only because GitHub had no Mac for a part, one because the packages part reached its time limit, and six because a part ran and failed.
Those failures were intermittent as far as they were traced, and one intermittent failure on `main` led to a real fault of the app: run 49047916864, after a pull request that changed only Markdown (record 090).
With this change that run would have been left out if its parts had passed in the week before.
So a test that fails one time in twenty is met less often, and an intermittent fault is found later.
A run started by hand still looks for one.
Nothing that depends on the change itself is proven less: a part is left out only when every byte it reads is the same.

GitHub changes its Mac image about once a week, and with it Xcode's build or a simulator.
A record does not name the image, so for up to seven days a part can stand on a pass from the image before.
A person who can push to this repository could also upload a false record, as they could already change the workflow.

## What was tested

`Scripts/Tests/test_validation_reuse.py` runs the script over a small Git repository with GitHub's answers standing in, and holds which parts run again for a change of each kind of file, a file no list names, each script the simulator parts run, a fork's record, an expired one, one for other files, a run asked for by hand, an API that cannot be read, and the parts named as affected since a commit.
The rules were broken ten ways, one at a time, and the tests failed each time.

Not shown until this is on `main`: a real run that finds a record and leaves a part out, since the first run with this workflow is the first to leave any.
