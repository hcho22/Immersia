"""Scripts/validate-local.sh: what each part runs, and that the six parts together run what the whole does."""
import os
import re
import shutil
import sys
import unittest
from unittest import mock

from support import RECORDER, Sandbox, fixture

SIMULATORS = {"IMMERSIA_WORKFLOW_SIMULATOR_UDID": "HARNESS-SIM", "IMMERSIA_SIMULATOR_UDID": "APP-SIM",
              "IMMERSIA_STOREKIT_SIMULATOR_UDID": "BILLING-SIM"}
APP = "-quiet -project App/Immersia/Immersia.xcodeproj -scheme Immersia"
ALLOWANCE = "-test-timeouts-enabled YES -maximum-test-execution-time-allowance 180 CODE_SIGNING_ALLOWED=NO"
SCREEN_PRODUCTS = APP + " -derivedDataPath DerivedData/ValidationSimulator"
ON_THE_APP_SIMULATOR = " -destination platform=iOS Simulator,id=APP-SIM"
SCREEN = SCREEN_PRODUCTS + ON_THE_APP_SIMULATOR

# The documents part runs on Linux on CI, so it names no Xcode and no Swift.
DOCUMENTS = [
    "verify-requirement-map.sh",
    "verify-product-name.sh",
    "verify-web.sh",
    "python3 -B -m unittest discover -s Scripts/Tests -p test_verify_web.py",
    "verify-document-package.sh",
]
# The captain, 2026-12-24: use less compute. One build folder for all, optimized, with the assertions kept.
PACKAGE_BUILD = " --scratch-path DerivedData/Packages -Xswiftc -O -Xswiftc -assert-config -Xswiftc Debug"
MAC = [
    "python3 -B -m unittest discover -s Scripts/Tests",
    "verify-validation-parts.sh",
    "swift test --package-path Packages/FilmDomain" + PACKAGE_BUILD,
    "swift test --package-path Packages/MediaCatalog" + PACKAGE_BUILD,
    "swift test --package-path Packages/RenderFixtures" + PACKAGE_BUILD,
    "swift test --package-path Packages/RenderCore" + PACKAGE_BUILD,
    "swift test --package-path Packages/FilmPersistence" + PACKAGE_BUILD,
    "swift test --package-path Packages/NativeAdapters" + PACKAGE_BUILD,
    "swift test --package-path Packages/EntitlementCore" + PACKAGE_BUILD,
    "swift test --package-path Packages/FilmRuntime" + PACKAGE_BUILD,
    "swift test --package-path Packages/ImmersiaServer" + PACKAGE_BUILD,
    "swift test --package-path Probes/TrialCommitStudy" + PACKAGE_BUILD,
    "swift test --package-path Probes/DevelopmentProcessExit" + PACKAGE_BUILD,
    "swift build --package-path Probes/AssetReviewGenerator" + PACKAGE_BUILD,
    "npm ci --prefix Backend --no-audit --no-fund",
    "npm run --prefix Backend typecheck",
    "npm test --prefix Backend",
    "npm run --prefix Backend test:local-backend",
]
# The app's builds for simulators and devices, in the app part with the hosted tests (BILLING), which build on the
# simulator build's DerivedData.
SIMULATOR_BUILD = [
    "xcodebuild " + APP + " -destination generic/platform=iOS Simulator -derivedDataPath DerivedData/ValidationSimulator"
    " ARCHS=arm64 CODE_SIGNING_ALLOWED=NO build",
]
DEVICE_BUILD = [
    "xcodebuild " + APP + " -destination generic/platform=iOS -derivedDataPath DerivedData/ValidationDevice"
    " CODE_SIGNING_ALLOWED=NO build",
]
# The Release builds run once the billing simulator's tests are over and it is shut down.
RELEASE = ["verify-release-excludes-testing-unlock.sh"]
BUILD = " -destination generic/platform=iOS Simulator ARCHS=arm64 CODE_SIGNING_ALLOWED=NO build-for-testing"
HARNESS_PRODUCTS = (
    "xcodebuild -quiet -project Probes/PopulatedJournalHarness/PopulatedJournalHarness.xcodeproj"
    " -scheme PopulatedJournalHarness -derivedDataPath DerivedData/PopulatedJournalHarness")
