# v1 Launch Readiness and Validation Handoff

**Current receipt/read scope (039):** Firstmate explicitly corrected its
engineering assertion that every recovery must match the pending capture's
receipt identity. Direct publication from unused eligibility still requires the
exact post-write readback. Recovery may instead use a valid existing consumed
record from an authoritative correctly scoped same-item read plus the persisted
Film grant, without claiming acknowledgment of the pending write. Captain
saved-only debit, no second new Trial Film/no refund, restored-Film rights and
independent destination entitlement are unchanged. No marker/protocol/schema or
shipping source change was necessary.

`Evidence/ReceiptFaultMatrix/039/README.md` records the query/type/caller review,
source-bound current tests, 23 runtime and six adapter passes, seven hosted iOS
passes and one process-exit method covering nine histories. Receipts are injected;
native media and persistence are real. The four direct identity/date mismatches
reject, repaired exact data recovers once, and authoritative existing-grant
permutations preserve restored rights without receipt mutation. These are partial
TRI-03/04/09, ARC-03/05/11/12, CAP-08, QA-12/15 and FR-04/21 software evidence,
not physical Keychain, backup or atomic durability acceptance.

Historical `036/README.md` and `037/README.md` remain factual failed tests of the
stronger engineering assertion; their source and histories are retained, not
retroactively green or waived captain criteria. `038/README.md` retains the
disproved marker, five equal-input pairs and arbitrary fabricated-read
counterexamples. That expanded trust/fault model is unsupported under instruction
039, not a new passed guarantee. No captain requirement or original ADR changed.

Draft sample and soundtrack review material is available at
`../AssetReview/review.html`; provenance, decoded metadata, source hashes and
limits are in `../AssetReview/README.md`. It is not production asset clearance.

