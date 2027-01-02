# Final Software Candidate Gate 050

**History of the earlier candidate.**
Since 2027-01-01 the manual iPhone candidate is commit `fce1e00531ac973ce29384eed601a2f10ed50757`, kept under the tag `testflight-build-6`, pinned in [manual-validation.md](manual-validation.md) under "The Candidate"; from 2026-12-31 to 2027-01-01 it was `4f3ad966c947ca46623efcce95cc328405094453`, from 2026-12-31 (earlier that day) it was `7262fd937ad6ba26a347d1b3f81f25a9d0a09381`, from 2026-12-31 (earlier that day) it was `e34336a5571b0ac7dff1b2a0546359b34ab27fe1`, from 2026-12-25 to 2026-12-31 it was `92e86711af6a47548170f732654e5f55ec6de3bb`, from 2026-12-24 to 2026-12-25 it was `68d4f8337eeb4c9614f1dec16bbef501ad6ed2c9`, from 2026-12-23 to 2026-12-24 it was `6938841ea61071b0e134073745b18add60cd39f7`, from 2026-12-22 to 2026-12-23 it was `29e05ec446bbb98c4eca4ea8c20754fd1e3c751c`, from 2026-12-21 to 2026-12-22 it was `0bae0133c61f74c9915c010abac2560e7d0bddce`, from 2026-12-18 to 2026-12-21 it was `d4a4a71ad671697267f7e4ffc6cc9d049f3d2704`, from 2026-12-17 to 2026-12-18 it was `fce361c2eb40307041e8c573b5a0ed6a0647ff76`, from 2026-12-16 to 2026-12-17 it was `162ff3ea27ae44f80ff76419b40ab5195a83d455`, from 2026-12-15 to 2026-12-16 it was `d2709254cd3e135dfaa1440c1a64bdbe9bf02cce`, from 2026-12-14 to 2026-12-15 it was `637f624cd27b4a061ddfa4f25e3c761137fd07e6`, from 2026-12-04 to 2026-12-14 it was `e154d71c622c1870d253e2a878706defd8d94119`, from 2026-12-02 to 2026-12-04 it was `26f33c7baef82b2a73d0d15e16af5c231d4bf65c`, from 2026-11-01 to 2026-12-02 it was `48c6afe5c5b83a10c9f689c3ced79101f621d746`, from 2026-10-30 to 2026-11-01 it was `4410d458e5d8fd0024b1cca359e140d2d708a699`, from 2026-10-29 to 2026-10-30 it was `25fdec1fd5617246da4612a1f817253796eb5d90`, from 2026-10-28 to 2026-10-29 it was `d5fd1af83c1fa0be8a1ead5b1b2cab48bad97130`, from 2026-10-20 to 2026-10-28 it was `8a104e1e75dd49bae6c6e9705fab8da1793f8dda`, from 2026-10-19 to 2026-10-20 it was `d1ce143b1ec43a37bd4f979e0454e4841787af8d`, from 2026-10-19 (earlier that day) it was `d348d99d50fb99cba9852c29d576739b06f1f8c3`, from 2026-10-18 to 2026-10-19 it was `3a008ba3f6701dd2130e6d1219f724a58670f1b9`, from 2026-10-17 to 2026-10-18 it was `79a1b1c629e9158c475057513280d097c6512acc`, from 2026-10-15 to 2026-10-17 it was `771d5e2514165c04c384f5c7f6d8967af941dace`, from 2026-10-14 to 2026-10-15 it was `38792bb3f76472860e1da8a702c78bee20f2b444`, and from 2026-10-13 to 2026-10-14 `5c3a217bd7d9b84b629dab912cbcda038aeff62d`.
This file is the record of the gate as it ran on `71391e4` on 2026-10-02 and is kept as it was written; nothing below describes the current candidate.

