# shellcheck shell=sh disable=SC2034 # read by the scripts that source this file
# What each part of Scripts/validate-local.sh runs. That script reads these lists, and
# Scripts/verify-validation-parts.sh holds the repository to them, so a package, probe, test target or
# suite added later cannot be left out of every part unnoticed.
#
# documents  the requirement map, product name, product site (Scripts/verify-web.sh), privacy answers
#            (Scripts/verify-privacy.py) and documents ZIP checks, which need no Mac: CI runs this part on Linux (Evidence/NativeApp/documents-without-a-mac-110.md)
# packages   the scripts' own tests, the Mac tests of mac_packages and mac_probes, the build of built_probes, the v2
#            backend's tests (backend) and RenderCore's tests in the simulator
# harness    the test targets of harness_probe
# ui-text    text_size_suites of app_screen_test_target
# ui-flows   every other suite of app_screen_test_target
# app        the app's builds for simulators and devices, app_unit_test_target on the billing simulator, then with
#            that simulator shut down the Release check, the App Clip's size against Apple's cap
#            (Scripts/verify-app-clip-size.sh), mini_app_screen_test_target, and dark_suites of app_screen_test_target
#            again in dark appearance
#
# The app's builds and hosted tests are in app rather than packages, which ran past its 110-minute limit with them on
# CI's slower runners (Evidence/NativeApp/packages-part-margin-092.md), and the dark audits are in app rather than
# ui-flows, which came within minutes of that limit with them (Evidence/NativeApp/ui-flows-part-margin-096.md).

mac_packages="FilmDomain MediaCatalog RenderFixtures RenderCore FilmPersistence NativeAdapters EntitlementCore FilmRuntime ImmersiaServer"
# The v2 backend (Backend/README.md): its Convex function tests against the local stand-ins, then the same functions
# end to end on Convex's own local backend. Both need Node and MinIO.
backend="Backend"
mac_probes="TrialCommitStudy DevelopmentProcessExit"
built_probes="AssetReviewGenerator"
harness_probe="PopulatedJournalHarness"
# Probes with their own commands and evidence, which validation has never run (each probe's README).
separate_probes="CameraDrawings ExportPrivacyHarness LookReviewBoards NativeAdaptersCompileProbe PictureCheck ReceiptScenarioHarness SetupAccessibilityProbe TrialKeychainProbe"

harness_test_targets="PopulatedJournalHarnessTests"
app_unit_test_target="ImmersiaTests"
app_screen_test_target="ImmersiaUITests"
text_size_suites="ContentSizeTests"
dark_suites="JournalFlowTests MovieCapacityUITests FilmStockUITests LowStorageUITests HostingUITests"
# The mini-app (v2 Stage 3): the App Clip's own scheme and its screen tests, whose sources are mini_app_screen_tests.
mini_app_scheme="ImmersiaClip"
mini_app_screen_test_target="ImmersiaClipUITests"
mini_app_screen_tests="App/Immersia/ClipUITests"
