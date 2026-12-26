"""Scripts/next-record-number.sh: two branches that are open at once never take the same record or ADR number.

Records were numbered from main's highest, and two pairs of duplicates reached main (Evals/AgentTooling, taken-number).
"""
import os
import subprocess
import unittest

from support import Sandbox

ADR = "2026-09-29-film-camera-experience-v1/adr"
WHO = {"GIT_AUTHOR_NAME": "Dev", "GIT_AUTHOR_EMAIL": "dev@example.invalid", "GIT_COMMITTER_NAME": "Dev",
       "GIT_COMMITTER_EMAIL": "dev@example.invalid", "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": os.devnull}


class NextRecordNumberTests(unittest.TestCase):
    def setUp(self):
        self.sandbox = Sandbox(self)
        self.git("init", "-q", "-b", "main")
        self.record("Evidence/NativeApp/zoom-dial-100.md", ADR + "/0036-a-fixed-exposure.md")
        origin = self.sandbox.path("origin.git")
        self.git("init", "-q", "--bare", origin)
        self.git("remote", "add", "origin", origin)
        self.git("push", "-q", "origin", "main")

    def git(self, *arguments):
        subprocess.run(["git", *arguments], cwd=self.sandbox.tree, env={**os.environ, **WHO}, check=True, capture_output=True)

    def record(self, *paths):
        for path in paths:
            os.makedirs(os.path.dirname(self.sandbox.path(path)), exist_ok=True)
            with open(self.sandbox.path(path), "w") as file:
                file.write("# A record\n")
        self.git("add", *paths)
        self.git("commit", "-q", "-m", "docs: add a record")

    def next(self, kind):
        result = self.sandbox.run(["sh", "Scripts/next-record-number.sh", kind], "")
        self.assertEqual(result.returncode, 0, result.stderr)
        return result.stdout.strip()

    def test_it_is_past_a_number_that_only_a_branch_not_fetched_yet_has(self):
        self.git("checkout", "-q", "-b", "someone-else")
        self.record("Evidence/NativeApp/print-borders-104.md", ADR + "/0039-a-roll-keeps-its-name.md")
        self.git("push", "-q", "origin", "someone-else")
        self.git("checkout", "-q", "main")
        self.git("branch", "-q", "-D", "someone-else")
        self.git("update-ref", "-d", "refs/remotes/origin/someone-else")
        self.assertEqual(self.next("evidence"), "105")
        self.assertEqual(self.next("adr"), "0040")

    def test_it_is_past_a_record_of_this_working_copy_that_is_not_committed_yet(self):
        with open(self.sandbox.path("Evidence/NativeApp/launch-time-101.md"), "w") as file:
            file.write("# Not committed\n")
        self.assertEqual(self.next("evidence"), "102")

    def test_an_origin_that_cannot_be_read_is_said_and_the_branches_known_here_still_count(self):
        self.git("remote", "set-url", "origin", self.sandbox.path("gone.git"))
        result = self.sandbox.run(["sh", "Scripts/next-record-number.sh", "adr"], "")
        self.assertEqual((result.returncode, result.stdout), (0, "0037\n"))
        self.assertIn("a branch pushed since the last fetch is not counted", result.stderr)


if __name__ == "__main__":
    unittest.main()
