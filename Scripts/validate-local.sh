#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
# Validation runs whole when IMMERSIA_VALIDATE_PART is unset, as on a Mac here. CI runs it as six parts side by
# side, one per job (.github/workflows/native.yml): documents, packages, harness, ui-text, ui-flows and app.
# Scripts/validation-parts.sh says what each part holds. A named part needs its simulators; run whole, a phase
# whose simulator is not given is skipped.
part=${IMMERSIA_VALIDATE_PART:-all}
case "$part" in
    all|documents) ;;
    app) : "${IMMERSIA_SIMULATOR_UDID:?the app part needs IMMERSIA_SIMULATOR_UDID}" \
           "${IMMERSIA_STOREKIT_SIMULATOR_UDID:?the app part needs IMMERSIA_STOREKIT_SIMULATOR_UDID}" ;;
    harness) : "${IMMERSIA_WORKFLOW_SIMULATOR_UDID:?the harness part needs IMMERSIA_WORKFLOW_SIMULATOR_UDID}" ;;
    packages|ui-text|ui-flows) : "${IMMERSIA_SIMULATOR_UDID:?the $part part needs IMMERSIA_SIMULATOR_UDID}" ;;
    *) echo "validate-local: unknown IMMERSIA_VALIDATE_PART \"$part\" (documents, packages, harness, ui-text, ui-flows or app)" >&2; exit 2 ;;
