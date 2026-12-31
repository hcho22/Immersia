"""Scripts/setup-v2-services.sh: the wizard for v2's real services, run end to end against stand-ins.

No vendor is reached. Stand-ins for `npx` (Convex's and Cloudflare's CLIs), `curl` and `open` answer as the real
services would and keep what the wizard sends them, so the tests can prove the flow, that a run stopped anywhere
resumes at that stage, that a finished run skips every finished stage, and that no secret reaches the terminal, the
progress file or any file of the repository. The app's own ServerConfiguration check is compiled and run for real, by
the wizard's own command: the first run compiles it, and later runs with the same sources get that build (XCRUN).
"""
import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest

from support import ROOT

ACCOUNT_ID = "0123456789abcdef0123456789abcdef"
TEAM_ID = "QH9S83CX4Y"  # App/Immersia/project.yml's DEVELOPMENT_TEAM, which the wizard offers as the default
DEPLOYMENT = "quiet-otter-123"
# A publishable key Clerk's iOS SDK decodes: base64url of "clever-bat-12.clerk.accounts.dev$".
PUBLISHABLE_KEY = "pk_test_Y2xldmVyLWJhdC0xMi5jbGVyay5hY2NvdW50cy5kZXYk"
CLERK_SECRET = "sk_test_SENTINELclerksecret0001"
WEBHOOK_SECRET = "whsec_SENTINELwebhooksecret0002"
R2_ACCESS_KEY = "SENTINELr2accesskey000000000003"
R2_SECRET = "SENTINELr2secretaccesskey0000000000000000000000000004"
P8_BODY = "SENTINELp8privatekeybody0005"
P8_TEXT = "-----BEGIN PRIVATE KEY-----\n" + P8_BODY + "\n-----END PRIVATE KEY-----\n"
RELAY_SECRET = "SENTINELrelaysigningsecret0006"
SENTINELS = [CLERK_SECRET, WEBHOOK_SECRET, R2_ACCESS_KEY, R2_SECRET, P8_BODY, RELAY_SECRET]

# Stands in for `npx convex ...` and `npx --yes wrangler@4 ...`, keeping the deployment's environment and the Worker's
# secrets in files of its own, outside the tree under test.
NPX = "#!" + sys.executable + r'''
import json, os, re, sys
state, args = os.environ["STUB_STATE"], sys.argv[1:]
def path(name): return os.path.join(state, name)
def load(name):
    return json.load(open(path(name))) if os.path.exists(path(name)) else {}
def save(name, value): json.dump(value, open(path(name), "w"))
with open(path("calls"), "a") as calls:
    calls.write("npx " + " ".join(args) + "\n")
if args[:1] == ["convex"]:
    a = args[1:]
    if a[:2] == ["login", "status"]:
        sys.exit(0 if os.path.exists(path("convex-login")) else 1)
    elif a == ["login"]:
        open(path("convex-login"), "w").close()
    elif a[:2] == ["project", "create"]:
        pass
    elif a[:2] == ["deployment", "create"]:
        name = open(path("next-deployment")).read() if os.path.exists(path("next-deployment")) else "__DEPLOYMENT__"
        with open(".env.local", "w") as env:
            env.write("CONVEX_DEPLOYMENT=dev:" + name + " # team: t, project: immersia\n")
            env.write("CONVEX_URL=https://" + name + ".convex.cloud\n")
    elif a[:2] == ["env", "set"]:
        if os.path.basename(os.getcwd()) != "Backend":
            sys.exit("convex env set ran outside Backend")
        value = a[3] if len(a) > 3 else re.sub(r"\n$", "", sys.stdin.read())
        env = load("convex-env"); env[a[2]] = value; save("convex-env", env)
        print("Successfully set " + a[2])
    elif a[:2] == ["env", "list"]:
        if os.path.exists(path("env-list-fails")):
            sys.exit("Error: could not reach the deployment")
        print("\n".join(sorted(load("convex-env"))))
    elif a[:1] == ["dev"]:
        open(path("pushed"), "w").close()
    else:
        sys.exit("unexpected convex call: " + " ".join(a))
elif args[:2] == ["--yes", "wrangler@4"]:
    w = args[2:]
    if w == ["whoami"]:
        if os.path.exists(path("cloudflare-login")):
            print("| Account Name | Account ID |\n| Example | __ACCOUNT_ID__ |")
        else:
            print("You are not authenticated. Please run `wrangler login`.")
    elif w == ["login"]:
        open(path("cloudflare-login"), "w").close()
    elif w[:3] == ["r2", "bucket", "list"]:
        for name in load("buckets"):
            print("name:           " + name + "\ncreation_date:  2026-11-30T00:00:00.000Z")
    elif w[:3] == ["r2", "bucket", "create"]:
        buckets = load("buckets"); buckets[w[3]] = True; save("buckets", buckets)
    elif w == ["deploy"]:
        if os.environ.get("CLOUDFLARE_ACCOUNT_ID") != "__ACCOUNT_ID__":
            sys.exit("wrangler deploy without the account")
        with open("wrangler.jsonc") as config, open(path("deployed-wrangler.jsonc"), "w") as copy:
            copy.write(config.read())
    elif w[:2] == ["secret", "put"]:
        secrets = load("worker-secrets"); secrets[w[2]] = sys.stdin.read(); save("worker-secrets", secrets)
    else:
        sys.exit("unexpected wrangler call: " + " ".join(w))
else:
    sys.exit("unexpected npx call: " + " ".join(args))
'''.replace("__DEPLOYMENT__", DEPLOYMENT).replace("__ACCOUNT_ID__", ACCOUNT_ID)