HARNESS = [
    "quiet-simulator.sh HARNESS-SIM",
    HARNESS_PRODUCTS + BUILD,
    HARNESS_PRODUCTS + " -destination platform=iOS Simulator,id=HARNESS-SIM"
    " -resultBundlePath DerivedData/Populated-<time>.xcresult " + ALLOWANCE + " test-without-building",
]
PIN_APP = ["quiet-simulator.sh APP-SIM"]
RENDER_PRODUCTS = "xcodebuild -quiet -scheme RenderCore -derivedDataPath ../../DerivedData/RenderCoreSimulator"
RENDER = PIN_APP + [
    RENDER_PRODUCTS + BUILD,
    RENDER_PRODUCTS + ON_THE_APP_SIMULATOR
    + " -resultBundlePath ../../DerivedData/RenderCore-<time>.xcresult -skip-testing:RenderCoreTests/LegacyLookTests"
    " -test-timeouts-enabled YES -maximum-test-execution-time-allowance 300 CODE_SIGNING_ALLOWED=NO test-without-building",
]
SCREEN_BUILD = PIN_APP + ["xcodebuild " + SCREEN_PRODUCTS + BUILD]


def light(selection, action="test"):
    return ["xcodebuild " + SCREEN + " -resultBundlePath DerivedData/Validation-<time>.xcresult " + selection + " "
            + ALLOWANCE + " " + action]


EVERY_SCREEN_SUITE = "-only-testing:ImmersiaUITests"
TEXT_SIZES = "-only-testing:ImmersiaUITests/ContentSizeTests"
OTHER_SUITES = "-only-testing:ImmersiaUITests -skip-testing:ImmersiaUITests/ContentSizeTests"
DARK = [
    "xcodebuild " + SCREEN + " -resultBundlePath DerivedData/ValidationDark-<time>.xcresult"
    " -only-testing:ImmersiaUITests/JournalFlowTests -only-testing:ImmersiaUITests/MovieCapacityUITests"
    " -only-testing:ImmersiaUITests/FilmStockUITests -only-testing:ImmersiaUITests/LowStorageUITests"
    " -only-testing:ImmersiaUITests/HostingUITests "
    + ALLOWANCE + " test-without-building",
]
# The billing simulator boots before the app's builds, so its first-boot work is over when its tests run after them.
BOOT_BILLING = ["quiet-simulator.sh BILLING-SIM"]
BILLING = [
    "xcodebuild " + APP + " -destination platform=iOS Simulator,id=BILLING-SIM"
    " -derivedDataPath DerivedData/ValidationSimulator -resultBundlePath DerivedData/StoreKit-<time>.xcresult"
    " -only-testing:ImmersiaTests -test-timeouts-enabled YES -maximum-test-execution-time-allowance 120"
    " CODE_SIGNING_ALLOWED=NO test",
]
# The mini-app: the App Clip's size check, which needs no simulator, then its own screen tests.
CLIP_SIZE = ["verify-app-clip-size.sh"]
CLIP = ("xcodebuild -quiet -project App/Immersia/Immersia.xcodeproj -scheme ImmersiaClip"
        " -derivedDataPath DerivedData/MiniAppSimulator")
CLIP_BUILD = PIN_APP + [CLIP + BUILD]


def clip_screen(action="test"):
    return [CLIP + ON_THE_APP_SIMULATOR + " -resultBundlePath DerivedData/MiniApp-<time>.xcresult -only-testing:ImmersiaClipUITests " + ALLOWANCE
            + " " + action]


VERSIONS = ["xcodebuild -version", "swift --version"]
WHOLE = (DOCUMENTS + VERSIONS + BOOT_BILLING + SIMULATOR_BUILD + MAC + DEVICE_BUILD + BILLING + RELEASE + CLIP_SIZE + HARNESS
         + RENDER + light(EVERY_SCREEN_SUITE) + clip_screen() + DARK)
PARTS = {
    "documents": DOCUMENTS,
    "packages": VERSIONS + MAC + RENDER,
    "harness": VERSIONS + HARNESS,
    "ui-text": VERSIONS + SCREEN_BUILD + light(TEXT_SIZES, "test-without-building"),
    "ui-flows": VERSIONS + SCREEN_BUILD + light(OTHER_SUITES, "test-without-building"),
    # The dark audits run in the app part, from the hosted tests' build, after the App Clip's screen tests, rather than
    # in ui-flows, which came within minutes of its 110-minute limit with them (Evidence/NativeApp/ui-flows-part-margin-096.md).
    "app": VERSIONS + BOOT_BILLING + SIMULATOR_BUILD + DEVICE_BUILD + BILLING + RELEASE + CLIP_SIZE + CLIP_BUILD
           + clip_screen("test-without-building") + DARK,
}