esac
. Scripts/validation-parts.sh
. Scripts/simulators.sh
runs() { [ "$part" = all ] || [ "$part" = "$1" ]; }
# The -only-testing or -skip-testing flags that name suites of the app's screen tests.
suites() {
    flag=$1; shift
    for suite in "$@"; do printf ' %s:%s/%s' "$flag" "$app_screen_test_target" "$suite"; done
}
# Simulator UI gates run with light appearance and large text, like the retained
# harness runner, and the production accessibility audits (JournalFlowTests, the
# populated Journal card in MovieCapacityUITests, the Film Stock choice in
# FilmStockUITests and the low-storage warning in LowStorageUITests) run once more in dark;
# each simulator's own preferences are restored after its tests. Every simulator booted here has
# its photo-analysis service switched off first (Scripts/quiet-simulator.sh) and is shut down after its last
# test, also when validation fails or is stopped. One that was booted before stays booted (Scripts/simulators.sh),
# but for the billing simulator, whose memory the Release builds need.
pinned_simulators=""
pin_simulator() {
    # The quiet script boots the simulator itself, after settings that must be in place before the first boot.
    boot_simulator "$1"
    xcrun simctl bootstatus "$1" -b > /dev/null
    case " $pinned_simulators " in
        *" $1:"*) ;;
        *) pinned_simulators="$pinned_simulators $1:$(xcrun simctl ui "$1" appearance):$(xcrun simctl ui "$1" content_size)" ;;
    esac
    xcrun simctl ui "$1" appearance light
    xcrun simctl ui "$1" content_size large
}
# A build and a simulator's boot need nothing from each other, and one after the other they took about nine minutes of
# every screen part on CI (Evidence/NativeApp/build-beside-boot-132.md). So a build starts here, the boot follows it,
# and finish_building waits for the build. start_building takes the directory to build in, then xcodebuild's arguments.
building=""
start_building() {
    directory=$1; shift
    (cd "$directory" && exec xcodebuild -quiet "$@") &
    building=$!
}
finish_building() {
    wait "$building"
    building=""
}
# The same for the tests that will run on a simulator: takes the simulator, then what start_building takes. The build is for
# any simulator, since on CI two builds that named the booting one printed nothing until its boot was over, and for the one
# architecture that name would have chosen.
pin_while_building() {
    simulator=$1; shift
    start_building "$@" -destination 'generic/platform=iOS Simulator' ARCHS=arm64 CODE_SIGNING_ALLOWED=NO build-for-testing
    pin_simulator "$simulator"
    finish_building
}
restore_simulators() {
    for entry in $pinned_simulators; do
        udid=${entry%%:*}; rest=${entry#*:}
        { xcrun simctl ui "$udid" appearance "${rest%%:*}" && xcrun simctl ui "$udid" content_size "${rest#*:}"; } \
            || echo "validate-local: could not restore the appearance and text size of $udid"
    done
    pinned_simulators=""
}
release_simulators() {
    restore_simulators
    shut_down_booted_here
}
# Scripts/screen-tests.sh notes each set of screen tests that passed only through its one rerun, which it is
# allowed when the simulator's own log shows it dropped a failed test's touch or the result bundle shows an animation
# stall (Scripts/rerun-tests.py). The notes name each test and the record. They are said again here, last.
mkdir -p DerivedData
rm -f DerivedData/validation-notes.txt
finish() {
    # A build still running when a simulator could not be made ready, or when validation is stopped, ends with it.
    [ -z "$building" ] || kill "$building" 2> /dev/null || true
    release_simulators
    if [ -s DerivedData/validation-notes.txt ]; then
        echo "Validation notes:"
        cat DerivedData/validation-notes.txt
    fi
}
trap finish EXIT
if runs documents; then
    # CI runs this part on Linux, so nothing in it may need a Mac's tools.
    sh Scripts/verify-requirement-map.sh
    sh Scripts/verify-product-name.sh
    sh Scripts/verify-web.sh
    # That check's own tests try it on copies of the site, so a change to the site alone runs them too.
    python3 -B -m unittest discover -s Scripts/Tests -p test_verify_web.py
    sh Scripts/verify-document-package.sh
fi
[ "$part" != documents ] || exit 0
xcodebuild -version
swift --version
if runs app; then
    # The app's hosted tests build on what this build leaves in DerivedData/ValidationSimulator, and the dark audits at
    # the end of the part run from what the hosted tests build, so all three stay in one part.
    # Without ARCHS a build for any simulator compiles the app a second time for Intel Macs, which no test here runs
    # (Evidence/NativeApp/arm-simulator-build-114.md).
    start_building . -project App/Immersia/Immersia.xcodeproj -scheme Immersia \
        -destination 'generic/platform=iOS Simulator' -derivedDataPath DerivedData/ValidationSimulator \
        ARCHS=arm64 CODE_SIGNING_ALLOWED=NO build
    # The billing simulator boots first, though its tests run after the app's builds. Minutes after a new simulator's
    # first boot, trustd installs the trust data it has just downloaded; on CI its pinning database update held every
    # trust check for three minutes, ending about ten minutes after the boot, in which StoreKit's local test server
    # could not sign an approved purchase (Evidence/NativeApp/main-ci-flakes-066.md). The StoreKit suites come late in
    # the hosted tests' alphabetical order, more than ten minutes into them, so booted here the simulator is past that.
    [ -z "${IMMERSIA_STOREKIT_SIMULATOR_UDID:-}" ] || boot_simulator "$IMMERSIA_STOREKIT_SIMULATOR_UDID"
    finish_building
fi
if runs packages; then
    # The scripts' own tests, then the guard that holds every test target to a part.
    python3 -B -m unittest discover -s Scripts/Tests
    sh Scripts/verify-validation-parts.sh
    # One build folder for all of them, so a package that others use is compiled once, and Swift's optimizer on, as in
    # the app that ships: the render tests spend most of an unoptimized run in the tests' own loops over pixels. The
    # assertions an optimized build leaves out are kept (Evidence/NativeApp/shared-package-build-112.md).
    set -- --scratch-path DerivedData/Packages -Xswiftc -O -Xswiftc -assert-config -Xswiftc Debug
    for package in $mac_packages; do
        swift test --package-path "Packages/$package" "$@"
    done
    for probe in $mac_probes; do
        swift test --package-path "Probes/$probe" "$@"
    done
    for probe in $built_probes; do
        swift build --package-path "Probes/$probe" "$@"
    done
    # The v2 backend's tests run against local stand-ins only (MinIO for R2, doubles for Clerk and Apple's push
    # service, Convex's open-source local backend); nothing reaches a real service.
    npm ci --prefix "$backend" --no-audit --no-fund
    npm run --prefix "$backend" typecheck
    npm test --prefix "$backend"
    npm run --prefix "$backend" test:local-backend
fi
if runs app; then
    xcodebuild -quiet -project App/Immersia/Immersia.xcodeproj -scheme Immersia \
        -destination 'generic/platform=iOS' -derivedDataPath DerivedData/ValidationDevice \
        CODE_SIGNING_ALLOWED=NO build
fi
if runs app && [ -n "${IMMERSIA_STOREKIT_SIMULATOR_UDID:-}" ]; then
    # The app's hosted tests, the local StoreKit tests among them, which need the iOS 26.2 billing simulator.
    xcodebuild -quiet -project App/Immersia/Immersia.xcodeproj -scheme Immersia \
        -destination "platform=iOS Simulator,id=$IMMERSIA_STOREKIT_SIMULATOR_UDID" \
        -derivedDataPath DerivedData/ValidationSimulator \
        -resultBundlePath "DerivedData/StoreKit-$(date -u +%Y%m%dT%H%M%SZ).xcresult" \
        -only-testing:"$app_unit_test_target" \
        -test-timeouts-enabled YES -maximum-test-execution-time-allowance 120 \
        CODE_SIGNING_ALLOWED=NO test
    # Nothing after this uses the billing simulator. Shut down, it leaves the runner's 7 GB to the Release builds that
    # follow, which took 14 and 20 minutes on CI beside it against 4 to 6 before
    # (Evidence/NativeApp/packages-part-margin-092.md), and the App Clip's screen tests and the dark audits run beside one
    # simulator, as every other part's screen tests do.
    shut_down_simulator "$IMMERSIA_STOREKIT_SIMULATOR_UDID"
fi
if runs app; then
    sh Scripts/verify-release-excludes-testing-unlock.sh
    # The mini-app (v2 Stage 3): the App Clip inside the app, archived for devices in Release, thinned as the App Store
    # thins it and held under Apple's 15 MB cap for a QR-opened App Clip, with nothing Debug-only in it.
    sh Scripts/verify-app-clip-size.sh
fi
if runs harness && [ -n "${IMMERSIA_WORKFLOW_SIMULATOR_UDID:-}" ]; then
    set -- -project "Probes/$harness_probe/$harness_probe.xcodeproj" -scheme "$harness_probe" \
        -derivedDataPath DerivedData/PopulatedJournalHarness
    pin_while_building "$IMMERSIA_WORKFLOW_SIMULATOR_UDID" . "$@"
    # The Photos permission workflow needs a denied add-only status; the harness has no usage key to prompt.
    xcrun simctl privacy "$IMMERSIA_WORKFLOW_SIMULATOR_UDID" revoke photos-add app.immersiacamera.PopulatedJournalHarness
    sh Scripts/screen-tests.sh "$IMMERSIA_WORKFLOW_SIMULATOR_UDID" Populated test-without-building "" "$@"
    # Run whole, the app's tests follow on their own simulator, unless one simulator serves both.
    [ "$IMMERSIA_WORKFLOW_SIMULATOR_UDID" = "${IMMERSIA_SIMULATOR_UDID:-}" ] || release_simulators
fi
if runs packages && [ -n "${IMMERSIA_SIMULATOR_UDID:-}" ]; then
    # The render tests once more, inside the simulator. Core Image differs between a Mac and iOS in ways no test on a
    # Mac sees: a filter's default, the widest table it takes (Evidence/NativeApp/prd-2-slice-4-looks.md). The
    # version 2 pictures LegacyLookTests compares with were recorded on a Mac, and version 2 is frozen with one of
    # those defaults in it, so that class runs on the Mac only.
    set -- -scheme RenderCore -derivedDataPath ../../DerivedData/RenderCoreSimulator
    pin_while_building "$IMMERSIA_SIMULATOR_UDID" Packages/RenderCore "$@"
    (cd Packages/RenderCore && xcodebuild -quiet "$@" \
        -destination "platform=iOS Simulator,id=$IMMERSIA_SIMULATOR_UDID" \
        -resultBundlePath "../../DerivedData/RenderCore-$(date -u +%Y%m%dT%H%M%SZ).xcresult" \
        -skip-testing:RenderCoreTests/LegacyLookTests \
        -test-timeouts-enabled YES -maximum-test-execution-time-allowance 300 \
        CODE_SIGNING_ALLOWED=NO test-without-building)
fi
if { runs ui-text || runs ui-flows; } && [ -n "${IMMERSIA_SIMULATOR_UDID:-}" ]; then
    set -- -project App/Immersia/Immersia.xcodeproj -scheme Immersia -derivedDataPath DerivedData/ValidationSimulator
    # Run whole, the render tests above have pinned this simulator.
    action=test
    if ! runs packages; then
        pin_while_building "$IMMERSIA_SIMULATOR_UDID" . "$@"
        action=test-without-building
    fi
    # Run whole, the app's screen tests are one run. As parts, ui-text takes the text-size suites, which are most
    # of the minutes, and ui-flows takes every other suite, whatever is added later.
    # shellcheck disable=SC2086 # the suite lists are words
    case "$part" in
        ui-text) selection=$(suites -only-testing $text_size_suites) ;;
        ui-flows) selection="-only-testing:$app_screen_test_target$(suites -skip-testing $text_size_suites)" ;;
        *) selection="-only-testing:$app_screen_test_target" ;;
    esac
    sh Scripts/screen-tests.sh "$IMMERSIA_SIMULATOR_UDID" Validation "$action" "$selection" "$@"
