"""Scripts/verify-privacy.py: the privacy manifests, the App Store label's table and the app's links to the site agree.

The rule is this repository's need for one list behind every privacy answer (Privacy/README.md); each test plants one
disagreement in a copy of the real files.
"""
import pathlib
import plistlib
import shutil
import subprocess
import sys
import tempfile
import unittest

from support import ROOT

LIST = "Privacy/README.md"
APP = "App/Immersia/Sources/PrivacyInfo.xcprivacy"
CLIP = "App/Immersia/Clip/Resources/PrivacyInfo.xcprivacy"
FILES = [LIST, APP, CLIP, "App/Immersia/Sources/LegalPages.swift", "Scripts/verify-privacy.py",
         "Web/public/privacy.html", "Web/public/terms.html"]


class VerifyPrivacyTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = pathlib.Path(directory.name)
        for path in FILES:
            (self.root / path).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(pathlib.Path(ROOT) / path, self.root / path)

    def run_check(self):
        return subprocess.run([sys.executable, "-B", "Scripts/verify-privacy.py"], cwd=self.root, capture_output=True, text=True)

    def assertFails(self, needle):
        result = self.run_check()
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn(needle, result.stderr)

    def edit_manifest(self, path, edit):
        manifest = plistlib.loads((self.root / path).read_bytes())
        edit(manifest)
        (self.root / path).write_bytes(plistlib.dumps(manifest))

    def test_the_repository_agrees(self):
        result = self.run_check()
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_a_manifest_that_lists_no_collected_data_fails(self):
        self.edit_manifest(APP, lambda manifest: manifest.update(NSPrivacyCollectedDataTypes=[]))
        self.assertFails(f"{APP} does not declare NSPrivacyCollectedDataTypeEmailAddress")

    def test_a_type_the_label_does_not_list_for_the_app_clip_fails(self):
        shutil.copy(self.root / APP, self.root / CLIP)
        self.assertFails(f"{CLIP} declares NSPrivacyCollectedDataTypeEmailAddress")

    def test_an_answer_that_says_tracking_fails(self):
        self.edit_manifest(CLIP, lambda manifest: manifest["NSPrivacyCollectedDataTypes"][0].update(
            NSPrivacyCollectedDataTypeTracking=True))
        self.assertFails(f"{CLIP} answers NSPrivacyCollectedDataTypeName otherwise")

    def test_a_link_to_a_page_the_site_does_not_have_fails(self):
        (self.root / "Web/public/terms.html").unlink()
        self.assertFails("links to https://immersiacamera.app/terms, which Web/public does not have")


if __name__ == "__main__":
    unittest.main()
