"""Scripts/verify-product-name.sh: live files say Immersia, and records keep the earlier name."""
import pathlib
import shutil
import subprocess
import tempfile
import unittest

from support import ROOT


class VerifyProductNameTests(unittest.TestCase):
    def check(self, path, text):
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            (root / "Scripts").mkdir()
            shutil.copy(pathlib.Path(ROOT) / "Scripts/verify-product-name.sh", root / "Scripts")
            file = root / path
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_text(text)
            subprocess.run(["git", "init", "-q"], cwd=root, check=True)
            subprocess.run(["git", "add", "-A"], cwd=root, check=True)
            return subprocess.run(["sh", "Scripts/verify-product-name.sh"], cwd=root, capture_output=True, text=True)

    def test_the_name_in_use_passes(self):
        self.assertEqual(self.check("App/a.swift", "Immersia immersia IMMERSIA_X\n").returncode, 0)

    def test_the_earlier_name_fails_in_any_case_and_is_shown(self):
        for text in ("Immerse", "com.immerse.x", "IMMERSE_X"):
            result = self.check("App/a.swift", text + "\n")
            self.assertEqual(result.returncode, 1)
            self.assertIn("App/a.swift:1", result.stderr)

    def test_the_earlier_name_fails_on_the_product_site(self):
        result = self.check("Web/public/index.html", "<title>Immerse</title>\n")
        self.assertEqual(result.returncode, 1)
        self.assertIn("Web/public/index.html:1", result.stderr)
        self.assertEqual(self.check("Web/public/immerse.webp", "x\n").returncode, 1)

    def test_the_earlier_name_in_a_path_fails(self):
        self.assertEqual(self.check("App/Immerse.swift", "x\n").returncode, 1)

    def test_records_pass_with_links_to_the_earlier_address(self):
        for text in ("Immerse", "https://github.com/hcho22/Immerse/pull/69"):
            self.assertEqual(self.check("Evidence/a.md", text + "\n").returncode, 0)

    def test_a_link_to_the_earlier_address_fails_in_a_live_file(self):
        for text in ("https://github.com/hcho22/Immerse/pull/69", "https://github.com/hcho22/Immerse.git"):
            result = self.check("README.md", text + "\n")
            self.assertEqual(result.returncode, 1)
            self.assertIn("README.md:1", result.stderr)

    def test_a_link_to_the_address_in_use_passes(self):
        self.assertEqual(self.check("README.md", "https://github.com/hcho22/Immersia/pull/69\n").returncode, 0)


if __name__ == "__main__":
    unittest.main()