fi
if runs app && [ -n "${IMMERSIA_SIMULATOR_UDID:-}" ]; then
    set -- -project App/Immersia/Immersia.xcodeproj -scheme "$mini_app_scheme" -derivedDataPath DerivedData/MiniAppSimulator
    # Run whole, the render tests or the app's screen tests have pinned this simulator.
    action=test
    if [ "$part" != all ]; then
        pin_while_building "$IMMERSIA_SIMULATOR_UDID" . "$@"
        action=test-without-building
    fi
    # The App Clip's own screen tests, which open it by an event's link against the Debug stand-in server. In the app
    # part they run before the full app is installed on this simulator, as they did when they had a part of their own.
    sh Scripts/screen-tests.sh "$IMMERSIA_SIMULATOR_UDID" MiniApp "$action" "-only-testing:$mini_app_screen_test_target" "$@"
    # The accessibility audits, including the populated Journal card and Film Stock audits, again in dark
    # appearance; a test cannot switch the app's appearance itself (Evidence/NativeApp/qa13-audit-exceptions-052.md).
    # They run without building, from what the hosted tests built in DerivedData/ValidationSimulator: a test build
    # compiles every test target of the scheme, whichever tests -only-testing then runs. Run whole, the light run of the
    # screen tests built it too. They are in the app part rather than ui-flows, which came within minutes of its
    # 110-minute limit with them while the app part ended about an hour under it
    # (Evidence/NativeApp/ui-flows-part-margin-096.md).
    xcrun simctl ui "$IMMERSIA_SIMULATOR_UDID" appearance dark
    # shellcheck disable=SC2086 # the suite list is words
    sh Scripts/screen-tests.sh "$IMMERSIA_SIMULATOR_UDID" ValidationDark test-without-building \
        "$(suites -only-testing $dark_suites)" \
        -project App/Immersia/Immersia.xcodeproj -scheme Immersia -derivedDataPath DerivedData/ValidationSimulator
    xcrun simctl ui "$IMMERSIA_SIMULATOR_UDID" appearance light
fi