# Stands in for curl: Convex's /api/query once the functions are pushed, and the join page's association file once the
# Worker is deployed with its secret.
CURL = "#!" + sys.executable + r'''
import json, os, re, sys
state, args = os.environ["STUB_STATE"], sys.argv[1:]
with open(os.path.join(state, "calls"), "a") as calls:
    calls.write("curl " + " ".join(args) + "\n")
url = [a for a in args if a.startswith("https://")][-1]
if url.endswith("/api/query"):
    request = json.loads(sys.stdin.read())
    if os.path.exists(os.path.join(state, "pushed")) and request["path"] == "accounts:me":
        print(json.dumps({"status": "success", "value": {"state": "signedOut"}}))
    else:
        print(json.dumps({"status": "error", "errorMessage": "Could not find public function"}))
elif url.endswith("/.well-known/apple-app-site-association"):
    deployed = os.path.join(state, "deployed-wrangler.jsonc")
    if not os.path.exists(deployed):
        sys.exit(6)
    team = re.search(r'"APPLE_TEAM_ID": "([A-Z0-9]+)"', open(deployed).read()).group(1)
    body = {"applinks": {"details": [{"appIDs": [team + ".app.immersiacamera.FilmJournal"], "components": [{"/": "/j/*"}]}]},
            "appclips": {"apps": [team + ".app.immersiacamera.FilmJournal.Clip"]}}
    with open(args[args.index("-o") + 1], "w") as out:
        json.dump(body, out)
    sys.stdout.write("200 application/json")
else:
    sys.exit("unexpected curl call: " + url)
'''

# Stands in for xcrun, which the wizard calls to compile the ServerConfiguration check, over a second for each run: the
# first call with these options and sources goes to the real xcrun, and a later one gets a copy of what that call built.
XCRUN = "#!" + sys.executable + r'''
import hashlib, os, shutil, subprocess, sys
args = sys.argv[1:]
output = args.index("-o") + 1
digest = hashlib.sha256("\0".join(args[:output]).encode())
for source in args[output + 1:]:
    with open(source, "rb") as file:
        digest.update(file.read())
kept = os.path.join(os.environ["KEPT_CHECKS"], digest.hexdigest())
if not os.path.exists(kept):
    compiled = subprocess.run(["__XCRUN__"] + args)
    if compiled.returncode != 0:
        sys.exit(compiled.returncode)
    shutil.copy(args[output], kept)
else:
    shutil.copy(kept, args[output])
'''.replace("__XCRUN__", shutil.which("xcrun") or "xcrun")

