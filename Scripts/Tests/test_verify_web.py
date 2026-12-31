"""Scripts/verify-web.sh: the product site names no maker or film, shows no price and asks nothing of another site.

The rules are the landing page plan's (no maker or film names, no price, no analytics, cookies or third-party
requests, no download link without an App Store page behind it); each test plants one fault in a copy of the real site.
"""
import pathlib
import re
import shutil
import subprocess
import tempfile
import unittest

from support import ROOT


class VerifyWebTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.root = pathlib.Path(self.directory.name)
        (self.root / "Scripts").mkdir()
        shutil.copy(pathlib.Path(ROOT) / "Scripts/verify-web.sh", self.root / "Scripts")
        shutil.copytree(pathlib.Path(ROOT) / "Web", self.root / "Web", ignore=shutil.ignore_patterns("wrangler.jsonc", ".wrangler", "dist"))
        subprocess.run(["git", "init", "-q"], cwd=self.root, check=True)

    def tearDown(self):
        self.directory.cleanup()

    def run_check(self, *arguments):
        return subprocess.run(["sh", "Scripts/verify-web.sh", *arguments], cwd=self.root, capture_output=True, text=True)

    def edit(self, path, old, new):
        file = self.root / path
        text = file.read_text()
        self.assertIn(old, text, f"{path} no longer holds the text this test plants its fault beside")
        file.write_text(text.replace(old, new, 1))

    def assertFails(self, needle, *arguments):
        result = self.run_check(*arguments)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn(needle, result.stderr)
        return result

    def test_the_site_as_built_passes(self):
        result = self.run_check()
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_a_maker_or_film_name_fails_and_is_shown(self):
        for name in ("Kodak", "portra", "Tri-X", "Bolex", "Hasselblad", "Polaroid"):
            with self.subTest(name):
                self.edit("Web/public/index.html", "Visible grain", f"{name} grain")
                result = self.assertFails("names a maker or a film")
                self.assertIn("Web/public/index.html:", result.stderr)
                self.edit("Web/public/index.html", f"{name} grain", "Visible grain")

    def test_a_price_fails(self):
        for price in ("$4.99", "4,99 EUR", "per month"):
            with self.subTest(price):
                self.edit("Web/public/index.html", "Your first Film is free", f"Then {price}. Your first Film is free")
                self.assertFails("shows a price")
                self.edit("Web/public/index.html", f"Then {price}. Your first Film is free", "Your first Film is free")

    def test_anything_loaded_from_another_address_fails(self):
        plants = [
            ("Web/public/index.html", '<link rel="stylesheet" href="/styles.css">',
             '<link rel="stylesheet" href="https://fonts.example.com/css">'),
            ("Web/public/index.html", '<script src="/main.js" defer></script>', '<script src="//cdn.example.com/a.js"></script>'),
            ("Web/public/index.html", 'src="/pictures/app-icon.webp"', 'src="https://example.com/icon.webp"'),
            ("Web/public/styles.css", 'url("/pictures/introduction-scene.webp")', 'url("https://example.com/scene.webp")'),
            ("Web/public/styles.css", "*, *::before", "@import 'other.css';\n*, *::before"),
        ]
        for path, old, new in plants:
            with self.subTest(new):
                self.edit(path, old, new)
                self.assertFails("loads something from another address")
                self.edit(path, new, old)

    def test_a_link_the_reader_follows_is_not_a_request(self):
        self.edit("Web/public/index.html", 'href="#cameras">See', 'href="https://apps.apple.com/app/id1">See')
        self.assertEqual(self.run_check().returncode, 0)

    def test_script_that_sends_or_stores_fails(self):
        for code in ("document.cookie = 'a=1';", "fetch('/x');", "navigator.sendBeacon('/x');", "localStorage.setItem('a', 1);"):
            with self.subTest(code):
                self.edit("Web/public/main.js", "(() => {", f"(() => {{ {code}")
                self.assertFails("sends or stores something")
                self.edit("Web/public/main.js", f"(() => {{ {code}", "(() => {")

    def test_the_content_security_policy_must_keep_the_page_to_its_own_files(self):
        self.edit("Web/public/_headers", "img-src 'self'", "img-src 'self' https://example.com")
        self.assertFails("lets the page load from another address")
        self.edit("Web/public/_headers", "img-src 'self' https://example.com", "img-src 'self'")
        self.edit("Web/public/_headers", "default-src 'none';", "default-src 'self';")
        self.assertFails("must send a Content-Security-Policy")

    # Found on the first deploy, 2026-12-23: Cloudflare added its Web Analytics script to the page, which promises none.
    def test_the_page_must_tell_cloudflare_to_add_no_script(self):
        self.edit("Web/public/_headers", ", no-transform", "")
        self.assertFails("so Cloudflare adds no analytics script")
        self.edit("Web/public/_headers", "immutable", "immutable, no-transform")
        self.assertFails("so Cloudflare adds no analytics script")

    # Found on the live site, 2026-12-26: a first visit sent 1.0 MB, half of it pictures nobody had scrolled to, and the
    # style and the script uncompressed (Evidence/NativeApp/site-first-visit-142.md).
    def test_a_picture_below_the_first_screen_must_wait_for_the_reader(self):
        page = self.root / "Web/public/index.html"
        built = page.read_text()
        waiting = [match.start() for match in re.finditer(r'<img loading="lazy" ', built)]
        self.assertTrue(waiting)
        for start in waiting:
            with self.subTest(built[start:start + 90]):
                page.write_text(built[:start] + built[start:].replace('loading="lazy" ', "", 1))
                self.assertFails('needs loading="lazy"')

    # Found while measuring it, 2026-12-26: with this picture lazy too, a return visit in Safari's engine sent it again.
    def test_the_picture_the_story_also_shows_must_load_at_once(self):
        page = self.root / "Web/public/index.html"
        built = page.read_text()
        pictures = [match.start() for match in re.finditer(r'<img [^>]*introduction-16mm-color\.', built)]
        self.assertTrue(pictures)
        for start in pictures:
            with self.subTest(built[start:start + 90]):
                page.write_text(built[:start] + built[start:].replace("<img ", '<img loading="lazy" ', 1))
                self.assertFails("all but the 16mm's in color, which must not have it")

    def test_cloudflare_must_be_free_to_compress_the_style_and_the_script(self):
        headers = self.root / "Web/public/_headers"
        built = headers.read_text()
        for file in ("/styles.css", "/main.js"):
            rule = f"\n{file}\n  ! Cache-Control\n  Cache-Control: public, max-age=0, must-revalidate\n"
            self.assertIn(rule, built)
            for fault in ("", rule.replace("  ! Cache-Control\n", ""), rule.replace("revalidate", "revalidate, no-transform")):
                with self.subTest(file=file, rule=fault):
                    headers.write_text(built.replace(rule, fault))
                    self.assertFails(f"must remove Cache-Control for {file} and set it again without no-transform")

    def test_inline_style_fails_because_the_policy_blocks_it(self):
        self.edit("Web/public/index.html", '<h1>', '<h1 style="color: red">')
        self.assertFails("inline script, style or handlers")

    def test_a_style_element_fails_because_the_policy_blocks_it(self):
        self.edit("Web/public/index.html", '<h1>', '<style>\nh1 { color: red; }\n</style>\n<h1>')
        self.assertFails("inline script, style or handlers")

    def test_an_inline_script_fails_because_the_policy_blocks_it(self):
        self.edit("Web/public/index.html", '<h1>', '<script>\n  document.title = "x";\n</script>\n<h1>')
        self.assertFails("inline script, style or handlers")

    # The captain, 2026-12-23: publish before the App Store page exists, with the download links saying
    # "Coming soon to the App Store". No reader may meet a link to an App Store page that is not there.
    SOON = '<span class="main soon">Coming soon to the App Store</span>'
    LINK = '<a class="main press" href="/app">Get it on the App Store</a>'

    def link_every_download(self):
        page = self.root / "Web/public/index.html"
        text, count = re.subn(r'<span class="(\w+) soon">Coming soon to the App Store</span>', r'<a class="\1" href="/app">Get the app</a>',
                              page.read_text())
        self.assertEqual(count, 3)
        page.write_text(text)

    def test_the_site_as_built_can_be_deployed(self):
        result = self.run_check("--deploy")
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_a_deploy_refuses_one_link_beside_the_coming_soon_words(self):
        self.edit("Web/public/index.html", self.SOON, self.LINK)
        self.assertFails("both links to the App Store and says it is coming soon", "--deploy")

    def test_a_deploy_refuses_download_links_with_no_app_store_page(self):
        self.link_every_download()
        redirects = self.root / "Web/public/_redirects"
        self.assertFails("must send /app to the app's App Store page", "--deploy")
        for target in ("https://apps.apple.com/app/idAPP_STORE_ID", "https://example.com/app"):
            with self.subTest(target):
                redirects.write_text(f"/app {target} 302\n")
                self.assertFails("must send /app to the app's App Store page", "--deploy")
        redirects.write_text("/app https://apps.apple.com/app/id1234567890 302\n")
        result = self.run_check("--deploy")
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_a_deploy_refuses_an_app_store_redirect_while_coming_soon(self):
        (self.root / "Web/public/_redirects").write_text("/app https://apps.apple.com/app/idAPP_STORE_ID 302\n")
        self.assertFails("sends readers to an App Store page while the site says it is coming soon", "--deploy")

    def test_a_deploy_refuses_a_page_with_neither_link_nor_words(self):
        page = self.root / "Web/public/index.html"
        page.write_text(page.read_text().replace("Coming soon to the App Store", "Immersia"))
        self.assertFails("neither links to the App Store nor says", "--deploy")

    # The support page, privacy policy and terms need a contact that works, and the address stays out of the repository.
    def build(self, address):
        shutil.copy(pathlib.Path(ROOT) / "Scripts/build-web.sh", self.root / "Scripts")
        config = self.root / "App/Immersia/Config/Server.local.xcconfig"
        config.parent.mkdir(parents=True, exist_ok=True)
        config.write_text(f"IMMERSIA_JOIN_HOST = join.immersia.test\nIMMERSIA_SUPPORT_ADDRESS = {address}\n")
        return subprocess.run(["sh", "Scripts/build-web.sh"], cwd=self.root, capture_output=True, text=True)

    def test_the_built_site_gives_the_support_address_on_every_page_that_names_it(self):
        result = self.build("help@immersia.test")
        self.assertEqual(result.returncode, 0, result.stderr)
        for page in ("support", "privacy", "terms"):
            text = (self.root / f"Web/dist/{page}.html").read_text()
            self.assertIn('<a href="mailto:help@immersia.test">help@immersia.test</a>', text)
            self.assertNotIn("{{", text)

    def test_the_site_is_not_built_without_a_real_support_address(self):
        for address in ("", "support@example.com", "not an address"):
            with self.subTest(address):
                result = self.build(address)
                self.assertEqual(result.returncode, 1, result.stdout)
                self.assertFalse((self.root / "Web/dist").exists())


if __name__ == "__main__":
    unittest.main()
