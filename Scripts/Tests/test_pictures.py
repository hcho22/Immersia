"""Scripts/pictures.swift: pictures are joined, cut and compared with what every Mac has.

Agents reached for Pillow and ImageMagick, which these Macs do not have, in 67 sessions (Evals/AgentTooling, missing-tool).
"""
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest
import zlib

from support import ROOT

PAPER, BUTTON = (243, 238, 228), (214, 180, 120)


def picture(path, width, height, button):
    """A screen of one color with a button at left 60, top 70, 30 pixels tall."""
    rows = []
    for y in range(height):
        row = [PAPER] * width
        if 70 <= y < 100:
            row[60:60 + button] = [BUTTON] * button
        rows.append(b"\0" + bytes(value for pixel in row for value in pixel))
    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))
    with open(path, "wb") as file:
        file.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
                   + chunk(b"IDAT", zlib.compress(b"".join(rows))) + chunk(b"IEND", b""))


@unittest.skipUnless(sys.platform == "darwin", "ImageIO is only on a Mac")
class PicturesTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        # Compiled once: interpreting the script costs its compile time in every call.
        cls.build = tempfile.mkdtemp()
        cls.addClassCleanup(shutil.rmtree, cls.build)
        cls.tool = os.path.join(cls.build, "pictures")
        subprocess.run(["swiftc", os.path.join(ROOT, "Scripts", "pictures.swift"), "-o", cls.tool], check=True)

    def setUp(self):
        self.folder = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.folder)
        picture(self.path("before.png"), 200, 150, 40)
        picture(self.path("after.png"), 200, 150, 52)

    def path(self, name):
        return os.path.join(self.folder, name)

    def run_tool(self, *arguments):
        return subprocess.run([self.tool, *arguments], capture_output=True, text=True)

    def size(self, name):
        with open(self.path(name), "rb") as file:
            return struct.unpack(">II", file.read(24)[16:24])

    def test_compare_counts_the_pixels_that_differ_and_names_the_rectangle_that_holds_them(self):
        differing = self.run_tool("compare", self.path("before.png"), self.path("after.png"))
        self.assertEqual(differing.returncode, 1)
        self.assertEqual(differing.stdout, "360 of 30000 pixels differ, all inside left 100, top 70, width 12, height 30\n")
        same = self.run_tool("compare", self.path("before.png"), self.path("before.png"))
        self.assertEqual((same.returncode, same.stdout), (0, "the same: all 30000 pixels are equal\n"))

    def test_join_puts_them_side_by_side_unchanged_with_the_gap_between(self):
        done = self.run_tool("join", self.path("both.png"), "--gap", "10", self.path("before.png"), self.path("after.png"))
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(self.size("both.png"), (410, 150))
        for name, left in (("before", 0), ("after", 210)):
            self.run_tool("cut", self.path("part.png"), str(left), "0", "200", "150", self.path("both.png"))
            self.assertEqual(self.run_tool("compare", self.path("part.png"), self.path(name + ".png")).returncode, 0, name)

    def test_labels_get_a_band_of_their_own_and_cover_no_picture(self):
        done = self.run_tool("join", self.path("both.png"), "--gap", "0", "--labels", "Before|After",
                             self.path("before.png"), self.path("after.png"))
        self.assertEqual(done.returncode, 0, done.stderr)
        width, height = self.size("both.png")
        self.assertEqual(width, 400)
        band = height - 150
        self.assertGreater(band, 20)
        self.run_tool("cut", self.path("part.png"), "200", str(band), "200", "150", self.path("both.png"))
        self.assertEqual(self.run_tool("compare", self.path("part.png"), self.path("after.png")).returncode, 0)

    def test_a_cut_past_the_edge_is_refused_and_says_the_pictures_size(self):
        refused = self.run_tool("cut", self.path("part.png"), "150", "0", "100", "50", self.path("before.png"))
        self.assertEqual(refused.returncode, 2)
        self.assertRegex(refused.stderr, re.escape("the picture is 200 x 150"))
        self.assertFalse(os.path.exists(self.path("part.png")))


if __name__ == "__main__":
    unittest.main()
