"""Scripts/no-runner-jobs.py against GitHub's own readings of eight Native validation runs of December 2026, cut to the
fields the script reads (Scripts/Tests/Fixtures/no-runner), with a stand-in for `gh api` answering from them.

The intent: a part GitHub gave no runner either gets one, by its run being started again, or the summary check says
plainly that GitHub had none, so a check is not left red by GitHub's supply of runners alone
(Evidence/NativeApp/no-runner-reruns-095.md). Nothing that ran and failed is started again.
"""
import json
import os
import sys
import tempfile
import unittest

from support import FIXTURES, Sandbox

REPOSITORY = "example/Immersia"
NOT_ACQUIRED = "The job was not acquired by Runner of type hosted even after multiple attempts"

# Answers `gh api [-X METHOD] PATH` from the fixture's api.json, keyed "METHOD PATH", and records each call; a path
# the fixture does not hold is answered as GitHub answers a missing one.
GH = "#!" + sys.executable + r'''
import json, os, sys
arguments = sys.argv[1:]
assert arguments[0] == "api", arguments
method = arguments[arguments.index("-X") + 1] if "-X" in arguments else "GET"
path = arguments[-1]
with open(os.path.join(os.environ["STUB_STATE"], "gh-calls"), "a") as calls:
    calls.write(method + " " + path + "\n")
with open(os.path.join(os.environ["STUB_FIXTURE"], "api.json")) as file:
    answers = json.load(file)
key = method + " " + path
if key not in answers:
    sys.exit("gh: Not Found (HTTP 404)")
if answers[key] is not None:
    json.dump(answers[key], sys.stdout)
'''


def case(name):
    return os.path.join(FIXTURES, "no-runner", name)