Candidate: `71391e483a80f3df38d995f5320c8a77c17cef61` on `fm/immerse-v1-implementation`.
App sources last changed at `bd9594a`; `71391e4` changes only the line-16 assertion in `JournalFlowTests`.
The gate started at `fd645f8` with a clean tree (`final-candidate-050/head.txt`, `status.txt`).
Its package, probe, requirement-map, ZIP, unsigned-build and populated-harness stages ran on that source, which is identical to the candidate except for the one UI test line.
The line-16 change was committed while the harness stage ran, so the UI and iOS 26.2 hosted stages compiled the candidate itself; the shifted audit-helper line number (129) in their results confirms it.
Environment: macOS 26.6.2 (25G83), Xcode 26.5, Swift 6.3.2; owned iPhone 17 Pro simulators on iOS 26.5 (23F77) `AA6AD12A-9D0E-4948-ABD2-760AA97B6A60` and iOS 26.2 (23C54) `A5825795-2E74-49C8-BC64-A5CDCB27AF8B`.

This is a software gate on simulators and macOS.
It is not physical capture, PhotoKit, Keychain, StoreKit sandbox, backup/restore, iPhone 11 timing, assistive-technology or release acceptance; those remain in `manual-validation.md`.

## Commands

```sh
IMMERSE_WORKFLOW_SIMULATOR_UDID=AA6AD12A-9D0E-4948-ABD2-760AA97B6A60 IMMERSE_SIMULATOR_UDID=AA6AD12A-9D0E-4948-ABD2-760AA97B6A60 sh Scripts/validate-local.sh
xcodebuild -quiet -project App/Immerse/Immerse.xcodeproj -scheme Immerse \
  -destination 'platform=iOS Simulator,id=A5825795-2E74-49C8-BC64-A5CDCB27AF8B' \
  -derivedDataPath DerivedData/ValidationSimulator -resultBundlePath DerivedData/StoreKit-final-20261002T050640Z.xcresult \
  -only-testing:ImmerseTests -test-timeouts-enabled YES -maximum-test-execution-time-allowance 120 CODE_SIGNING_ALLOWED=NO test
```

The validation script stops after a failing UI stage, so its StoreKit stage was run separately with the same command it uses.

## Outcomes

| Stage | Outcome |
| --- | --- |
| Requirement map | 122 intake IDs, 72 clauses, 9 invariants. |
| Package tests | All passed: FilmDomain 13, MediaCatalog 4, RenderFixtures 2, RenderCore 11, FilmPersistence 25, NativeAdapters 24, CapturePipeline 6, EntitlementCore 12, FilmRuntime 43 (140). |
| Study and process-exit probes | TrialCommitStudy 17 and DevelopmentProcessExit 3 passed; AssetReviewGenerator built. |
| Documents ZIP | 25 entries, content comparison passed. |
| Unsigned app builds | Generic simulator and generic device builds passed. |
| Populated harness (`Populated-20261002T045259Z.xcresult`) | 12 of 12 passed. |
| Production UI (`Validation-20261002T050114Z.xcresult`) | 4 tests: the Movie Orientation scaling and declined-Camera tests passed; both corrected capacity checks passed; the two original audit tests failed only on retained QA-13 findings (Dynamic Type on Movie Orientation, Portrait and Landscape; two 16mm contrast findings). Script exit 65 from this stage. |
| iOS 26.2 hosted (`StoreKit-final-20261002T050640Z.xcresult`) | 16 of 16 passed: 6 CaptureController, 6 Journal and 4 local StoreKit tests. |

QA-13 remains failed, by Firstmate's decision, with the evidence in `qa13-measurement-049.md`.
CI configuration is unchanged and will report the same UI-stage failure; no CI run has been observed.

| Artifact | Hash |
| --- | --- |
| `Validation-20261002T050114Z.xcresult` | `342063dc04f5a50bc487324146de2be1d815fb04abfb6fbfa8bc2933396816ce` |
| `Populated-20261002T045259Z.xcresult` | `2bda07245b78d46bda39820b8e3e66de0d26df5ea04f7a668f8e2f373c72f29a` |
| `StoreKit-final-20261002T050640Z.xcresult` | `02765e2a4d4f3da7c8343653392ab7cf2d0505842019c6ccc39c4c2ac5ee9699` |

Hashes are the SHA-256 of sorted per-file SHA-256 lines inside each bundle.
