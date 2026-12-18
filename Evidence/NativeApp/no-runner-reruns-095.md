# No-Runner Reruns 095

From 15 to 18 December 2026, ten of the fifteen Native validation runs on `main` failed only because GitHub found no runner for one or more parts.
Each such part waited in GitHub's queue, was cancelled before it ran a step, and left the summary check `local-native` red with nothing wrong in the commit.
Pull requests met the same thing, and their checks went green only after someone reran the run by hand, up to five times.
This record names what GitHub did, why it is GitHub's supply of Macs rather than the account's own limit, what changed and what is still not shown.
Every number is read from GitHub's job readings and check annotations for the runs named.

## What GitHub did

A part GitHub could not place ended with conclusion `cancelled`, no runner (`runner_id` 0, an empty `runner_name`) and no steps.
Its check run carries the failure annotation "The job was not acquired by Runner of type hosted even after multiple attempts", and GitHub's notice "Due to capacity constraints, jobs targeting macOS arm64 runners may experience longer queue times."
The notice also appears on jobs that did get a runner, so only the failure annotation marks a part GitHub gave up on.
The annotation was read on the parts with no runner of runs 50314476743, 50064056801, 49322497104 and 49817983134 below, of run 49653023206, and of attempt 2 of pull request run 50314609643, a rerun by hand in which ui-text and ui-flows went without a runner again after 15 minutes.

`main`'s runs, oldest first:

| Commit | Run | Parts with no runner (minutes in the queue) | Other failures |
| --- | --- | --- | --- |
| 36aee99 | 49426953554 | none | packages, past its 110-minute limit (record 092) |
| 637f624 | 49472228653 | none | packages, on its runner |
| 694bb61 | 49552070843 | ui-text (103), ui-flows (118), packages (123) | none |
| d270925 | 49552133642 | packages (127), ui-flows (133) | none |
| 4156973 | 49623407242 | ui-text (90) | none |
| 8dd546c | 49659948916 | none | none: passed |
| 3db9d83 | 49813082322 | packages (15), harness (20), app (20) | none |
| 8707cf0 | 49844119377 | app (22), ui-text (20), harness (35) | none |
| c1f56b6 | 49920817722 | ui-flows (113), app (118), harness (120) | none |
| 0477f68 | 49921073231 | ui-text (124), ui-flows (127), packages (122) | none |
| 162ff3e | 49945336773 | none | none: passed |
| fce361c | 50064056801 | ui-text (101), packages (103) | none |
| 91397df | 50064149180 | ui-flows (114), app (109), ui-text (116), harness (113) | none |
| 0104a9d | 50156113616 | none | app, on its runner |
| b6afc20 | 50314476743 | ui-text (55), harness (58) | none |

GitHub gave up on a part after 15 minutes at the least and 133 at the most.

Three pull request runs show how many attempts a part could go without a runner:

| Run | Part | Attempts with no runner (minutes in the queue) | Attempt that ran it |
| --- | --- | --- | --- |
| 49817983134 | harness | 1 to 4 (45, 35, 85, 63) | 5 |
| 50064462550 | app | 1 to 3 (33, 15, 15) | 4 |
| 49322497104 | mini-app, now app | 1 to 5 (about 15 each) | 6 |

In attempt 4 of run 49322497104 the packages part also ran past its 110-minute limit on its runner (record 092), a failure of its own.

## Why it is GitHub's supply, not the account's limit

GitHub lets a personal account run five macOS jobs at once, and a job over that limit waits rather than being cancelled.
On 18 December, after main's `app` part ended at 15:07 UTC, four of the account's macOS jobs were running, and none of the account's other repositories had a run in progress.
Five queued Native validation jobs did not start in the 10 to 20 minutes that followed, while four and then three macOS jobs ran, and GitHub cancelled each of them with the annotation above.
GitHub's own notice names the cause: its Apple silicon Mac runners are short.
Nothing in this repository can make GitHub place a job sooner; GitHub's larger runners are a separate pool, paid by the minute.

## What changed

- When `local-native` fails, its last step (`Scripts/no-runner-jobs.py say`) names each job of the run's current attempt that GitHub gave no runner, how long it waited, and whether it will be started again, as an error annotation on the check and in the step summary.
  When every job that failed ran on a runner, it says that GitHub's supply did not cause the result.
  It fetches the scripts only after the verdict and only when the verdict failed, since a fetch can fail by itself: in run 50359435366 every part passed, and a connection reset while the step fetched the scripts first turned `local-native` red.
- A new workflow, `.github/workflows/native-reruns.yml`, runs when a Native validation run ends in failure.
  It asks GitHub to rerun the run's failed jobs (`Scripts/no-runner-jobs.py rerun`) only when every job that did not pass is one GitHub gave no runner, or `local-native`, which fails whenever another job does; the run's commit is still the newest on its branch; and the run has had fewer than eight attempts.
- A job counts as given no runner only with GitHub's failure annotation word for word, no steps and conclusion `cancelled`.
  A job a person cancelled carries "The run was canceled by @..." instead, as in run 49653023206, and does not count.
- A job that ran and failed, timed out or was cancelled on its runner is never started again, so this is no retry of a test or a build.
- GitHub's rerun of failed jobs keeps the parts that passed and starts only the cancelled ones and `local-native`, so the rerun costs queue time and no part's time.
- A commit its branch has moved past is not started again, since its newer commit's run speaks for the branch and the Macs are short; its `local-native` still says that GitHub gave it no runner.

Eight attempts leave two more than the longest streak read, five attempts in a row without a runner in run 49322497104.

## How it was checked

- `Scripts/Tests/test_no_runner_jobs.py` runs the script against GitHub's readings of eight runs, cut to the fields it reads, through a stand-in for `gh api`.
  Five are named above; the other three are the first attempt of run 49817983134, whose branch was deleted after its pull request merged, run 50314609643 read while its second attempt was going, and run 50341036374, this change's own first run.
  Twelve breaks of the script each failed at least one test: the annotation check, the no-steps check, the branch-head check, the summary check's exclusion, the cap, the stop at a job that failed on its runner, the minutes waited, the checks that the run has ended and ended in failure, the stop when no job lacked a runner, the line saying every failed job ran, and the rerun request itself.
- In run 50341036374 GitHub gave `ui-text` no runner and cancelled it after 56 minutes, and `local-native`'s new step named it on the check with that wait.
  Its words then said "them" for the one part; the script now says "it" for one part, which that run's reading and two others hold in three tests that failed on the earlier words.
- The script, run on a Mac against GitHub's live public API with its one write answered by a stand-in, named ui-text (55 minutes) and harness (58 minutes) for run 50314476743 and would have started it again as attempt 2.
  For run 50064056801 it named ui-text and packages and did not start it again, since `main` had moved on.
  For run 50156113616 it said that every job that did not pass ran on a runner.

## What is not shown

- GitHub runs a `workflow_run` workflow only from the default branch, so `native-reruns.yml` could not run before it was merged.
  Its first rerun on GitHub's own runners comes with the first run after the merge in which GitHub gives a part no runner.
- Whether GitHub starts `native-reruns.yml` again when a rerun it started with its own token ends was not found in GitHub's documentation.
  If it does not, a run is started again once by itself, not up to seven times, and `local-native`'s words that it will be started again hold only for the first attempt.
- Whether GitHub's shortage lasts.
  The readings cover four days.
