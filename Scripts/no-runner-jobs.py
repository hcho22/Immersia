#!/usr/bin/env python3
"""Says which jobs of a Native validation run GitHub gave no runner, and starts them again when nothing else failed.

GitHub's Apple silicon Macs run short (GitHub's own notice on the jobs: "Due to capacity constraints, jobs targeting
macOS arm64 runners may experience longer queue times."). A job GitHub cannot place waits in its queue for 15 minutes
to over two hours and is then cancelled before it runs a step, with the failure annotation NOT_ACQUIRED. Such a job
proves nothing about the commit, yet it left the summary check red (Evidence/NativeApp/no-runner-reruns-095.md):

- `say`, run by the summary check when it fails, names each such job of the run's current attempt, how long it waited
  and what happens next, so a red check says plainly when GitHub's runners, not the commit, left it red.
- `rerun`, run by .github/workflows/native-reruns.yml when a run ends, asks GitHub to rerun the run's failed jobs only
  when all of these hold: the run ended in failure; every job that did not pass is one GitHub gave no runner, or the
  summary check; the run's commit is still the newest on its branch; and the run has had fewer than MAX_ATTEMPTS
  attempts. A job that ran and failed is never started again here, whatever its cause, so a failure of the code or of
  a test stays as it was.

A job counts as given no runner only when it was cancelled, ran no step and carries GitHub's annotation NOT_ACQUIRED
word for word. A job a person cancelled carries "The run was canceled by @..." instead and does not count.

usage: no-runner-jobs.py (say | rerun) <owner/repository> <run id> <summary job name>

Reads GitHub's API through `gh api`, which takes its token from GH_TOKEN. Prints what it found, as workflow commands
GitHub shows on the run, and adds the same words to the step summary. Exits 1 when it cannot read the run or start it
again.
"""
import datetime
import json
import os
import subprocess
import sys
import urllib.parse

NOT_ACQUIRED = "The job was not acquired by Runner of type hosted even after multiple attempts"
# In the four days read, GitHub gave one part no runner in five attempts in a row and placed it in the sixth
# (Evidence/NativeApp/no-runner-reruns-095.md). Eight attempts leave two more, and an attempt that starts only
# unplaced jobs again costs queue time alone, since a job no runner took uses no runner's time.
MAX_ATTEMPTS = 8
PASSED = ("success", "skipped", "neutral")


class Unreadable(Exception):
    pass


def api(path, method="GET"):
    command = ["gh", "api", "-X", method, path]
    result = subprocess.run(command, capture_output=True, text=True)
    if result.returncode != 0:
        raise Unreadable("gh api %s %s: %s" % (method, path, (result.stderr or result.stdout).strip()))
    return json.loads(result.stdout) if result.stdout.strip() else None


def moment(stamp):
    return datetime.datetime.strptime(stamp, "%Y-%m-%dT%H:%M:%SZ")


def listed(names):
    names = list(names)
    return names[0] if len(names) == 1 else ", ".join(names[:-1]) + " and " + names[-1]


def read(repository, run_id):
    """The run, the jobs of its newest attempt, and those of them GitHub gave no runner."""
    run = api("repos/%s/actions/runs/%s" % (repository, run_id))
    jobs = api("repos/%s/actions/runs/%s/jobs?filter=latest&per_page=100" % (repository, run_id))["jobs"]
    unplaced = []
    for job in jobs:
        if job.get("conclusion") != "cancelled" or job.get("steps"):
            continue
        annotations = api("repos/%s/check-runs/%s/annotations" % (repository, job["id"]))
        if any(note.get("annotation_level") == "failure" and note.get("message") == NOT_ACQUIRED for note in annotations):
            unplaced.append(job)
    return run, jobs, unplaced


def failed_after_running(jobs, unplaced, summary):
    """The finished jobs that did not pass for another reason: neither unplaced nor the summary check, which fails
    whenever another job does."""
    ids = {job["id"] for job in unplaced}
    return [job for job in jobs if job["name"] != summary and job["id"] not in ids
            and job.get("status") == "completed" and job.get("conclusion") not in PASSED]


def finding(unplaced):
    minutes = [round((moment(job["completed_at"]) - moment(job["created_at"])).total_seconds() / 60) for job in unplaced]
    names = listed(job["name"] for job in unplaced)
    if len(unplaced) == 1:
        return ("GitHub gave no runner to %s. It waited %d minutes in GitHub's queue and was cancelled before it ran a "
                "step, with GitHub's annotation \"%s\". Nothing in this commit failed it." % (names, minutes[0], NOT_ACQUIRED))
    return ("GitHub gave no runner to %s. They waited %s minutes in GitHub's queue and were cancelled before they ran a "
            "step, with GitHub's annotation \"%s\". Nothing in this commit failed them."
            % (names, listed(str(number) for number in minutes), NOT_ACQUIRED))


