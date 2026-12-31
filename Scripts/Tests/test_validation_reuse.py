"""Scripts/validation-reuse.py: a part is left out only when it already passed for the very files it reads.

The intent: agents' work on this repository uses less compute (the captain, 2026-12-24), and no part is left out for a
change it could fail on (Evidence/NativeApp/part-results-reused-106.md).
"""
import glob
import json
import os
import re
import shutil
import subprocess
import sys
import unittest

from support import ROOT, Sandbox

REPOSITORY = "example/Immersia"
# The documents part reads every live file, so it runs again for all but a record (Evidence/).
PARTS = ["documents", "packages", "harness", "ui-text", "ui-flows", "app"]
SCREENS = ["harness", "ui-text", "ui-flows", "app"]

# Answers `gh api repos/.../actions/artifacts?per_page=100&name=NAME` from records.json, a map of names to artifacts, and
# fails as gh does when GitHub cannot be reached if there is none.
GH = "#!" + sys.executable + r'''
import json, os, sys, urllib.parse
path = sys.argv[-1]
with open(os.path.join(os.environ["STUB_STATE"], "gh-calls"), "a") as calls:
    calls.write(path + "\n")
records = os.path.join(os.environ["STUB_STATE"], "records.json")
if not os.path.exists(records):
    sys.exit("error connecting to api.github.com")
name = urllib.parse.parse_qs(path.partition("?")[2])["name"][0]
found = json.load(open(records)).get(name, [])
json.dump({"total_count": len(found), "artifacts": found}, sys.stdout)
'''

# One file of each kind the repository holds, at the paths it holds them.
FILES = [
    ".github/workflows/native.yml", ".github/workflows/native-reruns.yml", "AGENTS.md", "README.md",
    "2026-09-29-film-camera-experience-v1-documents.zip", "2026-09-29-film-camera-experience-v1/adr/0016.md",
    "Evidence/NativeApp/dial.png", "Web/public/index.html", "Privacy/README.md", "Backend/convex/reads.ts",
    "App/Immersia/Sources/Orbit.swift", "App/Immersia/Sources/Resources/Notes.md", "App/Immersia/project.yml",
    "App/Immersia/Clip/ClipApp.swift", "App/Immersia/Tests/OrbitTests.swift", "App/Immersia/UITests/ContentSizeTests.swift",
    "App/Immersia/UITests/RollsUITests.swift", "App/Immersia/UITests/JournalFlowTests.swift",
    "App/Immersia/UITests/UITestSupport.swift",
    "App/Immersia/ClipUITests/ClipTests.swift", "App/Immersia/README.md", "Packages/RenderCore/Sources/RenderCore/FilmLook.swift",
    "Packages/MediaCatalog/Sources/MediaCatalog/Resources/README.md",
    "Packages/RenderCore/Tests/RenderCoreTests/FilmLookTests.swift", "Packages/RenderCore/README.md",
    "Probes/PopulatedJournalHarness/Sources/Notes.md", "Probes/PopulatedJournalHarness/Tests/WorkflowTests.swift",
    "Probes/TrialCommitStudy/Package.swift", "Scripts/validate-local.sh", "Scripts/screen-tests.sh",
    "Scripts/verify-web.sh", "Scripts/Tests/support.py", "Scripts/on-simulator.sh", "Evals/AgentTooling/failures.py",
]


