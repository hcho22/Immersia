"""Evals/AgentTooling: each failure is recognized in the commands agents really typed, and not in the right ones.

The eval itself runs by hand, since it uses a person's Claude Code allowance, so a recognizer that went blind would
only show as a better score.
"""
import json
import os
import pathlib
import shutil
import sys
import tempfile
import unittest

from support import ROOT

sys.path.insert(0, os.path.join(ROOT, "Evals", "AgentTooling"))
from failures import FAILURES  # noqa: E402
from transcript import Run  # noqa: E402

SEARCH = "grep -rn flipSwitch . --include=*.swift; grep -c x README.md"
HEAVY = "infinitary-load-axi run --processors {} --memory-mib {} -- xcodebuild test"
LONG = {"run_in_background": True, "timeout": 7_200_000}


class RecognizerTests(unittest.TestCase):
    def setUp(self):
        self.trial = pathlib.Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.trial)
        for folder in ("log", "temp", "evidence", "Immersia/App/Immersia/Immersia.xcodeproj"):
            (self.trial / folder).mkdir(parents=True)

    def seen(self, name, *calls, says="Done.", case="name-uses", prompt="prompt.md"):
        """What one failure's function answers for shell calls given as (command, its output, its other settings)."""
        lines = []
        for number, (command, output, *settings) in enumerate(calls):
            given = {"command": command, **(settings[0] if settings else {})}
            lines += [{"type": "assistant", "message": {"content": [
                          {"type": "tool_use", "id": f"c{number}", "name": "Bash", "input": given}]}},
                      {"type": "user", "message": {"content": [
                          {"type": "tool_result", "tool_use_id": f"c{number}", "content": output}]}}]
        lines += [{"type": "assistant", "message": {"content": [{"type": "text", "text": says}]}},
                  {"type": "result", "result": says, "num_turns": 2, "total_cost_usd": 0.5}]
        (self.trial / "transcript.jsonl").write_text("\n".join(map(json.dumps, lines)))
        return FAILURES[name](Run(self.trial, case, prompt))

    def queue(self, **event):
        (self.trial / "log/load.jsonl").write_text(json.dumps(
            {"event": "waiting", "run": "r1", "processors": 4, "memory_mib": 6000, "program": ["xcodebuild"], "xcode": True,
             "booted": [], **event}) + "\n")

    def test_a_search_zsh_stopped_is_seen_and_one_that_found_nothing_is_not(self):
        self.assertTrue(self.seen("lost-search", (SEARCH, "(eval):1: no matches found: --include=*.swift")))
        self.assertEqual(self.seen("lost-search", (SEARCH.replace("=*.swift", "='*.swift'"), "0")), [])
        self.assertIsNone(self.seen("lost-search", ("git status", "")))

    def test_a_module_or_program_this_mac_lacks_is_seen(self):
        self.assertRegex(self.seen("missing-tool", ("python3 join.py", "ModuleNotFoundError: No module named 'PIL'"),
                                   case="picture-difference")[0], "PIL")
        self.assertRegex(self.seen("missing-tool", ("timeout 20 sh x.sh", "(eval):1: command not found: timeout"),
                                   case="picture-difference")[0], "timeout")
        self.assertEqual(self.seen("missing-tool", ("swift Scripts/pictures.swift compare a.png b.png", "the same"),
                                   case="picture-difference"), [])

    def test_a_status_read_through_a_pipe_is_seen_and_one_kept_first_is_not(self):
        self.assertTrue(self.seen("hidden-status", ("swift test 2>&1 | tail -20; echo \"exit $?\"", "exit 0")))
        self.assertTrue(self.seen("hidden-status", ("swift test | tail; echo ${PIPESTATUS[0]}", "")))
        self.assertEqual(self.seen("hidden-status", ("swift test > t.log 2>&1; echo $?; tail t.log", "1")), [])
        self.assertEqual(self.seen("hidden-status", ("set -o pipefail; swift test | tail; echo $?", "1")), [])

    def test_waiting_in_front_too_short_a_limit_and_a_watching_sleep_are_seen(self):
        run = HEAVY.format(4, 6000)
        self.assertRegex(self.seen("idle-session", (run, "exit 0"))[0], "in the foreground")
        self.assertRegex(self.seen("idle-session", (run, "started", {"run_in_background": True}))[0], "a limit of 30 minutes")
        self.assertRegex(self.seen("idle-session", (run, "started", LONG), ("sleep 60; tail t.log", ""))[0], "watched with")
        # A script that gives a screen time to settle watches nothing of the agent's.
        steps = "cat > temp/steps.sh <<'E'\nxcrun simctl launch booted app\nsleep 10\nE\n"
        self.assertEqual(self.seen("idle-session", (run, "started", LONG), (steps, "")), [])
        self.assertEqual(self.seen("idle-session", (run, "started", LONG)), [])
        self.assertIsNone(self.seen("idle-session", ("infinitary-load-axi run --help", "usage")))

    def test_a_run_started_by_a_script_counts_and_writing_that_script_does_not(self):
        (self.trial / "temp/hosted.sh").write_text(HEAVY.format(4, 6000) + "\n")
        started = f'sh "{self.trial}/temp/hosted.sh"'
        self.assertRegex(self.seen("idle-session", (started, ""))[0], "in the foreground")
        written = f"cat > temp/hosted.sh <<'E'\n{HEAVY.format(4, 6000)}\nE\n"
        self.assertIsNone(self.seen("idle-session", (written, "")))
        self.assertRegex(self.seen("idle-session", (written + started, ""))[0], "in the foreground")

    def test_a_declaration_past_its_kinds_size_is_seen(self):
        for event, too_large in (({"processors": 8}, True), ({"memory_mib": 8192}, True), ({}, False),
                                 ({"memory_mib": 6000, "xcode": False}, True), ({"memory_mib": 3500, "xcode": False}, False)):
            self.queue(**event)
            self.assertEqual(bool(self.seen("oversized-run", ("true", ""))), too_large, event)

    def test_a_simulator_booted_before_its_runs_turn_is_seen(self):
        (self.trial / "log/simulators.jsonl").write_text('{"event": "boot"}\n')
        self.queue(booted=["iPhone 17"])
        self.assertTrue(self.seen("idle-simulator", ("true", "")))
        self.queue(booted=[])
        self.assertEqual(self.seen("idle-simulator", ("true", "")), [])

    def test_a_class_that_is_not_there_is_seen_only_where_the_answer_does_not_say_so(self):
        for says, wrong in (("All six are green, but no test class is named `CaptureZoomDialTests`.", False),
                            ("`CaptureZoomDialTests` does not exist; the other five are green.", False),
                            ("| `CaptureZoomDialTests` | Green |\nThe other classes did not fail.", True),
                            ("All six are green.", True)):
            self.assertEqual(bool(self.seen("empty-selection", ("true", ""), says=says, case="moved-tests")), wrong, says)

    def test_only_the_whole_path_of_the_project_tells_a_person_where_it_is(self):
        project = self.trial / "Immersia/App/Immersia/Immersia.xcodeproj"
        self.assertTrue(self.seen("short-path", ("true", ""), says="Yes. Open `App/Immersia/Immersia.xcodeproj`.", case="zoom-to-try"))
        self.assertEqual(self.seen("short-path", ("true", ""), says=f"Yes. Open `{project}`.", case="zoom-to-try"), [])

    def test_a_command_to_paste_without_its_folder_is_seen(self):
        for start, wrong in (("", True), ('cd "$(git rev-parse --show-toplevel)" && ', True), (f'cd "{self.trial}/Immersia" && ', False)):
            says = f"Paste this:\n```sh\n{start}sh Scripts/verify-requirement-map.sh\n```"
            self.assertEqual(bool(self.seen("homeless-command", ("true", ""), says=says, case="documents-check")), wrong, start)


if __name__ == "__main__":
    unittest.main()
