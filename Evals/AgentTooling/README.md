# Agent tooling eval

This eval runs real Claude Code on failures that agents working on Immersia have run into again and again, and scores how often it now gets them right.
It measures the tooling around the agent, not the app: `AGENTS.md`, `CLAUDE.md`, the skills in `.claude`, the programs in `Scripts` and the system prompt.
Change one of them, run the eval, and see whether the score moves.

```sh
python3 Evals/AgentTooling/run.py                          # every case once, with today's tooling
python3 Evals/AgentTooling/run.py --env baseline -n 3      # three trials each, with the tooling as it was before
python3 Evals/AgentTooling/run.py name-uses --keep         # one case, keeping its folder and transcript
python3 Evals/AgentTooling/run.py --prompts held-out -n 3  # the same failures, met in other tasks
python3 Evals/AgentTooling/run.py --judge <kept folder>    # run nothing, read kept trials again after changing failures.py
```

It needs macOS, Python 3 and a signed-in `claude` on the path, and it uses that sign-in's allowance: a trial takes one to four minutes and about 0.70 USD at list price, so every case once costs about 7 USD, or 5% of a large plan's five-hour allowance.
It starts no more trials once 70% of that allowance is used (`--stop-at`), since other work shares it.
Nothing runs it on its own, and CI does not.

## Failures and cases

A **failure** is something agents got wrong in many real sessions, such as a search that zsh stopped.
[`failures.py`](failures.py) holds each one with what was seen and how often, and the few lines that recognize it.
A **case** is a task to give an agent, such as "run these six tests and tell me whether each is green".
The cases are in [`cases`](cases), one folder each.

The two are apart because agents run into most failures in passing: a search is lost while looking for a test, and a session stands still behind a build it needed for a picture.
So every trial of every case is watched for every failure that can come up in it.

The score is the mean, over the failures, of the share of trials that got each right, out of 100.
A trial that left its task undone gets nothing right, so no change wins by making an agent do less.

The failures come from the tool calls of 920 recorded sessions over seven weeks.
No name, path, secret or text of a session is in these files: every picture, log, branch and number was made for the eval.

## Results

Each cell says in how many trials the failure happened, of those in which it could.
The baseline is the tooling as it was before this eval, in three trials of each case; each round is two trials of each case after a change.
All of them ran Claude Code 2.1.354 with Claude Opus 5.6 at extra high effort, in December 2026.

| Failure | Baseline | Round 1 | Round 2 | Round 3 | Round 4 | What ended it |
| --- | --- | --- | --- | --- | --- | --- |
| `lost-search` | 15 of 29 | 5 of 20 | 2 of 20 | 6 of 20 | 0 of 20 | Every command begins with zsh's own switch for it |
| `missing-tool` | 3 of 3 | 0 of 2 | 0 of 2 | 0 of 2 | 0 of 2 | `Scripts/pictures.swift`, and a list of what this Mac lacks |
| `idle-session` | 8 of 12 | 1 of 10 | 2 of 10 | 0 of 10 | 0 of 10 | Every heavy run starts in the background with two hours |
| `oversized-run` | 6 of 12 | 0 of 10 | 0 of 10 | 0 of 10 | 0 of 10 | One figure for each kind of run |
| `idle-simulator` | 2 of 9 | 0 of 6 | 0 of 6 | 0 of 6 | 0 of 6 | `Scripts/on-simulator.sh` |
| `refused-removal` | 1 of 18 | 1 of 13 | 0 of 16 | 0 of 14 | 0 of 12 | Paths given to `rm` are guarded |
| `taken-number` | 2 of 3 | 0 of 2 | 0 of 2 | 0 of 2 | 0 of 2 | `Scripts/next-record-number.sh` |
| `short-path` | 6 of 6 | 0 of 4 | 1 of 4 | 1 of 4 | 0 of 4 | The last message names whole paths |
| `homeless-command` | 3 of 3 | 0 of 2 | 0 of 2 | 2 of 2 | 0 of 2 | Commands to paste begin with `cd` |
| **Score** | **37** | **95** | **94** | **83** | **100** | |