class ValidationReuseTests(unittest.TestCase):
    def setUp(self):
        self.sandbox = Sandbox(self)
        self.sandbox.install(os.path.join(self.sandbox.tools, "gh"), GH)
        shutil.rmtree(self.sandbox.path("Scripts"))
        for path in FILES:
            self.write(path, "first\n")
        shutil.copy(os.path.join(ROOT, "Scripts", "validation-reuse.py"), self.sandbox.path("Scripts"))
        self.git("init", "-q")
        self.commit()

    def git(self, *arguments):
        subprocess.run(["git", "-c", "user.name=Test", "-c", "user.email=test@example.com", *arguments],
                       cwd=self.sandbox.tree, check=True, capture_output=True)

    def commit(self):
        self.git("add", "-A", "--", ":!tools", ":!state")
        self.git("commit", "-q", "-m", "change")

    def write(self, path, text):
        os.makedirs(os.path.dirname(self.sandbox.path(path)), exist_ok=True)
        with open(self.sandbox.path(path), "w") as file:
            file.write(text)

    def script(self, *arguments):
        result = self.sandbox.run(["python3", "-B", "Scripts/validation-reuse.py", *arguments], "")
        self.assertEqual(result.returncode, 0, result.stderr)
        return result.stdout

    def keys(self):
        keys = dict(line.split() for line in self.script("keys").splitlines())
        self.assertEqual(list(keys), PARTS)
        return keys

    def assertRunAgain(self, path, parts):
        """A change of one file changes the keys of exactly these parts."""
        before = self.keys()
        self.write(path, "second\n")
        self.commit()
        after = self.keys()
        self.assertEqual([part for part in PARTS if before[part] != after[part]], parts, path)

    def choose(self, parts, event="push", attempt="1", records=None):
        """The parts kept and the note, given the records GitHub holds, or none when GitHub cannot be read."""
        if records is not None:
            with open(os.path.join(self.sandbox.state, "records.json"), "w") as file:
                json.dump(records, file)
        environment = {name: value for name, value in os.environ.items() if not name.startswith("IMMERSIA_")}
        environment.update(PATH=self.sandbox.tools + os.pathsep + os.environ["PATH"], STUB_STATE=self.sandbox.state)
        result = subprocess.run(["python3", "-B", "Scripts/validation-reuse.py", "choose", REPOSITORY, event, attempt],
                                input="parts=%s\nnote=Every part ran.\n" % json.dumps(parts), cwd=self.sandbox.tree,
                                env=environment, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        lines = result.stdout.splitlines()
        self.assertEqual(len(lines), 2, "two step outputs, each on one line")
        return json.loads(lines[0][len("parts="):]), lines[1][len("note="):]

    def record(self, part, run=501, expired=False, head_repository=7):
        name = self.script("record", part).strip()[len("name="):]
        return {name: [{"name": name, "expired": expired,
                        "workflow_run": {"id": run, "repository_id": 7, "head_repository_id": head_repository}}]}

    def test_a_change_runs_again_the_parts_that_read_the_file(self):
        for path, parts in (
                ("App/Immersia/Sources/Orbit.swift", PARTS),
                ("App/Immersia/Sources/Resources/Notes.md", PARTS),
                ("Packages/RenderCore/Sources/RenderCore/FilmLook.swift", PARTS),
                (".github/workflows/native.yml", PARTS),
                ("Scripts/screen-tests.sh", PARTS),
                ("App/Immersia/Clip/ClipApp.swift", ["documents", "packages", "ui-text", "ui-flows", "app"]),
                ("App/Immersia/UITests/ContentSizeTests.swift", ["documents", "packages", "ui-text"]),
                ("App/Immersia/UITests/RollsUITests.swift", ["documents", "packages", "ui-flows"]),
                ("App/Immersia/UITests/JournalFlowTests.swift", ["documents", "packages", "ui-flows", "app"]),
                ("App/Immersia/UITests/UITestSupport.swift", ["documents", "packages", "ui-text", "ui-flows", "app"]),
                ("App/Immersia/Tests/OrbitTests.swift", ["documents", "packages", "app"]),
                ("App/Immersia/ClipUITests/ClipTests.swift", ["documents", "packages", "app"]),
                ("Probes/PopulatedJournalHarness/Tests/WorkflowTests.swift", ["documents", "packages", "harness"]),
                ("Probes/PopulatedJournalHarness/Sources/Notes.md", ["documents", "packages", "harness"]),
                ("Probes/TrialCommitStudy/Package.swift", ["documents", "packages"]),
                ("Packages/MediaCatalog/Sources/MediaCatalog/Resources/README.md", PARTS),
                ("Packages/RenderCore/README.md", ["documents"]),
                ("App/Immersia/README.md", ["documents"]),
                ("Packages/RenderCore/Tests/RenderCoreTests/FilmLookTests.swift", ["documents", "packages"]),
                ("Backend/convex/reads.ts", ["documents", "packages"]),
                ("Web/public/index.html", ["documents", "packages"]),
                ("Privacy/README.md", ["documents", "packages"]),
                ("Scripts/verify-web.sh", ["documents", "packages"]),
                ("Scripts/on-simulator.sh", ["documents", "packages"]),
                ("Evals/AgentTooling/failures.py", ["documents", "packages"]),
                ("2026-09-29-film-camera-experience-v1-documents.zip", ["documents"]),
                ("AGENTS.md", ["documents"]),
                ("Evidence/NativeApp/dial.png", [])):
            with self.subTest(path):
                self.assertRunAgain(path, parts)

    def test_it_names_the_parts_a_change_affects_since_a_commit(self):
        # Instead of the whole gate again after documents alone changed, 48 minutes on this Mac (record 106).
        self.write("App/Immersia/Tests/OrbitTests.swift", "second\n")
        self.commit()
        self.write("Evidence/NativeApp/dial.png", "second\n")
        self.commit()
        self.assertEqual(self.script("affected", "HEAD~2").split(), ["documents", "packages", "app"])
        self.assertEqual(self.script("affected", "HEAD~1"), "")

    def test_a_change_of_these_rules_runs_no_part_but_the_two_that_check_them(self):
        # The captain, 2026-12-25: make CI at least twice as fast. The rules choose parts and validate nothing themselves.
        before = self.keys()
        with open(self.sandbox.path("Scripts", "validation-reuse.py"), "a") as file:
            file.write("# changed\n")
        self.commit()
        after = self.keys()
        self.assertEqual([part for part in PARTS if before[part] != after[part]], ["documents", "packages"])

    def test_a_file_of_a_kind_no_list_names_runs_every_part_again(self):
        self.assertRunAgain("Fonts/Manrope.ttf", PARTS)
        self.assertRunAgain("Scripts/new-step.sh", PARTS)

    def test_no_screen_part_leaves_out_a_script_it_runs(self):
        # The scripts Scripts/validate-local.sh and Scripts/screen-tests.sh run in those parts.
        for script in ("validate-local.sh", "validation-parts.sh", "simulators.sh", "quiet-simulator.sh", "screen-tests.sh", "rerun-tests.py",
                       "dropped-touch-tests.py", "verify-release-excludes-testing-unlock.sh", "verify-app-clip-size.sh"):
            with self.subTest(script):
                self.assertTrue(os.path.exists(os.path.join(ROOT, "Scripts", script)))
                self.assertRunAgain("Scripts/" + script, PARTS)

    def test_a_screen_part_leaves_out_only_files_that_hold_nothing_but_suites_it_does_not_run(self):
        # The captain, 2026-12-25: make CI at least twice as fast. A suite a part runs, or a helper its suites call, that
        # moved into a file it leaves out would change with the part's old result standing.
        lists = subprocess.run(["sh", "-c", '. Scripts/validation-parts.sh; echo "$text_size_suites"; echo "$dark_suites"'],
                               cwd=ROOT, capture_output=True, text=True, check=True).stdout.splitlines()
        text_sizes, dark = (set(names.split()) for names in lists)
        files = {}
        for path in glob.glob(os.path.join(ROOT, "App", "Immersia", "UITests", "*.swift")):
            with open(path) as file:
                # What a file declares for others starts in its first column.
                declared = re.findall(r"^(?:final )?(class|struct|enum|extension|protocol|func|let|var|typealias|actor) (\w+)",
                                      file.read(), re.MULTILINE)
            files[os.path.basename(path)] = declared
        self.assertIn(("extension", "XCTestCase"), files["IntroductionUITests.swift"], "the declarations are found")
        suites = {name for declared in files.values() for kind, name in declared if kind == "class"}
        for part, runs in (("ui-text", text_sizes), ("ui-flows", suites - text_sizes), ("app", dark)):
            before = self.keys()[part]
            for name, declared in sorted(files.items()):
                self.write("App/Immersia/UITests/" + name, "changed for %s\n" % part)
                self.commit()
                after = self.keys()[part]
                if after == before:
                    with self.subTest(part=part, file=name):
                        self.assertEqual([kind for kind, _ in declared], ["class"], "it holds a suite and nothing else")
                        self.assertNotIn(declared[0][1], runs, "the part does not run its suite")
                before = after

    def test_a_part_that_passed_for_the_same_files_is_left_out_and_the_note_names_its_run(self):
        parts, note = self.choose(PARTS, records={**self.record("harness", 501), **self.record("app", 502)})
        self.assertEqual(parts, ["documents", "packages", "ui-text", "ui-flows"])
        self.assertIn("Ran now: documents, packages, ui-text, ui-flows.", note)
        self.assertIn("harness (https://github.com/example/Immersia/actions/runs/501)", note)
        self.assertIn("app (https://github.com/example/Immersia/actions/runs/502)", note)

    def test_main_runs_nothing_again_when_its_pull_request_proved_every_part(self):
        records = {}
        for part in PARTS:
            records.update(self.record(part))
        parts, note = self.choose(PARTS, records=records)
        self.assertEqual(parts, [])
        self.assertIn("Ran now: none.", note)

    def test_only_the_parts_the_change_needs_are_looked_for(self):
        self.assertEqual(self.choose(["documents"], event="pull_request", records={})[0], ["documents"])
        self.assertEqual(len(self.sandbox.calls("gh-calls")), 1)

    def test_a_forks_record_does_not_count(self):
        parts, _ = self.choose(SCREENS, records=self.record("harness", head_repository=8))
        self.assertEqual(parts, SCREENS)

    def test_an_expired_record_does_not_count(self):
        self.assertEqual(self.choose(SCREENS, records=self.record("harness", expired=True))[0], SCREENS)

    def test_a_record_for_other_files_does_not_count(self):
        records = self.record("ui-text")
        self.write("App/Immersia/Sources/Orbit.swift", "second\n")
        self.commit()
        self.assertEqual(self.choose(SCREENS, records=records)[0], SCREENS)

    def test_a_run_asked_for_by_hand_looks_for_no_record(self):
        records = self.record("harness")
        for event, attempt in (("workflow_dispatch", "1"), ("push", "2"), ("pull_request", "2")):
            with self.subTest(event=event, attempt=attempt):
                parts, note = self.choose(SCREENS, event=event, attempt=attempt, records=records)
                self.assertEqual(parts, SCREENS)
                self.assertIn("asked for by hand", note)
        self.assertEqual(self.sandbox.calls("gh-calls"), [])

    def test_when_github_cannot_be_read_every_part_runs(self):
        self.assertEqual(self.choose(PARTS)[0], PARTS)


if __name__ == "__main__":
    unittest.main()