def them(unplaced):
    return "it" if len(unplaced) == 1 else "them"


def hindrance(run, unplaced, failed):
    """Why the unplaced jobs cannot be started again by themselves, or None when they can."""
    if failed:
        return ("%s not started again, because %s did not pass for another reason."
                % ("It is" if len(unplaced) == 1 else "They are", listed(job["name"] for job in failed)))
    if run["run_attempt"] >= MAX_ATTEMPTS:
        return ("This was attempt %d, the last of %d that start %s again by themselves: rerun the failed jobs once "
                "GitHub has runners." % (run["run_attempt"], MAX_ATTEMPTS, them(unplaced)))
    return None


class Output:
    """Lines for the run's page: workflow commands on standard output, and the same words in the step summary."""

    def __init__(self):
        self.lines = []

    def say(self, line, command=None, title=None):
        print("::%s title=%s::%s" % (command, title, line) if command else line)
        self.lines.append(line)

    def close(self):
        summary = os.environ.get("GITHUB_STEP_SUMMARY")
        if summary and self.lines:
            with open(summary, "a") as file:
                file.write("\n".join(self.lines) + "\n")


def say(repository, run_id, summary, output):
    run, jobs, unplaced = read(repository, run_id)
    failed = failed_after_running(jobs, unplaced, summary)
    if not unplaced:
        if failed:
            output.say("Every job that did not pass ran on a runner, so GitHub's supply of runners did not cause this result.")
        return 0
    reason = hindrance(run, unplaced, failed)
    after = reason or ("Once this run ends, Native validation reruns starts %s again as attempt %d of at most %d, unless "
                       "a newer commit has replaced this one on its branch." % (them(unplaced), run["run_attempt"] + 1, MAX_ATTEMPTS))
    output.say(finding(unplaced) + " " + after, "error", "GitHub gave no runner")
    return 0


def rerun(repository, run_id, summary, output):
    run, jobs, unplaced = read(repository, run_id)
    attempt = "Run %s, attempt %d" % (run_id, run["run_attempt"])
    if run["status"] != "completed":
        output.say("%s: not started again, since the run is %s, so it has already been started again."
                   % (attempt, run["status"].replace("_", " ")))
        return 0
    if run["conclusion"] != "failure":
        output.say("%s: not started again, since the run ended in %s." % (attempt, run["conclusion"]))
        return 0
    if not unplaced:
        output.say("%s: not started again, since every job that did not pass ran on a runner." % attempt)
        return 0
    found = finding(unplaced)
    reason = hindrance(run, unplaced, failed_after_running(jobs, unplaced, summary))
    if reason:
        output.say("%s: %s %s" % (attempt, found, reason), "warning", "Not started again")
        return 0
    branch = run["head_branch"]
    try:
        ref = "repos/%s/git/ref/heads/%s" % (run["head_repository"]["full_name"], urllib.parse.quote(branch))
        newest = api(ref)["object"]["sha"]
    except Unreadable as error:
        if "404" not in str(error):
            raise
        newest = None
    if newest != run["head_sha"]:
        why = ("%s has moved on to %s, whose own run speaks for the branch" % (branch, newest[:7]) if newest
               else "its branch %s no longer exists" % branch)
        output.say("%s: %s It is not started again, since %s." % (attempt, found, why), "notice", "Not started again")
        return 0
    try:
        api("repos/%s/actions/runs/%s/rerun-failed-jobs" % (repository, run_id), "POST")
    except Unreadable:
        # Someone may have started it again between the read and the request, which GitHub then refuses.
        if api("repos/%s/actions/runs/%s" % (repository, run_id))["status"] != "completed":
            output.say("%s: not started again here, since it was started again meanwhile." % attempt)
            return 0
        raise
    output.say("%s: %s Started its failed jobs again as attempt %d of at most %d."
               % (attempt, found, run["run_attempt"] + 1, MAX_ATTEMPTS), "notice", "Started again")
    return 0


def main(arguments):
    if len(arguments) != 4 or arguments[0] not in ("say", "rerun"):
        sys.exit(__doc__)
    action, repository, run_id, summary = arguments
    output = Output()
    try:
        return (say if action == "say" else rerun)(repository, run_id, summary, output)
    except (Unreadable, ValueError, KeyError, TypeError) as error:
        output.say("Could not read or rerun run %s through GitHub's API (%s)." % (run_id, error), "error", "GitHub's API failed")
        return 1
    finally:
        output.close()


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