class NoRunnerJobsTests(unittest.TestCase):
    def setUp(self):
        self.sandbox = Sandbox(self)
        self.sandbox.install(os.path.join(self.sandbox.tools, "gh"), GH)
        self.summary = self.sandbox.path("step-summary.md")

    def run_script(self, action, fixture, run_id):
        command = ["python3", "-B", "Scripts/no-runner-jobs.py", action, REPOSITORY, str(run_id), "local-native"]
        return self.sandbox.run(command, fixture, environment={"GITHUB_STEP_SUMMARY": self.summary})

    def reruns(self):
        return [call for call in self.sandbox.calls("gh-calls") if call.startswith("POST ")]

    def step_summary(self):
        with open(self.summary) as file:
            return file.read()

    def at_attempt(self, fixture, run_id, attempt):
        """A copy of a fixture in which the run has reached another attempt."""
        with open(os.path.join(fixture, "api.json")) as file:
            answers = json.load(file)
        answers["GET repos/%s/actions/runs/%d" % (REPOSITORY, run_id)]["run_attempt"] = attempt
        copy = tempfile.mkdtemp(dir=self.sandbox.tree)
        with open(os.path.join(copy, "api.json"), "w") as file:
            json.dump(answers, file)
        return copy

    def test_the_summary_check_names_the_parts_github_gave_no_runner_and_says_they_are_started_again(self):
        result = self.run_script("say", case("main-two-unplaced"), 50314476743)
        self.assertEqual(result.returncode, 0, result.stderr)
        line = ("GitHub gave no runner to ui-text and harness. They waited 55 and 58 minutes in GitHub's queue and "
                "were cancelled before they ran a step, with GitHub's annotation \"" + NOT_ACQUIRED + "\". "
                "Nothing in this commit failed them. Once this run ends, Native validation reruns starts them again "
                "as attempt 2 of at most 8, unless a newer commit has replaced this one on its branch.")
        self.assertEqual(result.stdout, "::error title=GitHub gave no runner::" + line + "\n")
        self.assertEqual(self.step_summary(), line + "\n")
        self.assertEqual(self.reruns(), [], "the summary check only says what happened")

    def test_the_summary_check_names_a_lone_part_github_gave_no_runner_in_the_singular(self):
        # The pull request run that showed the summary check's words: ui-text alone got no runner, every other part
        # passed.
        result = self.run_script("say", case("one-unplaced"), 50341036374)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, "::error title=GitHub gave no runner::GitHub gave no runner to ui-text. It waited 56 "
                         "minutes in GitHub's queue and was cancelled before it ran a step, with GitHub's annotation \""
                         + NOT_ACQUIRED + "\". Nothing in this commit failed it. Once this run ends, Native validation "
                         "reruns starts it again as attempt 2 of at most 8, unless a newer commit has replaced this one on "
                         "its branch.\n")

    def test_a_run_whose_only_failures_are_parts_github_gave_no_runner_is_started_again(self):
        result = self.run_script("rerun", case("main-two-unplaced"), 50314476743)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.reruns(), ["POST repos/example/Immersia/actions/runs/50314476743/rerun-failed-jobs"])
        self.assertIn("::notice title=Started again::Run 50314476743, attempt 1: GitHub gave no runner to ui-text and "
                      "harness. They waited 55 and 58 minutes", result.stdout)
        self.assertIn("Started its failed jobs again as attempt 2 of at most 8.", result.stdout)

    def test_a_run_at_its_last_attempt_is_not_started_again_and_its_summary_says_so(self):
        last = self.at_attempt(case("main-two-unplaced"), 50314476743, 8)
        said = self.run_script("say", last, 50314476743)
        self.assertEqual(said.returncode, 0, said.stderr)
        self.assertIn("This was attempt 8, the last of 8 that start them again by themselves: rerun the failed jobs "
                      "once GitHub has runners.", said.stdout)
        rerun = self.run_script("rerun", last, 50314476743)
        self.assertEqual(rerun.returncode, 0, rerun.stderr)
        self.assertIn("::warning title=Not started again::Run 50314476743, attempt 8:", rerun.stdout)
        self.assertEqual(self.reruns(), [])

    def test_a_run_whose_commit_the_branch_has_moved_past_is_not_started_again(self):
        result = self.run_script("rerun", case("main-superseded"), 50064056801)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.reruns(), [])
        self.assertIn("GitHub gave no runner to ui-text and packages. They waited 101 and 103 minutes", result.stdout)
        self.assertIn("It is not started again, since main has moved on to 91397df, whose own run speaks for the "
                      "branch.", result.stdout)

    def test_a_run_whose_branch_is_gone_is_not_started_again(self):
        # The first attempt of a pull request's run, in which GitHub gave none of the five parts a runner; the pull
        # request has since merged and its branch is deleted.
        result = self.run_script("rerun", case("branch-deleted"), 49817983134)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.reruns(), [])
        self.assertIn("GitHub gave no runner to harness, packages, ui-text, app and ui-flows. They waited 45, 30, 40, 45 "
                      "and 50 minutes", result.stdout)
        self.assertIn("It is not started again, since its branch inf/homebrew-disables-minio-on-2027-02-17-breaking-c392 "
                      "no longer exists.", result.stdout)

    def test_a_run_started_again_before_its_turn_is_not_started_a_second_time(self):
        # A pull request's run read while its second attempt was going, after its first had ended in failure.
        result = self.run_script("rerun", case("started-again-meanwhile"), 50314609643)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.reruns(), [])
        self.assertEqual(result.stdout, "Run 50314609643, attempt 2: not started again, since the run is in progress, so "
                                        "it has already been started again.\n")

    def test_a_part_that_failed_on_its_runner_is_never_started_again(self):
        said = self.run_script("say", case("main-app-failed"), 50156113616)
        self.assertEqual(said.returncode, 0, said.stderr)
        self.assertEqual(said.stdout, "Every job that did not pass ran on a runner, so GitHub's supply of runners did "
                                      "not cause this result.\n")
        rerun = self.run_script("rerun", case("main-app-failed"), 50156113616)
        self.assertEqual(rerun.returncode, 0, rerun.stderr)
        self.assertEqual(self.reruns(), [])
        self.assertIn("not started again, since every job that did not pass ran on a runner.", rerun.stdout)

    def test_a_run_in_which_a_part_also_ran_out_of_time_on_its_runner_is_not_started_again(self):
        # Attempt 4 of a pull request's run: packages reached its 110-minute limit, and mini-app got no runner.
        result = self.run_script("rerun", case("timed-out-beside-unplaced"), 49322497104)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.reruns(), [])
        self.assertIn("::warning title=Not started again::Run 49322497104, attempt 4: GitHub gave no runner to mini-app. "
                      "It waited 15 minutes in GitHub's queue", result.stdout)
        self.assertIn("It is not started again, because packages did not pass for another reason.", result.stdout)

    def test_a_job_a_person_cancelled_does_not_count_as_given_no_runner(self):
        # packages waited for a runner until a person cancelled the run; harness had got GitHub's annotation before.
        said = self.run_script("say", case("cancelled-by-a-person"), 49653023206)
        self.assertEqual(said.returncode, 0, said.stderr)
        self.assertIn("GitHub gave no runner to harness. It waited 114 minutes in GitHub's queue and was cancelled "
                      "before it ran a step", said.stdout)
        self.assertIn("It is not started again, because packages, ui-text and ui-flows did not pass for another "
                      "reason.", said.stdout)
        rerun = self.run_script("rerun", case("cancelled-by-a-person"), 49653023206)
        self.assertEqual(rerun.returncode, 0, rerun.stderr)
        self.assertEqual(self.reruns(), [])
        self.assertIn("not started again, since the run ended in cancelled.", rerun.stdout)

    def test_a_run_github_cannot_answer_for_fails_the_step_and_says_why(self):
        result = self.run_script("say", case("main-two-unplaced"), 1)
        self.assertEqual(result.returncode, 1)
        self.assertIn("::error title=GitHub's API failed::Could not read or rerun run 1 through GitHub's API "
                      "(gh api GET repos/example/Immersia/actions/runs/1: gh: Not Found (HTTP 404))", result.stdout)


if __name__ == "__main__":
    unittest.main()