RECORDER = r'''#!/bin/sh
echo "$(basename "$0") $*" >> "$STUB_STATE/calls"
'''

# The files of the repository the wizard reads, copied into a fresh git repository for each test.
REPOSITORY_FILES = [
    ".gitignore",
    "Backend/.gitignore",
    "Backend/worker/wrangler.example.jsonc",
    "App/Immersia/project.yml",
    "App/Immersia/Config/ImmersiaV2.entitlements",
    "App/Immersia/Config/ImmersiaClip.entitlements",
    "App/Immersia/Config/ImmersiaV2WithClip.entitlements",
    "Packages/ImmersiaServer/Sources/ImmersiaServer/ServerConfiguration.swift",
    "Scripts/setup-v2-services.sh",
    "Scripts/CheckServerConfiguration.swift",
    "Scripts/migrate-setup-state.sh",
]


@unittest.skipUnless(shutil.which("xcrun") and shutil.which("node") and shutil.which("openssl"),
                     "needs Xcode's command line tools, Node and openssl")
class SetupV2ServicesTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.kept_checks = tempfile.mkdtemp()
        cls.addClassCleanup(shutil.rmtree, cls.kept_checks)

    def setUp(self):
        self.root = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.root)
        self.tree = os.path.join(self.root, "Immersia")
        for relative in REPOSITORY_FILES:
            target = os.path.join(self.tree, relative)
            os.makedirs(os.path.dirname(target), exist_ok=True)
            shutil.copy(os.path.join(ROOT, relative), target)
        # The backend's packages count as installed.
        convex = os.path.join(self.tree, "Backend", "node_modules", ".bin", "convex")
        os.makedirs(os.path.dirname(convex))
        self.install(convex, RECORDER)
        subprocess.run(["git", "init", "-q", self.tree], check=True)
        subprocess.run(["git", "-C", self.tree, "add", "-A"], check=True)
        subprocess.run(["git", "-C", self.tree, "-c", "user.name=t", "-c", "user.email=t@example.com", "commit", "-qm",
                        "tree"], check=True)
        self.state = os.path.join(self.root, "stub")
        self.tools = os.path.join(self.root, "tools")
        self.home = os.path.join(self.root, "home")
        for folder in (self.state, self.tools, self.home):
            os.makedirs(folder)
        for name, text in (("npx", NPX), ("curl", CURL), ("xcrun", XCRUN), ("open", RECORDER), ("npm", RECORDER)):
            self.install(os.path.join(self.tools, name), text)
        keys = os.path.join(self.root, "Apple Keys")
        os.makedirs(keys)
        self.p8 = os.path.join(keys, "AuthKey_ABCDE12345.p8")
        with open(self.p8, "w") as file:
            file.write(P8_TEXT)
        self.progress = os.path.join(self.home, ".local", "state", "immersia", "setup-v2-services.state")
        self.outputs = []  # every run's terminal output, searched for secrets

    def install(self, path, text):
        with open(path, "w") as file:
            file.write(text)
        os.chmod(path, os.stat(path).st_mode | stat.S_IEXEC)

    def run_wizard(self, answers, *arguments):
        environment = {name: value for name, value in os.environ.items()
                       if not name.startswith(("IMMERSIA_", "CONVEX_", "CLOUDFLARE_", "XDG_"))}
        environment.update(PATH=self.tools + os.pathsep + os.environ["PATH"], HOME=self.home, STUB_STATE=self.state,
                           KEPT_CHECKS=self.kept_checks)
        result = subprocess.run(["bash", os.path.join(self.tree, "Scripts", "setup-v2-services.sh"), *arguments],
                                input="".join(line + "\n" for line in answers), env=environment,
                                capture_output=True, text=True, timeout=300)
        self.outputs.append(result.stdout + result.stderr)
        return result

    def stub(self, name):
        if not os.path.exists(os.path.join(self.state, name)):
            return {}
        with open(os.path.join(self.state, name)) as file:
            return json.load(file)

    def calls(self):
        with open(os.path.join(self.state, "calls")) as file:
            return file.read().splitlines()

    # Every answer of a first run, in the order the wizard asks.
    BEFORE_CLERK_KEYS = [
        "",                                   # banner: ready
        "y",                                  # the App ID's capabilities
        "ABCDE12345",                         # APNs Key ID
        "",                                   # Team ID: the project's default
        None,                                 # the .p8 path, filled in by first_answers
        "group.org.example.immersia",          # the App Group
        "y",                                  # App Clip identifiers registered
        "", "",                               # Convex addresses: the defaults
        "y",                                  # the Clerk application
    ]
    FROM_CLERK_KEYS = [
        "pk_test_REPLACE_ME", PUBLISHABLE_KEY,  # one refused key first, then the real one
        "",                                   # the issuer: derived from the key
        CLERK_SECRET,
        WEBHOOK_SECRET,
        "",                                   # the Cloudflare account: the only one
        "y",                                  # R2 enabled
        R2_ACCESS_KEY, R2_SECRET,
        "join.example.org", "y", "help@example.org",
        "",                                   # pictures per album part: 20
        "",                                   # no support relay yet
    ]

    def first_answers(self):
        # The path as Terminal pastes a dropped file: spaces escaped, a trailing space.
        dropped = self.p8.replace(" ", "\\ ") + " "
        return [dropped if answer is None else answer for answer in self.BEFORE_CLERK_KEYS]

    def assert_no_secret_anywhere(self):
        written = [self.progress, os.path.join(self.tree, "App", "Immersia", "Config", "Server.local.xcconfig"),
                   os.path.join(self.tree, "Backend", "worker", "wrangler.jsonc")]
        texts = list(self.outputs)
        for top, _, files in os.walk(self.tree):
            if ".git" in top.split(os.sep):
                continue
            for name in files:
                with open(os.path.join(top, name), errors="replace") as file:
                    texts.append(file.read())
        for path in written:
            if os.path.exists(path):
                with open(path) as file:
                    texts.append(file.read())
        env = self.stub("convex-env")
        generated = [env[name] for name in ("JOIN_CODE_SECRET", "WEB_GATEWAY_SECRET") if name in env]
        for secret in SENTINELS + generated:
            for text in texts:
                self.assertNotIn(secret, text, "a secret reached the terminal or a file")
        # Nothing the wizard wrote inside the repository is tracked or trackable.
        status = subprocess.run(["git", "-C", self.tree, "status", "--porcelain", "--untracked-files=all"],
                                capture_output=True, text=True, check=True).stdout
        self.assertEqual(status, "", "the wizard left a file git would track")

    def test_a_run_stopped_midway_resumes_and_a_finished_run_skips_every_stage(self):
        # The first run stops at the publishable key (no answer comes), after five stages are done.
        stopped = self.run_wizard(self.first_answers())
        self.assertEqual(stopped.returncode, 1, stopped.stdout + stopped.stderr)
        self.assertIn("No usable answer after three tries", stopped.stderr)
        listing = self.run_wizard([], "--list").stdout
        for done in ("apple-capabilities", "apns-key", "app-clip", "convex", "clerk-app"):
            self.assertIn("✓ " + done, listing)
        self.assertNotIn("✓ clerk-keys", listing)
        self.assertNotIn("CLERK_SECRET_KEY", self.stub("convex-env"))
        calls_before = len(self.calls())

        # The second run skips the five and finishes everything else.
        resumed = self.run_wizard([""] + self.FROM_CLERK_KEYS)
        self.assertEqual(resumed.returncode, 0, resumed.stdout + resumed.stderr)
        for skipped in ("Convex: the project and its deployment", "Apple: the push key"):
            self.assertIn(skipped + ": done on an earlier run", resumed.stdout)
        new_calls = self.calls()[calls_before:]
        self.assertFalse([call for call in new_calls if "project create" in call or "deployment create" in call])
        self.assertIn("The app's own rule refuses that key", resumed.stdout)
        self.assertIn("Setup complete", resumed.stdout)
        self.assertIn("Host a Group Film", resumed.stdout)
        self.assertIn("Step 10, the Roll Packs", resumed.stdout)

        env = self.stub("convex-env")
        self.assertEqual(env["CLERK_SECRET_KEY"], CLERK_SECRET)
        self.assertEqual(env["CLERK_WEBHOOK_SECRET"], WEBHOOK_SECRET)
        self.assertEqual(env["CLERK_JWT_ISSUER_DOMAIN"], "https://clever-bat-12.clerk.accounts.dev")
        self.assertEqual(env["R2_ACCESS_KEY_ID"], R2_ACCESS_KEY)
        self.assertEqual(env["R2_SECRET_ACCESS_KEY"], R2_SECRET)
        self.assertEqual(env["R2_ENDPOINT"], "https://" + ACCOUNT_ID + ".r2.cloudflarestorage.com")
        self.assertEqual((env["R2_BUCKET"], env["R2_REGION"]), ("immersia-pictures", "auto"))
        self.assertEqual(env["APNS_PRIVATE_KEY"], P8_TEXT.rstrip("\n"))
        self.assertEqual((env["APNS_KEY_ID"], env["APNS_TEAM_ID"], env["APNS_TOPIC"]),
                         ("ABCDE12345", TEAM_ID, "app.immersiacamera.FilmJournal"))
        self.assertGreaterEqual(len(env["JOIN_CODE_SECRET"]), 64)
        self.assertEqual(self.stub("worker-secrets")["WEB_GATEWAY_SECRET"], env["WEB_GATEWAY_SECRET"])
        self.assertNotIn("SUPPORT_REPORT_WEBHOOK_URL", env)
        self.assertTrue(self.stub("buckets")["immersia-pictures"])

        with open(os.path.join(self.tree, "App", "Immersia", "Config", "Server.local.xcconfig")) as file:
            xcconfig = file.read()
        for line in ("IMMERSIA_CONVEX_URL = https:/$()/" + DEPLOYMENT + ".convex.cloud",
                     "IMMERSIA_CLERK_PUBLISHABLE_KEY = " + PUBLISHABLE_KEY,
                     "IMMERSIA_JOIN_HOST = join.example.org", "IMMERSIA_SUPPORT_ADDRESS = help@example.org",
                     "IMMERSIA_V2_ENTITLEMENTS = Config/ImmersiaV2.entitlements",
                     "IMMERSIA_APP_GROUP = group.org.example.immersia",
                     "IMMERSIA_CLIP_ENTITLEMENTS = Config/ImmersiaClip.entitlements",
                     "IMMERSIA_V2_WITH_CLIP_ENTITLEMENTS = Config/ImmersiaV2WithClip.entitlements"):
            self.assertIn(line + "\n", xcconfig)
        with open(os.path.join(self.state, "deployed-wrangler.jsonc")) as file:
            worker = file.read()
        for pair in ('"pattern": "join.example.org"', '"CONVEX_SITE_URL": "https://' + DEPLOYMENT + '.convex.site"',
                     '"APPLE_TEAM_ID": "' + TEAM_ID + '"', '"SUPPORT_ADDRESS": "help@example.org"',
                     '"ALBUM_PART_PICTURES": "20"', '"APP_STORE_ID": ""'):
            self.assertIn(pair, worker)
        for check in ("answers accounts:me", "all 14 values", "sets all eight keys", "ServerConfiguration accepts it",
                      "names the app and the App Clip"):
            self.assertIn(check, resumed.stdout)

        # A third run asks only the optional relay again and runs the check; nothing is created or set again.
        calls_before = len(self.calls())
        again = self.run_wizard(["", ""])
        self.assertEqual(again.returncode, 0, again.stdout + again.stderr)
        self.assertEqual(again.stdout.count(": done on an earlier run"), 14)
        new_calls = self.calls()[calls_before:]
        self.assertEqual([call for call in new_calls if " env set " in call or "create" in call or "deploy" in call
                          or "secret put" in call or call.startswith("npx convex dev")], [])
        self.assertEqual(self.stub("convex-env")["JOIN_CODE_SECRET"], env["JOIN_CODE_SECRET"])
        self.assert_no_secret_anywhere()

    def earlier_progress(self):
        earlier = os.path.join(self.home, ".local", "state", "immerse", "setup-v2-services.state")
        os.makedirs(os.path.dirname(earlier))
        with open(earlier, "w") as file:
            file.write("DONE_apple-capabilities=1\nAPNS_KEY_ID=ABCDE12345\nAPNS_TEAM_ID=" + TEAM_ID + "\nDONE_apns-key=1\n"
                       "IMMERSE_APP_GROUP=group.com.immerse.FilmJournal\nDONE_app-clip=1\n"
                       "IMMERSE_CONVEX_URL=https://quiet-otter-123.convex.cloud\nDONE_convex=1\nDONE_clerk-app=1\n"
                       "R2_ACCOUNT_ID=" + ACCOUNT_ID + "\nDONE_preflight=1\nDONE_cloudflare-r2=1\nDONE_r2-token=1\n"
                       "IMMERSE_JOIN_HOST=join.example.com\n")
        return earlier

    def test_progress_under_the_earlier_name_moves_and_only_the_changed_stages_run_again(self):
        earlier = self.earlier_progress()
        # The banner's answer comes after the rename's; the run then stops at the first stage that runs again.
        result = self.run_wizard(["y", ""])
        self.assertFalse(os.path.exists(earlier), result.stdout + result.stderr)
        self.assertTrue(os.path.exists(earlier + ".moved"))
        with open(self.progress) as file:
            lines = file.read().splitlines()
        for kept in ("APNS_KEY_ID=ABCDE12345", "DONE_apns-key=1", "DONE_convex=1", "DONE_clerk-app=1", "DONE_preflight=1",
                     "IMMERSIA_CONVEX_URL=https://quiet-otter-123.convex.cloud", "R2_ACCOUNT_ID=" + ACCOUNT_ID):
            self.assertIn(kept, lines)
        for dropped in ("DONE_apple-capabilities", "DONE_app-clip", "DONE_cloudflare-r2", "DONE_r2-token",
                        "IMMERSIA_APP_GROUP", "IMMERSIA_JOIN_HOST", "IMMERSE_"):
            self.assertFalse([line for line in lines if line.startswith(dropped)], dropped)
        self.assertEqual(stat.S_IMODE(os.stat(self.progress).st_mode), 0o600)
        self.assertIn("app.immersiacamera.FilmJournal", result.stdout)

    def test_progress_under_the_earlier_name_stays_until_the_renames_are_confirmed(self):
        earlier = self.earlier_progress()
        self.run_wizard(["n"])
        self.assertTrue(os.path.exists(earlier))
        self.assertFalse(os.path.exists(self.progress))

    def test_the_support_relay_is_set_on_a_later_run_and_a_redone_stage_never_changes_the_join_code_secret(self):
        finished = self.run_wizard(self.first_answers() + self.FROM_CLERK_KEYS)
        self.assertEqual(finished.returncode, 0, finished.stdout + finished.stderr)
        join_code_secret = self.stub("convex-env")["JOIN_CODE_SECRET"]

        relay = self.run_wizard(["", "https://relay.example.org/reports", RELAY_SECRET], "--redo", "convex-env")
        self.assertEqual(relay.returncode, 0, relay.stdout + relay.stderr)
        env = self.stub("convex-env")
        self.assertEqual(env["SUPPORT_REPORT_WEBHOOK_URL"], "https://relay.example.org/reports")
        self.assertEqual(env["SUPPORT_REPORT_WEBHOOK_SECRET"], RELAY_SECRET)
        self.assertEqual(env["JOIN_CODE_SECRET"], join_code_secret, "JOIN_CODE_SECRET must never change")
        self.assertIn("JOIN_CODE_SECRET is already set", relay.stdout)
        self.assertNotIn("No support relay yet", relay.stdout)
        self.assertIn("✓ support-relay", self.run_wizard([], "--list").stdout)
        self.assert_no_secret_anywhere()

    def test_a_failed_environment_listing_stops_the_stage_and_never_replaces_the_join_code_secret(self):
        finished = self.run_wizard(self.first_answers() + self.FROM_CLERK_KEYS)
        self.assertEqual(finished.returncode, 0, finished.stdout + finished.stderr)
        join_code_secret = self.stub("convex-env")["JOIN_CODE_SECRET"]
        open(os.path.join(self.state, "env-list-fails"), "w").close()

        checked = self.run_wizard(["", ""])
        self.assertEqual(checked.returncode, 1, checked.stdout + checked.stderr)
        self.assertIn("Convex did not list the deployment's environment", checked.stdout)
        self.assertNotIn("lacks", checked.stdout)

        stopped = self.run_wizard(["", ""], "--redo", "convex-env")
        self.assertEqual(stopped.returncode, 1, stopped.stdout + stopped.stderr)
        self.assertIn("Convex did not list the deployment's environment", stopped.stderr)
        self.assertEqual(self.stub("convex-env")["JOIN_CODE_SECRET"], join_code_secret,
                         "JOIN_CODE_SECRET must never change")
        self.assertNotIn("✓ convex-env", self.run_wizard([], "--list").stdout)
        self.assert_no_secret_anywhere()

    def test_a_redone_convex_stage_offers_the_newly_selected_deployment_not_the_saved_one(self):
        finished = self.run_wizard(self.first_answers() + self.FROM_CLERK_KEYS)
        self.assertEqual(finished.returncode, 0, finished.stdout + finished.stderr)
        with open(os.path.join(self.state, "next-deployment"), "w") as file:
            file.write("brave-heron-456")

        redone = self.run_wizard(["", "n", "", "", ""], "--redo", "convex")
        self.assertIn("[Enter for https://brave-heron-456.convex.cloud]", redone.stdout)
        self.assertIn("[Enter for https://brave-heron-456.convex.site]", redone.stdout)
        with open(self.progress) as file:
            progress = file.read().splitlines()
        self.assertIn("IMMERSIA_CONVEX_URL=https://brave-heron-456.convex.cloud", progress)
        self.assertIn("CONVEX_SITE_URL=https://brave-heron-456.convex.site", progress)

    def test_the_check_names_what_is_missing_and_keeps_the_stages(self):
        finished = self.run_wizard(self.first_answers() + self.FROM_CLERK_KEYS)
        self.assertEqual(finished.returncode, 0, finished.stdout + finished.stderr)
        os.remove(os.path.join(self.state, "deployed-wrangler.jsonc"))
        os.remove(os.path.join(self.state, "pushed"))
        broken = self.run_wizard(["", ""])
        self.assertEqual(broken.returncode, 1)
        self.assertIn("did not answer accounts:me", broken.stdout)
        self.assertIn("apple-app-site-association did not serve", broken.stdout)
        self.assertIn("Not ready yet", broken.stderr)
        self.assertIn("✓ push", self.run_wizard([], "--list").stdout)

    def test_nothing_is_set_or_pushed_without_a_selected_cloud_deployment(self):
        finished = self.run_wizard(self.first_answers() + self.FROM_CLERK_KEYS)
        self.assertEqual(finished.returncode, 0, finished.stdout + finished.stderr)
        # What Convex's CLI writes when it makes a local deployment by itself.
        with open(os.path.join(self.tree, "Backend", ".env.local"), "w") as file:
            file.write("CONVEX_DEPLOYMENT=anonymous:anonymous-Backend\nCONVEX_URL=http://127.0.0.1:3210\n")
        calls_before = len(self.calls())
        refused = self.run_wizard(["", ""], "--redo", "push")
        self.assertEqual(refused.returncode, 1)
        self.assertIn("selects no Convex cloud deployment (anonymous:anonymous-Backend)", refused.stderr)
        self.assertEqual([call for call in self.calls()[calls_before:] if call.startswith("npx convex dev")], [])


if __name__ == "__main__":
    unittest.main()