# A boot that ends only once the build beside it has started, and such a build that ends only once its boot has. Either
# fails after ten seconds alone. That build is of the tests for its simulator, or, beside the billing simulator, of the app.
# A build of tests that names its simulator fails at once: on CI such builds began only when the boot was over
# (Evidence/NativeApp/build-beside-boot-132.md).
WAIT = """
for _ in $(seq 100); do
    ! grep -q "$awaited" "$STUB_STATE/commands" || exit 0
    sleep 0.1
done
exit 1
"""
BOOT_BESIDE_A_BUILD = """
awaited="generic/platform=iOS Simulator .*build-for-testing"
[ "$1" != BILLING-SIM ] || awaited="generic/platform=iOS Simulator .*build"
""" + WAIT
BUILD_BESIDE_A_BOOT = """#!/bin/sh
"$0-recorder" "$@"
case "$*" in
    *,id=*build-for-testing) exit 1 ;;
    *PopulatedJournalHarness*build-for-testing) awaited="quiet-simulator.sh HARNESS-SIM" ;;
    *build-for-testing) awaited="quiet-simulator.sh APP-SIM" ;;
    *"generic/platform=iOS Simulator"*) awaited="quiet-simulator.sh BILLING-SIM" ;;
    *) exit 0 ;;
esac
""" + WAIT