**Not release-ready. No publication is authorized.** This is QA-14 preparation,
not approval, a checked tracker task, or a substitute for native/hardware evidence.
The [physical validation handoff](manual-validation.md) pins the manual candidate, since 2027-01-01 commit `fce1e00531ac973ce29384eed601a2f10ed50757`, kept under the tag `testflight-build-6`, which holds all of PRD 2.1, the four changes merged on 2026-10-14, the two camera changes of 2026-10-16 (the Instant's camera staying on, and the shooting screen held upright with the 6×6's normal viewfinder and zoom steps), five changes of 2026-10-18 to 2026-10-20 that touch no screen (the screen tests' fixes, the clip reader's error, the hosted tests' wait for the app's window scene, the slider drags' held lift with the app launched once per test class, and the shooting-screen tests' quicker waits), the screen tests' warm-up of a freshly booted simulator, the Debug build's Develop at once, the 2026-10-26 phone-feedback amendment, which replaced the side-by-side Darkroom of 2026-10-15 with one upright Darkroom, a failed clip read's named error, the photo Roll Cameras' **Finish & Develop Early**, the 2026-10-29 phone-feedback amendment's three changes: the 16mm Development fix, Print Zoom with Adjust's crop box, and the shooting screen's control strip with its sideways top bar, the Instant's flash with the flash look on its prints, the app icon, the Orbit design, v2 Stages 1 to 4, the rename to Immersia, Accounts for people 16 or over, the introduction, Start a Film opening the catalog when the finger lifts from its Large Content Viewer, the same lift on the Darkroom's and the shooting screen's buttons, the camera that stays on after a first answer to the camera or microphone question on iOS 27, the Darkroom's tool names kept apart at every text size, all five of Adjust's crop shapes whole in their row, a Group Film page that promises guests nothing to install only in an App Store install, the build number and export-compliance answer that TestFlight needs, which are build settings and change nothing in the app a person uses, the Disposable's exposure for bright light with its brighter print, the Zoom Dial, the pinch and zooming while a clip records on the 6×6, the Super 8 and the 16mm, build number 2, the drawn Cameras on Choose a Camera, Development of a Movie Film of 73 or more clips, Development that holds less memory, the 10x win hunt's speed changes, the Group Film page and album fixes found beside them, the limit on test purchases with 5 free Rolls, build number 4, the Group Film fixes to **Load Film** and **Preview**, and the fix that opens Group Films after a deleted event, with build number 6, which TestFlight build 6 is made from.
From 2026-12-31 it pinned `4f3ad966c947ca46623efcce95cc328405094453` on `main`, which TestFlight build 5 is made from and which lacks that last fix.
Earlier on 2026-12-31 it pinned `7262fd937ad6ba26a347d1b3f81f25a9d0a09381`, which TestFlight build 4 is made from and which lacks those two fixes, and before it `e34336a5571b0ac7dff1b2a0546359b34ab27fe1`, the same software with build number 3.
From 2026-12-25 it pinned `92e86711af6a47548170f732654e5f55ec6de3bb`, which holds everything but the changes from that hunt on.
From 2026-12-24 it pinned `68d4f8337eeb4c9614f1dec16bbef501ad6ed2c9`, which TestFlight build 2 is made from and which also lacks those drawings and those two Development changes.
From 2026-12-23 it pinned `6938841ea61071b0e134073745b18add60cd39f7`, which also lacks that zoom and that build number.
From 2026-12-22 it pinned `29e05ec446bbb98c4eca4ea8c20754fd1e3c751c`, which also lacks that Disposable change.
From 2026-12-21 it pinned `0bae0133c61f74c9915c010abac2560e7d0bddce`, which also lacks those build settings.
From 2026-12-18 it pinned `d4a4a71ad671697267f7e4ffc6cc9d049f3d2704`, which also lacks that Group Film page.
From 2026-12-17 it pinned `fce361c2eb40307041e8c573b5a0ed6a0647ff76`, which also lacks the crop shapes whole in their row.
From 2026-12-16 it pinned `162ff3ea27ae44f80ff76419b40ab5195a83d455`, which also lacks the Darkroom's tool names kept apart.
From 2026-12-15 it pinned `d2709254cd3e135dfaa1440c1a64bdbe9bf02cce`, which also lacks the camera that stays on after a first answer on iOS 27.
From 2026-12-14 it pinned `637f624cd27b4a061ddfa4f25e3c761137fd07e6`, which also lacks the Large Content Viewer's lift on the Darkroom's and the shooting screen's buttons.
From 2026-12-04 it pinned `e154d71c622c1870d253e2a878706defd8d94119`, which also lacks the introduction and Start a Film's lift.
From 2026-12-02 it pinned `26f33c7baef82b2a73d0d15e16af5c231d4bf65c`, which holds everything before Accounts for people 16 or over: its Accounts are for people 13 or over.
From 2026-11-01 it pinned `48c6afe5c5b83a10c9f689c3ced79101f621d746`, which holds everything before the app icon, the Orbit design, v2 and the rename.
From 2026-10-29 it pinned `25fdec1fd5617246da4612a1f817253796eb5d90`, which holds everything before the 2026-10-29 amendment's three changes.
From 2026-10-28 it pinned `d5fd1af83c1fa0be8a1ead5b1b2cab48bad97130`, which holds neither those three nor the clip read's error and **Finish & Develop Early**, so its photo Roll Cameras' menu reads **Rewind & Develop Early**.
From 2026-10-20 it pinned `8a104e1e75dd49bae6c6e9705fab8da1793f8dda`, which holds neither Develop at once nor the amendment.
From 2026-10-15 it pinned `771d5e2514165c04c384f5c7f6d8967af941dace`, which holds the sideways Darkroom but not the camera changes; from 2026-10-14 `38792bb3f76472860e1da8a702c78bee20f2b444`, which holds the four changes but not the sideways Darkroom; from 2026-10-13 `5c3a217bd7d9b84b629dab912cbcda038aeff62d`, the first commit that holds all of PRD 2.1; and before that `71391e4` ([final gate](final-candidate-050.md)), which holds neither the review fixes below nor PRD 2.0 or 2.1; all four are now history.
The handoff records the exact manual-test deferral and earlier probe-only authority, and gives
future HC_iPhone13 Xcode steps, per-case outcomes/evidence fields, full receipt
failpoints and iPhone 11/two-device prerequisites. All physical cases remain
untested. It is preparation for eventual manual testing, not a request to start it.
Everything below this paragraph was written for the earlier candidate on its branch, and "the candidate" there means that branch commit unless a line names another; exact execution outcomes
are in `2026-10-01-native-candidate.md`, `2026-10-01-media-workflows.md` and the
superseding `../TrialKeychainProbe/2026-10-01-production-receipt-integration.md`.
Draft asset preparation is separately recorded above. The
implementation worker owns the configured no-mistakes run; Firstmate supervises
ask-user findings, reviews this evidence linkage, and must coordinate a separate retained
ordinary release task before any future authorized exposure. Never merge here.