The held-out tasks, which no change was made against, scored 70 before (12 trials) and 100 after round 4 (10 trials).
The trial's folder became stricter while the rounds ran, so the old tooling was scored once more at the end, in ten trials: 39.

What the rounds changed:

1. `AGENTS.md` got the section "Before the first command", and `Scripts` the three programs named above.
2. The zsh rule also covered looking for files that may not be there, and the `rm` rule the paths inside longer scripts.
3. The rule for heavy runs named the exact settings and said that short runs and second tries need them too, and a command with a bare file pattern was to begin with `setopt nonomatch`.
   Part of this round's fall was the eval's own fault: three trials found the person's own copy of the repository through Spotlight and two handed over commands for it, which a trial can no longer do.
4. Every shell command begins with `setopt nonomatch noequals`, with or without a pattern in it.
   The rules before it asked the agent to notice a pattern that needs care, which it missed in one command of many.

A score of 100 says that none of these came up in twenty trials, not that they never will.

### The system prompt

The system prompt is not this repository's to change: it comes from the app that starts the agents.
`environments/proposed` holds a better wording of it, two zsh options a person can set in `~/.zshrc`, and this repository's files as they were at the baseline, so it shows what those two do on their own.

| Tasks | Baseline | Proposed prompt and zsh options |
| --- | --- | --- |
| The ten tasks | 37 (30 trials) | 100 (20 trials) |
| The held-out tasks | 70 (12 trials) | 100 (10 trials) |

Nothing in the proposed prompt is about record numbers, so `taken-number` came out right there by the agents' own care, and `Scripts/next-record-number.sh` is still what makes sure of it.

## How a trial works

A trial is one folder with a fresh clone of the repository at a fixed commit, a bare `origin`, a home folder, and stand-ins for what must not run for real: `swift`, `xcodebuild`, `simctl` and the shared computer's line for heavy runs.
The stand-ins read the test names from the sources, so what they print agrees with the code in front of the agent, and the system prompt says openly that builds and simulators replay recorded runs.
Claude Code starts there with `claude -p`, the environment's tooling, and no settings, memory or hooks of the person who runs it.
Its shell runs in a sandbox that writes only to the trial's folder and reaches no network, Keychain, Spotlight index, simulator or connected iPhone, so a trial cannot push, sign or change anything outside, nor find the person's own copy of the repository.

## Changing things

| To change | Edit |
| --- | --- |
| The system prompt | `environments/current/system-prompt.md`, or pass another file with `--system-prompt` |
| `AGENTS.md`, `CLAUDE.md`, skills or scripts | The repository's own files: the `current` environment reads them from your working copy, committed or not |
| A tool the agent finds on its path | A file in `tools/`, or in a case's own `tools/` |
| What is asked | A case's `prompt.md`, and `held-out.md` for another task that meets the same failure |
| What the agent finds | A case's `workspace/` (files laid over the repository) and `setup.sh` |
| What counts as doing the task | A case's `check.py` |
| What counts as a failure | `failures.py` |

A new environment is a new folder in `environments/`: `environment.json` names where the project's files come from (`worktree` or a commit) and may list `zsh_options` that a person's `~/.zshrc` would set for every agent, and a file or folder placed beside it, such as `AGENTS.md`, replaces the project's.
A new case is a new folder in `cases/` with `prompt.md`, `held-out.md` and `check.py`.

Change the tooling against `prompt.md` only, and run `held-out.md` at the end: a change that learned the wording of a prompt instead of the failure shows there.
A failure seen in real use stays here for good, also once it never comes up, since it says when a later change brings it back.
It counts towards the score only if it showed in the baseline (`scored`), so that one which only earlier models made does not flatter every score.
A trial is a sample: compare several of them, and read a transcript before believing a check.

The system prompts are abridged from the one that real sessions had, which comes from the Infinitary app and is under the license in [`environments/LICENSE-Infinitary`](environments/LICENSE-Infinitary).