class ValidateLocalTests(unittest.TestCase):
    def validate(self, part=None, simulators=SIMULATORS, xcodebuild_exits="0", failures="harness-film-card-tap", states=None,
                 shell="sh", beside=False):
        sandbox = self.sandbox = Sandbox(self)
        sandbox.record_instead("verify-validation-parts.sh", "verify-requirement-map.sh", "verify-product-name.sh", "verify-web.sh",
                               "verify-document-package.sh",
                               "verify-release-excludes-testing-unlock.sh", "verify-app-clip-size.sh")
        sandbox.install(sandbox.path("Scripts", "quiet-simulator.sh"), RECORDER + (BOOT_BESIDE_A_BUILD if beside else ""))
        if beside:
            xcodebuild = os.path.join(sandbox.tools, "xcodebuild")
            os.rename(xcodebuild, xcodebuild + "-recorder")
            sandbox.install(xcodebuild, BUILD_BESIDE_A_BOOT)
        # The scripts' own tests are only recorded; the rerun check still runs for real.
        sandbox.install(os.path.join(sandbox.tools, "python3"), "#!/bin/sh\ncase \"$*\" in\n"
                        "    *unittest*) echo \"python3 $*\" >> \"$STUB_STATE/commands\" ;;\n"
                        "    *) exec \"%s\" \"$@\" ;;\nesac\n" % sys.executable)
        os.makedirs(sandbox.path("Packages", "RenderCore"))
        environment = dict(simulators, **(states or {}))
        if part:
            environment["IMMERSIA_VALIDATE_PART"] = part
        result = sandbox.run([shell, "Scripts/validate-local.sh"], fixture(failures),
                             xcodebuild_exits=xcodebuild_exits, environment=environment)
        commands = [re.sub(r"\d{8}T\d{6}Z", "<time>", command).rstrip() for command in sandbox.calls("commands")]
        # A boot and the build beside it start at once, so either may be recorded first.
        for i, (first, second) in enumerate(zip(commands, commands[1:])):
            if first.endswith(("NO build", "build-for-testing")) and second.startswith("quiet-simulator.sh"):
                commands[i:i + 2] = [second, first]
        return result, commands

    def test_with_no_part_named_it_runs_everything_in_its_one_order(self):
        result, commands = self.validate()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(commands, WHOLE)

    def test_run_whole_on_one_simulator_it_pins_that_simulator_before_the_harness_and_before_the_app(self):
        # As the single job did, and as a run on a Mac with one simulator does.
        shared = dict(SIMULATORS, IMMERSIA_WORKFLOW_SIMULATOR_UDID="APP-SIM")
        result, commands = self.validate(simulators=shared, states={"STUB_SHUTDOWN": "APP-SIM BILLING-SIM"})
        self.assertEqual(result.returncode, 0, result.stderr)
        harness = [command.replace("HARNESS-SIM", "APP-SIM") for command in HARNESS]
        self.assertEqual(commands, DOCUMENTS + VERSIONS + BOOT_BILLING + SIMULATOR_BUILD + MAC + DEVICE_BUILD + BILLING + RELEASE
                         + CLIP_SIZE + harness + RENDER + light(EVERY_SCREEN_SUITE) + clip_screen() + DARK)
        # It stays booted between the two, and is shut down once, at the end.
        self.assertEqual(self.simulator_calls("shutdown"), ["shutdown BILLING-SIM", "shutdown APP-SIM"])
        self.assertEqual(self.simulator_calls("shutdown", "ui")[-1], "shutdown APP-SIM")

    def test_each_part_runs_its_own_share(self):
        for part, expected in PARTS.items():
            with self.subTest(part):
                result, commands = self.validate(part)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(commands, expected)

    def test_the_six_parts_together_run_what_the_whole_runs(self):
        built_beside_the_boot = (light(TEXT_SIZES, "test-without-building") + light(OTHER_SUITES, "test-without-building")
                                 + clip_screen("test-without-building"))
        # A part builds a test run's tests while its simulator boots; the whole, whose simulator is up by then, lets the
        # run build them.
        setup = set(VERSIONS + SCREEN_BUILD + CLIP_BUILD)
        whole = [command for command in WHOLE if command not in setup]
        parts = [command.replace(" test-without-building", " test") if command in built_beside_the_boot else command
                 for expected in PARTS.values() for command in expected if command not in setup]
        self.assertEqual(len(parts), len(set(parts)), "no test run belongs to two parts")
        # The whole runs the app's screen tests in one run; ui-text and ui-flows split that run by suite.
        self.assertEqual(set(whole) - set(parts), set(light(EVERY_SCREEN_SUITE)))
        self.assertEqual(set(parts) - set(whole), set(light(TEXT_SIZES) + light(OTHER_SUITES)))

    @unittest.skipUnless(shutil.which("dash"), "dash, the shell the documents part's runner uses for sh, is not installed")
    def test_the_documents_part_runs_the_same_in_its_runners_shell(self):
        # The captain, 2026-12-24: use less compute. A documents-only pull request needs no Mac.
        result, commands = self.validate("documents", simulators={}, shell="dash")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(commands, DOCUMENTS)

    def test_run_whole_without_simulators_it_runs_the_mac_share_alone(self):
        result, commands = self.validate(simulators={})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(commands, DOCUMENTS + VERSIONS + SIMULATOR_BUILD + MAC + DEVICE_BUILD + RELEASE + CLIP_SIZE)

    def test_the_part_and_simulators_of_the_job_running_these_tests_do_not_reach_them(self):
        # The packages part runs these tests with its own part and simulator in the environment.
        job = {"IMMERSIA_VALIDATE_PART": "packages", "IMMERSIA_SIMULATOR_UDID": "JOB-SIM"}
        with mock.patch.dict(os.environ, job):
            result, commands = self.validate(simulators={})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(commands, DOCUMENTS + VERSIONS + SIMULATOR_BUILD + MAC + DEVICE_BUILD + RELEASE + CLIP_SIZE)

    def test_a_named_part_refuses_to_run_without_its_simulator(self):
        for part, missing in (("packages", "IMMERSIA_SIMULATOR_UDID"), ("harness", "IMMERSIA_WORKFLOW_SIMULATOR_UDID"),
                              ("ui-text", "IMMERSIA_SIMULATOR_UDID"), ("ui-flows", "IMMERSIA_SIMULATOR_UDID"),
                              ("app", "IMMERSIA_SIMULATOR_UDID"), ("app", "IMMERSIA_STOREKIT_SIMULATOR_UDID")):
            with self.subTest(part=part, missing=missing):
                simulators = {name: udid for name, udid in SIMULATORS.items() if name != missing}
                result, commands = self.validate(part, simulators=simulators)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("the %s part needs %s" % (part, missing), result.stderr)
                self.assertEqual(commands, [])

    def test_an_unknown_part_is_refused(self):
        result, commands = self.validate("ui")
        self.assertEqual(result.returncode, 2)
        self.assertIn('unknown IMMERSIA_VALIDATE_PART "ui"', result.stderr)
        self.assertEqual(commands, [])

    def simulator_calls(self, *kinds):
        """The simctl calls of these kinds, in order, such as "shutdown HARNESS-SIM"."""
        calls = [call[len("xcrun simctl "):] for call in self.sandbox.calls("tool-calls") if call.startswith("xcrun simctl ")]
        return [call for call in calls if call.startswith(kinds)]

    # The captain, 2026-12-24: agents' work here uses less memory. A simulator validation left booted held up the next
    # run of the same task for 47 minutes (Evidence/NativeApp/simulators-shut-down-107.md).
    def test_each_simulator_it_booted_is_shut_down_after_its_last_test(self):
        result, _ = self.validate(states={"STUB_SHUTDOWN": "HARNESS-SIM APP-SIM BILLING-SIM"})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.simulator_calls("shutdown"), ["shutdown BILLING-SIM", "shutdown HARNESS-SIM", "shutdown APP-SIM"])
        # The harness's simulator is given its own look back first, and is gone before the app's is made ready.
        self.assertEqual(self.simulator_calls("shutdown HARNESS", "ui HARNESS-SIM", "ui APP-SIM")[4:9],
                         ["ui HARNESS-SIM appearance light", "ui HARNESS-SIM content_size medium", "shutdown HARNESS-SIM",
                          "ui APP-SIM appearance", "ui APP-SIM content_size"])
        self.assertEqual(self.simulator_calls("shutdown", "ui APP-SIM")[-3:],
                         ["ui APP-SIM appearance light", "ui APP-SIM content_size medium", "shutdown APP-SIM"])

    def test_a_simulator_that_was_booted_before_stays_booted(self):
        # All but the billing simulator, whose memory the Release builds need (Evidence/NativeApp/packages-part-margin-092.md).
        result, _ = self.validate(states={"STUB_BOOTED": "HARNESS-SIM APP-SIM BILLING-SIM"})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.simulator_calls("shutdown"), ["shutdown BILLING-SIM"])

    def test_a_failed_validation_shuts_down_what_it_booted(self):
        # A part's build of its tests is its second xcodebuild call, after the version, and their run is its third.
        for part, booted, exits in (("harness", "HARNESS-SIM", "0 65"), ("harness", "HARNESS-SIM", "0 0 65"),
                                    ("app", "BILLING-SIM", "0 65"), ("ui-text", "APP-SIM", "0 65"),
                                    ("ui-text", "APP-SIM", "0 0 65")):
            with self.subTest(part, exits=exits):
                result, _ = self.validate(part, xcodebuild_exits=exits, failures="app-start-a-film-tap-and-a-timeout",
                                          states={"STUB_SHUTDOWN": "HARNESS-SIM APP-SIM BILLING-SIM"})
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(self.simulator_calls("shutdown"), ["shutdown " + booted])

    # The captain, 2026-12-25: "Find places to break things up and parallelize."
    def test_a_part_builds_its_tests_while_its_simulator_boots(self):
        for part in ("packages", "harness", "ui-text", "ui-flows", "app"):
            with self.subTest(part):
                result, commands = self.validate(part, beside=True)
                self.assertEqual(result.returncode, 0, "a simulator booted with no build beside it")
                self.assertEqual(commands, PARTS[part])

    def test_a_build_that_fails_beside_the_boot_ends_the_part_before_any_test(self):
        for part, tests in (("harness", HARNESS), ("ui-text", PARTS["ui-text"][len(VERSIONS):])):
            with self.subTest(part):
                result, commands = self.validate(part, xcodebuild_exits="0 65")
                self.assertEqual(result.returncode, 65)
                self.assertEqual(commands, VERSIONS + tests[:2])

    def test_a_failure_no_record_excuses_stops_validation_there(self):
        # Run whole, the harness run is the sixth xcodebuild call, after the version, the two app builds, the hosted
        # tests and the harness's build.
        result, commands = self.validate(xcodebuild_exits="0 0 0 0 0 65", failures="app-start-a-film-tap-and-a-timeout")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Populated failed, and the simulator's log and the result bundle do not excuse every failed test", result.stderr)
        self.assertEqual(commands, DOCUMENTS + VERSIONS + BOOT_BILLING + SIMULATOR_BUILD + MAC + DEVICE_BUILD + BILLING + RELEASE
                         + CLIP_SIZE + HARNESS)

    def test_a_run_that_passed_through_a_rerun_says_so_last(self):
        sandbox_result, commands = self.validate("harness", xcodebuild_exits="0 0 65 0")
        self.assertEqual(sandbox_result.returncode, 0, sandbox_result.stderr)
        self.assertEqual(len([command for command in commands if "Populated-" in command]), 2)
        said = sandbox_result.stdout.strip().splitlines()
        self.assertEqual(said[-3], "Validation notes:")
        self.assertIn("Populated passed only after a rerun", said[-2])
        self.assertIn("dropped touch: PopulatedWorkflowTests/testSixBySixBlackAndWhiteLookScreens()", said[-1])


if __name__ == "__main__":
    unittest.main()
