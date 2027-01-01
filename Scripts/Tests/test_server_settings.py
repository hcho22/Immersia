"""App/Immersia/Config/check-server-settings.sh: a Release build never takes the development services, and an upload is
never built with no server.

The public release runs on services of its own, apart from the beta's (Backend/SETUP.md, step 11). The check runs as
Xcode runs it: the build's settings in its environment, beside the Mac's own Server.local.xcconfig.
"""
import os
import pathlib
import shutil
import subprocess
import tempfile
import unittest

from support import ROOT

DEVELOPMENT = """// The beta's, as Scripts/setup-v2-services.sh writes them.
IMMERSIA_CONVEX_URL = https:/$()/happy-otter-123.convex.cloud
IMMERSIA_CLERK_PUBLISHABLE_KEY = pk_test_aGFwcHktb3R0ZXIuY2xlcmsuYWNjb3VudHMuZGV2JA
IMMERSIA_JOIN_HOST = join.example.com
"""
PUBLIC = {
    "IMMERSIA_CONVEX_URL": "https://calm-heron-456.convex.cloud",
    "IMMERSIA_CLERK_PUBLISHABLE_KEY": "pk_live_Y2xlcmsuZXhhbXBsZS5jb20k",
    "IMMERSIA_JOIN_HOST": "go.example.com",
    "IMMERSIA_SUPPORT_ADDRESS": "support@example.com",
    "IMMERSIA_APP_GROUP": "group.com.example.immersia",
    "IMMERSIA_V2_ENTITLEMENTS": "Config/ImmersiaV2.entitlements",
    "IMMERSIA_CLIP_ENTITLEMENTS": "Config/ImmersiaClip.entitlements",
    "IMMERSIA_V2_WITH_CLIP_ENTITLEMENTS": "Config/ImmersiaV2WithClip.entitlements",
}
ARCHIVE = {"ACTION": "install", "CODE_SIGNING_ALLOWED": "YES"}


class ServerSettingsTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.config = pathlib.Path(self.directory.name)
        shutil.copy(pathlib.Path(ROOT) / "App/Immersia/Config/check-server-settings.sh", self.config)
        (self.config / "Server.local.xcconfig").write_text(DEVELOPMENT)

    def tearDown(self):
        self.directory.cleanup()

    def check(self, settings, configuration="Release", **more):
        return subprocess.run(["sh", str(self.config / "check-server-settings.sh")], capture_output=True, text=True,
                              env={"PATH": os.environ["PATH"], "CONFIGURATION": configuration, "ACTION": "build", **settings, **more})

    def assertRefused(self, result, needle):
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("error: ", result.stdout)
        self.assertIn(needle, result.stdout)

    def test_a_release_build_takes_the_public_services_and_no_development_one(self):
        self.assertEqual(self.check(PUBLIC, **ARCHIVE).returncode, 0)
        for key, value in {
            "IMMERSIA_CLERK_PUBLISHABLE_KEY": "pk_test_aGFwcHktb3R0ZXIuY2xlcmsuYWNjb3VudHMuZGV2JA",
            "IMMERSIA_CONVEX_URL": "https://happy-otter-123.convex.cloud",
            "IMMERSIA_JOIN_HOST": "join.example.com",
        }.items():
            with self.subTest(key):
                self.assertRefused(self.check({**PUBLIC, key: value}), "Clerk key" if "CLERK" in key else key)
                self.assertEqual(self.check({**PUBLIC, key: value}, configuration="Debug").returncode, 0)

    def test_a_signed_archive_with_a_value_missing_is_refused_and_a_build_from_the_repository_alone_is_not(self):
        self.assertRefused(self.check({}, **ARCHIVE), "IMMERSIA_CONVEX_URL")
        self.assertRefused(self.check({**PUBLIC, "IMMERSIA_CLIP_ENTITLEMENTS": ""}, **ARCHIVE), "IMMERSIA_CLIP_ENTITLEMENTS")
        self.assertEqual(self.check({}).returncode, 0)
        self.assertEqual(self.check({}, ACTION="install", CODE_SIGNING_ALLOWED="NO").returncode, 0)

    def test_a_key_of_the_earlier_product_name_is_refused_in_every_build(self):
        for configuration in ("Debug", "Release"):
            self.assertRefused(self.check({"IMMERSE_CONVEX_URL": "https://happy-otter-123.convex.cloud"}, configuration=configuration),
                               "IMMERSE_CONVEX_URL")


if __name__ == "__main__":
    unittest.main()