**Review fixes after candidate `71391e4`:** the no-mistakes review changed app and package sources, so the manual candidate must be re-pinned to the commit that contains them.
That re-pin was made on 2026-10-13: `5c3a217bd7d9b84b629dab912cbcda038aeff62d` contains these fixes, as do the pins of 2026-10-14, `38792bb`, of 2026-10-15, `771d5e2`, of 2026-10-17, `79a1b1c`, of 2026-10-18, `3a008ba`, of 2026-10-19, `d348d99`, of 2026-10-19 again, `d1ce143`, of 2026-10-20, `8a104e1`, of 2026-10-28, `d5fd1af`, of 2026-10-29, `25fdec1`, and of 2026-10-30, `4410d45`, which follow it on `main`; the plan says how to tell when a later commit calls for another.
Movie capacity is now accounted in whole 30 fps frames: clips whose frames total the reel complete the Film, and the final clip is capped at exactly the remaining frames instead of being rejected and blocking the Film.
Movie capture now uses the largest native 4:3 format no larger than the earlier 1920x1080 `.high` preset (1440x1080 where offered), with a 3:4 portrait or 4:3 landscape viewfinder; the size is provisional pending DEC-04 and the format is a manual device check (M19).
`TrialCoordinator.load` is now the single new-Film entitlement decision that production executes; the unused `EntitlementPolicy` rules and the unlinked `CapturePipeline` committer were removed, and the local StoreKit tests drive `JournalModel.load` and the production capture commit.
A second review round corrected the landscape capture angles (home side right is 0 degrees) and portrait clip rotation in Development, made the viewfinder follow the interface orientation, stopped transient inactive phases from cancelling Development or Photos exports, reported partly saved exports, and hardened recovery, staging and removal re-entry.
A third review round re-applies the viewfinder rotation when the iPhone turns straight from one landscape side to the other, shows each failure from a sheet or the camera screen exactly once (including a failed Instant print after the camera closes and Development started from the originals choice), and keeps the load screen from suggesting a subscription in builds without subscription products.
These are software changes with package and hosted tests, not device evidence; M02, M04, M07, M09, M15 to M19 and M27 in the [physical handoff](manual-validation.md) must confirm them on a device.

**PRD 2.0 and 2.1 after this handoff was written:** the four "PRD 2.0 implementation slices" of the task tracker merged to `main` between 2026-10-07 and 2026-10-13, and the candidate above holds them all.
Their software evidence is in `capture-behavior-prd2-slice2.md`, `prd-2-slice-1-names-card-copy.md`, `prd-2-slice-3-film-stock.md` and `prd-2-slice-4-looks.md`, and none of it is device evidence.
The physical handoff carries what each leaves for a phone: its "What changed between `71391e4` and `5c3a217`" table names the scenarios, and L01 to L07 there are the looks slice's.

**The four changes of 2026-10-14:** the Darkroom limits and export decisions ([060](darkroom-export-decisions-060.md)), the Instant's contrast and the toning range ([061](instant-study-and-toning-061.md)), the warning below 2 GB free ([062](low-storage-warning-062.md)) and the Crop tool on a short screen ([063](crop-fit-short-screens-063.md)) merged to `main` that day, and the candidate was re-pinned to `38792bb`, the first commit that holds all four.
None of their evidence is device evidence.
The physical handoff's "What changed between `5c3a217` and `38792bb`" table names the scenarios that carry each, D01 to D04, I01 to I03 and S01 to S05.

**The Darkroom side by side in landscape (2026-10-15):** the captain's choice of 2026-10-14, "landscape - side by side" ([065](darkroom-landscape-side-by-side-065.md)), merged to `main`, and the candidate was re-pinned to `771d5e2`, its merge.
Its evidence is simulator evidence only.
The physical handoff's "What changed between `38792bb` and `771d5e2`" table names the scenarios that carry it, W01 to W06.

