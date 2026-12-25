# Superseded Runs 105

A pull request that got a new commit kept validating the old one, unless someone cancelled that run by hand.
From this change GitHub cancels it when the new commit's run is created.

## What it cost

Read from the start and end times of the jobs from 21 November to 24 December 2026, 12 pull request runs went on using Macs after a newer commit had replaced theirs, for 739 Mac minutes in all, about 2% of validation's time.
The largest was run 51390517139, on pull request 121, with 212 minutes in three jobs that all started after the newer commit was there.
The number is small because most replaced runs were cancelled by hand.
What the minutes leave out is the queue: this account may run five macOS jobs at a time and one run asks for five, so a replaced run stands ahead of the run that replaced it.
On 24 December pull request 127 had two runs waiting, and the older one, for a commit already replaced, had been in the queue 41 minutes longer.

## The rule

`.github/workflows/native.yml` puts the runs of one pull request in one `concurrency` group and cancels the one in progress.
Every other run is a group of its own: a push to `main` is never cancelled, so a break there still names the merge that made it.

`.github/workflows/native-reruns.yml` starts a run again only when it ended in failure and its commit is still the newest of its branch, so it leaves a cancelled run alone and its rerun never cancels a newer commit's run.

## What is given up

The result of a commit that has been replaced.
Two commits whose results are to be compared need two branches.

## What was shown

GitHub's own behavior is the proof, since nothing on a Mac here runs a workflow: this change's own pull request was opened with one commit and given a second at once, and GitHub cancelled the first commit's run.