**The camera changes of 2026-10-16:** the Instant's camera staying on after each exposure ([067](instant-camera-stays-on-067.md), https://github.com/hcho22/Immerse/pull/37) and the shooting screen held upright, the 6×6's normal viewfinder and its zoom steps ([068](capture-sideways-zoom-068.md), https://github.com/hcho22/Immerse/pull/38) merged to `main`, and the candidate was re-pinned to `79a1b1c`, the merge of the second.
**The test and reader-error changes of 2026-10-18:** screen tests flipping switches with a held press ([main-ci-flakes-069](main-ci-flakes-069.md), https://github.com/hcho22/Immerse/pull/40) and a failed developed-clip read naming AVFoundation's error ([developed-clip-reader-failure-070](developed-clip-reader-failure-070.md), https://github.com/hcho22/Immerse/pull/41) merged to `main`, and the candidate was re-pinned to `3a008ba`, the merge of the second; no scenario changed.
**The hosted tests' window scene of 2026-10-19:** the hosted tests under `App/Immerse/Tests` now wait for the app's window scene ([main-ci-flakes-071](main-ci-flakes-071.md), https://github.com/hcho22/Immerse/pull/43), and the candidate was re-pinned to `d348d99`, its merge; tests only, no scenario changed.

**The slider drags and the app's launch of 2026-10-19:** the harness's Darkroom slider drags now hold the finger down before the lift, and every screen-test class launches the app once in its class `setUp` ([main-ci-flakes-072](main-ci-flakes-072.md), https://github.com/hcho22/Immerse/pull/45); the candidate was re-pinned to `d1ce143`, its merge; tests only, no scenario changed.

**The first shooting-screen test of 2026-10-20:** the shooting-screen UI tests use waits that answer at once for an element already present, `CaptureSidewaysUITests` waits for the camera to open, and `ScreenTestCase` makes the session's first tap and screenshot in its class `setUp` ([main-ci-flakes-073](main-ci-flakes-073.md), https://github.com/hcho22/Immerse/pull/47); the candidate was re-pinned to `8a104e1`, its merge; tests only, no scenario changed.
Their evidence is simulator evidence only, and the simulator has no camera.
The physical handoff's "What changed between `771d5e2` and `8a104e1`" table names the scenarios that carry them, C01 and H01 to H10.

**The changes of 2026-10-21 to 2026-10-28:** the screen tests warm a freshly booted simulator before a session's first test ([main-ci-flakes-075](main-ci-flakes-075.md), https://github.com/hcho22/Immerse/pull/60; tests only), Debug builds develop each capture at once ([076](develop-at-once-076.md), https://github.com/hcho22/Immerse/pull/61), and the 2026-10-26 phone-feedback amendment was built (https://github.com/hcho22/Immerse/pull/63, after its requirements in https://github.com/hcho22/Immerse/pull/62); the candidate was re-pinned to `d5fd1af`, the amendment's merge.
The physical handoff's "What changed between `8a104e1` and `d5fd1af`" table names the scenarios that carry them, P01 to P05, Q01 to Q09 and W01 to W06 among them.

**The changes of 2026-10-28 to 2026-10-29:** a read of a stored clip's pictures or sound that does not finish names AVFoundation's error, with the same retry message in the app ([developed-clip-reader-failure-070](developed-clip-reader-failure-070.md), https://github.com/hcho22/Immerse/pull/65), and the Disposable's and the 6×6's early finish reads **Finish & Develop Early** beside the skip-to-end symbol ([078](finish-and-develop-early-078.md), https://github.com/hcho22/Immerse/pull/66); the candidate was re-pinned to `25fdec1`, the rename's merge.
The physical handoff's "What changed between `d5fd1af` and `25fdec1`" table names the scenarios that carry them, F01 and F02.

**The changes of 2026-10-29 to 2026-10-30:** the 2026-10-29 phone-feedback amendment (https://github.com/hcho22/Immerse/pull/68) and its three builds merged to `main`: the screen kept on during Development, with a stop because Immerse left the screen reported as itself and storage named only for a full iPhone ([079](development-stop-079.md), https://github.com/hcho22/Immerse/pull/69), Print Zoom and Adjust's crop box ([080](print-zoom-and-crop-box-080.md), https://github.com/hcho22/Immerse/pull/70), and the control strip under the Viewfinder area with the top bar that stays put held sideways ([081](shooting-strip-081.md), https://github.com/hcho22/Immerse/pull/71); the candidate was re-pinned to `4410d45`, the last one's merge.
The physical handoff's "What changed between `25fdec1` and `4410d45`" table names the scenarios that carry them, R01 to R05, Z01 to Z08 and U01 to U03.

**The changes of 2026-10-30 to 2026-11-01:** the Instant has the Disposable's flash switch, and on an Instant Film loaded with that build a print the flash lit develops with a flash look, treatment version 5 ([082](instant-flash-082.md), https://github.com/hcho22/Immerse/pull/73); the captain's acceptance of the iPhone 17 Pro 6×6 strip was recorded in documents only (https://github.com/hcho22/Immerse/pull/74); the candidate was re-pinned to `48c6afe`, the flash change's merge.
The physical handoff's "What changed between `4410d45` and `48c6afe`" table names the scenarios that carry it, E01 to E03.
The rest of this document predates those slices and describes the build as it stood on 2026-10-02.

## Candidate Identity and Local Gates

Record `git rev-parse HEAD`, `git status --short`, `xcodebuild -version`, simulator
OS/build, test result bundles and device model/OS for every execution. A dirty-tree
result must name its source changes, not claim the base commit alone was tested.
Run `sh Scripts/validate-local.sh` for packages, document ZIP and unsigned builds;
the app README names separate optional navigation and StoreKit simulator gates.
The `.storekit` fixture is test-target-only, with a strict product preflight and
verified event barriers. No credentials or real purchases are required by CI.
CI configuration is prepared; only an actual green run can establish that gate.
The current checkpoint retains the repeated scrolled-setup accessibility
failure detailed in `accessibility-diagnosis.md`; unaffected software continues. Default audit success does not
waive the fresh-build largest-type failure or the UIKitToolbar runtime warning.
The controlled follow-up in `accessibility-container-diagnosis.md` reproduced
the actual app's default failure and isolated a default-only stack success, but
largest-text contrast survives the container and hard-edge counterfactuals.
No production accessibility correction or green CI claim is established by it.
`accessibility-viewport-diagnosis.md` subsequently rejects documented edge
suppression and a GeometryReader viewport wrapper (0/2 and 0/1 tests). Timestamped
geometry/video shows the audit size sweep moves the viewport before callbacks;
the wrapper still underlaps navigation chrome. It does not establish a framework
false positive. Actual-app default/largest light/dark gates remain failed or unproved.
`accessibility-physical-frame-diagnosis.md` proves genuine frame separation in a
padded minimal probe (all-category pass and twelve fully reachable rows), but its
actual-app countercheck fails: light 0/2, dark 1/2. The attempted production patch
is retained only as evidence, not an accepted correction. Capture instrumentation
adds latency, and the probe's navigation/entitlement state differs from production.
QA-13 remains failed; these results do not authorize a required-check exception.
The next `accessibility-observer-diagnosis.md` comparison fails at its first
prerequisite: capture-enabled padded probe passes, capture-disabled fails two
contrast findings while all twelve rows remain reachable and the viewport stays
separate. Navigation/Trial-label comparisons were not advanced. The instrumented
green result cannot establish an uninstrumented remedy; audit pose/timing and
shared-host load remain limitations. No new production change or acceptance.
The subsequent [real-app traversal](accessibility-traversal-diagnosis.md) matches
A/B settled title frames and reproduces Silent capture contrast in the first
scrolled `.all` without earlier audits. A records ten rows but five inset checks
fail; B times out before its row traversal at the effective 600-second bound.
This is incomplete diagnostic evidence, not a startup failure, native correction
or QA-13 pass. The original UI suite remains byte-identical; the additive test
patch and every failure are retained outside normal CI sources.
The [mechanics-only continuation](accessibility-traversal-progress-diagnosis.md)
reaches matching y400 poses and passes all ten A row checks. B's unfiltered audit
returns without issues, then seven rows pass before the unchanged 600-second
timeout. Its final three rows and completion record are absent. The pair remains
incomplete; no original failed gate is cleared and no production edit follows.
Repeated bounded condition queries remain in the diagnostic trace; additional
variants stopped under instruction 032. Physical scenarios remain deferred.
Instruction 033's [early-exit continuation](accessibility-traversal-early-exit-diagnosis.md)
then completes in 426.038 seconds: both ten-row traversals pass at exactly matching
y400 poses; B's unfiltered audit returns no findings. Only diagnostic loop exit
timing changed. This establishes that bounded readability/reachability path, not
the cause of prior failures or clearance of original sequential/assistive gates.
Production/original suites remain unchanged; QA-13 and physical gates stay open.
Instruction 034's [unchanged original matrix](accessibility-original-matrix-diagnosis.md)
then executes all four default/largest light/dark cases once: four failures,
seven findings, no skips/timeouts. Default names Movie Orientation sizing;
largest names scrolled description/Silent capture contrast and elementless command
contrast. All later navigation steps execute. Retained source, native videos,
trees and timings distinguish the earlier passing pair's configuration/history
and pose without establishing a user defect or analyzer cause. No original-test
or production correction, exception or acceptance follows. The report also names
remaining native fault-controller, race-instrumentation and coverage code work;
hardware deferral does not waive those preparable deliverables.

Instruction 035 delivers the first [receipt-harness checkpoint](../ReceiptScenarioHarness/035/README.md):
an isolated iOS target using production receipt coordination, media journal and
SQLite, explicit phase/re-entry controls and retained state/namespace inventories.
Native Security capability skipped on actual -34018 in the unsigned simulator;
the injected-store cases are labeled as such, never native Keychain acceptance.
The [remaining engineering inventory](../ReceiptScenarioHarness/035/remaining-engineering.md)
names missing exact Development/FIFO boundaries, export/privacy race tests and
broader native workflow coverage, with production interface impacts to review
before dependent edits. No production change, original-audit fix/waiver, physical
acceptance or implementation-ready claim follows. This report is repository-owned
no-mistakes handoff material, not a structured scenario import or a pipeline run.

Instruction 036's first [export/privacy checkpoint](../ExportPrivacyHarness/036/README.md)
adds source-bound native synthetic tests using existing public authorizer/writer
interfaces. It exercises failed/unknown/cancelled replies, verified-master cleanup,
acknowledgment-aware retries, paused export versus removal, stale private Movie
retirement and process re-entry. Completed external synthetic copies remain;
unknown replies do not establish exactly-once external writes. No PhotoKit or
Security request, production change, physical acceptance, audit waiver or release.
Exact Development observation and remaining fault/view coverage are subsequent work.

The independent populated-view continuation is recorded in
`Evidence/PopulatedJournal/037/README.md`: four retained UI scenarios and exact
state/print comparisons pass, plus three unchanged legacy workflow tests and an
unsigned device build. Actual views/renderer/repository use synthetic media,
injected read-only Trial and absent billing configuration. Empty Delete and early
cancel/separate Development, individual Instant reveal, original choice without
export, saved Darkroom edit/exact Reset/reopen and legacy Archive/Movie placeholders
have bounded evidence. Initial compile/selector failures and UIKitToolbar warnings
remain recorded. This is partial FR-06/07/08/16/18 evidence, not capture, Photos,
Keychain, physical backup, final rendering or accessibility acceptance.

The Development process-exit continuation is recorded in
`Evidence/DevelopmentProcessExit/036/README.md`: 33 actual macOS child exits across
all five Cameras and four representative iOS app exits, followed by explicit
production recovery/resume and exact native state/media comparisons. Existing
optional observers are used only in nonshipping targets; shipping code is unchanged.
Fixed treatment/retained masters/clips, individual Instant reveal, abandoned Work
cleanup and post-Discard Movie retirement/reassembly have bounded evidence. These
are ordinary observed process exits, not power loss, physical interruption,
backup/restore, full-capacity performance or final native-media fidelity acceptance.
Initial compile/fixture failures are retained; FR-06/16 and DEV/PRV/ARC-06/QA-03/11
remain partial. Exact commands and affected outcomes are in that source-bound report.

The capture-backend quiescence continuation is recorded in
`Evidence/NativeApp/capture-backend-quiescence-040.md`: `CapturedMediaFiles`
cleanup now treats a removed staging directory as empty and uses standardized path
comparison for same-directory committed-file cleanup. NativeAdapters package tests,
a targeted hosted iOS `AVFoundationCaptureBackend` unit class and the runtime
capture-recovery integration test pass. This is partial CAP-09/PRV/ARC-03/06
software evidence for synthetic staged media and an injected committer, not a real
camera callback, storage-pressure, physical interruption or hardware acceptance.

The Movie player/cache continuation is recorded in
`Evidence/NativeApp/movie-player-cache-042.md`: the populated Journal harness now
asserts initial Movie playback, surviving-clip playback after first discard and
no playback/export after the final discard, while the runtime test proves stale
assembled Movie retirement and reassembly from retained clips. This is bounded
synthetic software evidence, not player-instance lifetime, hardware codec
fidelity, PhotoKit/export race, background interruption or physical acceptance.

The full-capacity runtime continuation is recorded in
`Evidence/NativeApp/full-capacity-runtime-043.md`: FilmRuntime package tests now
cover full Disposable 27, 6x6 12, Instant 10 including the final print, Super 8
200 seconds and 16mm 165 seconds with sealed-before-development or individual
Instant reveal semantics and extra-capture rejection. This is synthetic
repository/processor evidence, not hardware capture timing, iPhone 11
performance, physical storage pressure or real-device full-capacity acceptance.

The Darkroom/player observation continuation is recorded in
`Evidence/NativeApp/darkroom-player-observation-044.md`: the populated harness
now reaches Contrast, CMY, Crop and non-gesture Dodge/Burn controls in the actual
Darkroom sheet, and a harness-only public UIKit/AVKit observer proves the initial
Movie player/item path is released, detached or replaced before successor
playback is accepted after Discard #1. This is simulator/synthetic software
evidence, not VoiceOver/Switch Control, all-category audit, approved render-range,
hardware playback-cache, PhotoKit, interruption or physical-device acceptance.

The permission and storage failure continuation is recorded in `Evidence/NativeApp/permission-storage-failures-045.md`.
Staging recovery, privacy tombstones and pending Trial saves no longer treat an existing but uninspectable path as absent, so they fail and retry instead of reporting empty or removed.
A denied add-only Photos status in the actual populated views now shows Photos guidance instead of storage advice and raw error text, and Settings shows readable permission states.
This is partial CAP-09/STO/PRV/QA-09 software evidence on macOS temporary directories and a simulator privacy revoke, not PhotoKit, device storage-pressure, Camera prompt or physical acceptance.

The `CaptureController` continuation is recorded in `Evidence/NativeApp/capture-controller-quiescence-046.md`.
Hosted tests drive the actual controller, backend, Trial owner and repository on a camera-less simulator, with Camera authorization injected through the existing protocol and the shipping default unchanged.
Four reproduced defects are fixed: Discard deleted another capture's unfinished save, an `open` still finishing a save started the session after Done, and late save events showed storage failure alerts during Delete Film and Resume Save.
The actual app now declines the real simulator Camera request at Load Film, loads nothing and shows Camera Off in Settings; a Keychain Trial failure no longer gives storage advice.
The iOS 26.2 hosted stage, which CI runs, exposed an abort in `SubscriptionController`'s `isolated deinit`; a plain deinit replaces it and all 16 hosted tests pass on 26.2.

`Evidence/NativeApp/darkroom-gesture-tint-047.md` adds a drawn dodge stroke in the actual Darkroom that paints without scrolling, renders and persists across relaunch.
It also fixes bottom-bar actions that ignored the green accent and showed system blue, and filled actions that were unreadable in dark mode (white on mint, 1.69:1, now 5.4:1).
These are simulator screenshots and synthetic touches, not device, assistive-technology or QA-13 acceptance; colors remain DEC-01 review defaults.

`Evidence/NativeApp/visual-sweep-048.md` reviews the actual screens in dark and light and the capture screen on iPhone SE, 13 Pro and 17 Pro simulators.
The shutter was below the fold on the smaller screens and declined-Camera guidance was a dead end; the shutter row is now pinned, status sits above the viewfinder with Open iPhone Settings, and filled Done buttons are readable in dark mode.
Reopening an existing Film's camera with the actual request declined is now covered in the actual views.

`Evidence/NativeApp/qa13-measurement-049.md` measures the original QA-13 findings as a person sees them.
The Super 8 segmented Movie Orientation titles did not follow Dynamic Type; a scalable choice replaces them and a new UI test asserts the growth.
Every other named element measures above WCAG when fully visible, the 16mm description falls below only under the iOS 26 scroll-edge band after scrolling, and several auditor findings do not match the measured rendering.
Firstmate kept those as retained QA-13 failures, with the band case as a documented exception; the original line-45 capacity check now asserts the load screen's own element. QA-13 stays failed.
This is partial CAP-08/09, PRV, DEV-05 and QA-09/13 software evidence, not a running camera, AVFoundation callback, physical interruption or device acceptance.

`Evidence/NativeApp/qa13-audit-exceptions-052.md` makes the original audit tests pass, under the captain's 2026-10-02 instruction to fix the red check.
The Movie Orientation choice swapped its buttons for a second copy when text grew, which the Dynamic Type audit flags, and it broke "Landscape" mid-word; one custom layout now keeps the buttons and stacks them only when they do not fit.
Xcode's Dynamic Type check then flagged different Form rows from run to run, and later correctly resizing text at other audit points (`Evidence/NativeApp/scroll-indicator-drag-053.md`), so by Firstmate's decisions no audit runs that type and `ContentSizeTests` measures every text element on the audited screens at all twelve sizes, failing on missing growth or clipping.
The audited scroll positions are now deterministic, and the one remaining contrast finding (the 16mm description under the scroll-edge band, 21.00:1 light and 13.94:1 dark at rest) is an exact exception, with tests proving any other finding still fails.
The automated simulator audits now pass; QA-13's device, assistive-technology and performance parts stay open.

## Required Native Manual Matrix

Use only captain-authorized devices and synthetic/private test media. The captain
deferred physical-phone work to manual v1 testing; this document does not authorize
installation, signing, purchases, device deletion, backup restoration or erasure.

| Gate | Required scenario and retained evidence | Current gap |
| --- | --- | --- |
| CAP-01...10 / QA-01,02 | Each Camera rear/front; asymmetric target proves mirrored preview and unmirrored saved output; all supported controls; deny Camera; interrupt call/lock/background; retry low-space and process kill. Record source/media hashes, saved capacity and Trial state. | No physical capture run. |
| DEV / QA-03 | Fill each exact capacity, prove no roll/Movie auto-reveal; confirm/cancel exact early waste; empty Delete Film; Instant final print; terminate and resume the same treatment/master. | Full-capacity repository/processor tests pass synthetically; app-model/native renderer tests are not device rituals, physical timing or termination proof. |
| DRK / QA-04,13 | Every applicable control, accessible point and gesture Dodge/Burn, exact Reset/export equality, independent photos, no Movie entry. Largest Dynamic Type, VoiceOver and Switch Control across populated screens. | Populated simulator now covers actual Darkroom controls and non-gesture Dodge/Burn; exact Reset/reopen was already bounded. At the default text size the last Dodge/Burn row rests in the bottom bar's edge band until scrolled (045 observation). Gesture drawing, assistive technologies, all-category audits, physical Dynamic Type and approved ranges remain open; medium applicability/ranges remain DEC-04/11. |
| STO / QA-09 | Independent developed/original exports; denied/restricted add-only permission, failed Photos write/retry; decode/hash masters before cleanup; inspect real Photos output; no sealed or automatic exports. | Simulator denied add-only status reaches Photos guidance without a write; PhotoKit execution, restricted/limited states and actual device low-storage paths untested. |
| MOV / PRV / QA-11 / ARC-10 | Both final orientations, opposite-orientation borders, chronological cuts, native cadence/color/HDR/codec fidelity, optional cleared music; Discard during playback/export and reopen; no stale asset or deleted clip returns. | Runtime stale-Movie retirement, populated final empty-Movie UI and public AVKit player/item retirement after first Discard pass synthetically; hardware fidelity/music/export/background/cache-internals acceptance absent. |
| BIL / ARC-09 | Approved monthly/yearly products, cancellation/pending/renewal/expiry/restore; offline after one online sync; finish/develop/edit/export existing Films after expiry. | Local fixtures pass separately from any authorized StoreKit sandbox/device execution. Live setup and DEC-02 are absent. |
| TRI / ARC-11 | Pinned Keychain procedure, offline activation/first save failure windows, zero-save delete/replacement, used delete/reinstall, two-device restored Trial coexistence. | Hardware untested. `../TrialKeychainProbe/2026-10-01-production-receipt-integration.md` records the production correction to historical D3, raw-status/read tests, native Journal integration and production-owner process exits. Complete pending media precedes one receipt/consumption item, then once-only projection. Injected survival and process-exit checks do not prove physical retention, power-loss ordering or restore. A marker-only probe cannot accept this protocol. |
| ARC-08 / QA-13 | iPhone 11 iOS 26 capture-to-save and full-roll/Movie Development timings, interrupted resume, peak memory, thermal/storage-pressure behavior. | No measurements; DEC-12 budgets are proposals only. |
| ARC-12 / QA-15 | Authorized two-device large-Film backup/restore, sealed/revealed state, edit recipes, Movie assets and independent Trial; older backup after deletion. Record backup size and reappearing objects. | No authorized restore performed. |

## Assets and Apple Configuration

Subsequent 036 Development preparation is linked in
[Development observer evidence](../DevelopmentObserver/036/README.md). The shared
runtime gains a default-absent observer at five existing phases; no shipping
configuration installs it. The report binds actual tests/builds and initial
fixture failures to source, and distinguishes recovery after joined cancellation
from untested process death, restore and physical media fidelity. No acceptance
checkbox, QA-13 exception or release authority follows from this preparation.
The separate [receipt FIFO follow-up](../ReceiptFIFO/036/README.md) records one
package and one hosted pass using the existing internal count, single possible
new queue entrant at each step, real deletion and injected-memory receipts only.
It leaves the original 035 request-before-release limitation and hardware gates
intact; no new public queue-observation API or production source change.

- DEC-01: final app name/copy, screenshots and metadata are not approved; the app icon
  was decided on 2026-11-21 ([083](app-icon-083.md)).
- DEC-04/11: provisional render presets and controls require actual Camera-quality
  review. Do not label them authenticated simulations or silently approve ranges.
- DEC-05: no production sample photos/movies or instrumental audio is cleared.
  Before bundling each asset retain source, author, license text/hash, acquisition
  date, redistribution/export rights, attribution requirements and approval. Music
  must permit inclusion inside a user's exported Movie, not just in-app playback.
  Synthetic test fixtures must not be shown as production Camera samples.
- DEC-02: production product IDs, prices, offers and refund/revocation product
  policy remain absent. Test fixture prices are not recommendations. No Apple
  account, App Store Connect or billing configuration change is authorized.
- PRD open question 7 (section 18; Journey 3): whether a lapsed subscriber who never used the Trial still gets the Trial Film is open, pending the captain.
  `TrialCoordinator.load` owns the decision and keeps the existing behavior as a provisional default: an expired subscription with an unused Trial loads the Trial Film.
  The FilmRuntime and local StoreKit tests assert that default only; they do not settle the question.
- DEC-13: support/privacy URLs, approved policy copy, App Review contact/material,
  privacy declarations, age rating and signing/provisioning need their real owners.
  App requests only Camera and Photos add-only. Audit the final binary and Apple
  disclosures; do not infer store-review approval from source strings.
- DEC-14: approve TestFlight/interview learning targets without adding analytics
  or autonomous telemetry. No automatic upload of media or diagnostics.

## Support and Recovery Draft

Saved Films stay in this app's local storage and may be included in iOS device
backups. Immerse has no media server or app-managed recovery service. A Photos
export is a flattened copy, not a restorable Film or edit history. Exports cannot
be recalled by Discard/Delete Film; restoring an older iOS backup may bring back
removed captures or an entire deleted Film. The device-only Trial record does not
migrate with restored Films. Do not promise recovery without an available backup.

For save/development/export failure, preserve the Film and private staging, record
the visible error, check storage and retry through the app's recovery path. Do not
advise deleting/reinstalling as a first-line recovery step: it destroys local media.
Do not ask a user to provide personal media, Keychain data or Apple credentials.
Any optional support diagnostics require explicit consent and redaction.

Recovery containment for this candidate is the isolated branch and no exposure.
Privacy tombstones retire app-controlled files and stale Movie versions; earlier
device backups and Photos copies remain outside that current-store removal. A
code rollback is not proof of a reversible media migration. Preserve master/source
files and validate any future migration before distributing it.
