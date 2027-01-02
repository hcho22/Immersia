# Native Film Journal Candidate

Open `Immersia.xcodeproj` in Xcode 26.5. It is generated from `project.yml` with
`xcodegen generate --spec App/Immersia/project.yml` from the repository root.
Production dependencies are local Swift packages and, for v2's Host sign-in, Clerk's
iOS SDK (`ClerkKit` 1.7.3, from Swift Package Manager). No browser prototype code,
sample-library fixtures, review controls or imports are included, and a build without
the server configuration below never reaches a network service.

The [physical validation handoff](../../Evidence/NativeApp/manual-validation.md)
pins the current candidate and provides future Xcode build/run steps for
HC_iPhone13 (iPhone 13 Pro, iOS 26.6.2), scenario evidence requirements, the full
receipt fault matrix and missing hardware/authority. Physical work is still
deferred; the app is not ready for v1 sign-off.

## Build and Test

From the repository root:

```sh
sh Scripts/validate-local.sh
IMMERSIA_SIMULATOR_UDID=<task-owned-ios26.5-uuid> IMMERSIA_STOREKIT_SIMULATOR_UDID=<task-owned-ios26.2-uuid> sh Scripts/validate-local.sh
```

The first command runs all package tests, compares the documents ZIP, and builds
the app for simulator and generic device without signing. The optional second
command also runs the native UI and local StoreKit tests on dedicated simulators.
Do not use a physical-device identifier. Tests never require Apple credentials,
real purchases, services, or a connected phone. XcodeGen is required only after
changing project configuration; the generated project is committed for CI.
The gate also checks that every intake task ID has an evidence-map row and that
the acceptance companion's clause records and invariants are all present.
Coverage is not acceptance. UI audits include the largest
Dynamic Type size and scroll to the title and Load Film command, and every Camera's
Load screen at the smallest size, where the hit-region check once flagged the Film
title field as too small to tap. `ContentSizeTests` asserts that field's frame is at
least 44 points tall at all twelve sizes, which the audit alone does not enforce
(`Evidence/NativeApp/title-field-hit-area-056.md`). The audits' only accepted
findings are the exact, measured entries in `UITests/AuditExceptions.swift`.
Text sizing on every audited screen is measured by `ContentSizeTests` at all twelve
sizes instead of the Dynamic Type audit, which is not run
(`Evidence/NativeApp/qa13-audit-exceptions-052.md`). The script runs the
`JournalFlowTests` accessibility audits, `MovieCapacityUITests`, with its
populated Journal card contrast audit, `FilmStockUITests`, with its Film Stock
Load Film audit, and `LowStorageUITests`, with its low-storage warning audits,
a second time with the simulator set to dark appearance; for
other dark coverage, including `ContentSizeTests`, set
`xcrun simctl ui <task-owned-uuid> appearance dark` before the UI run, then restore
its appearance. Do not infer dark coverage from an `AppleInterfaceStyle` launch
argument or `XCUIDevice.shared.appearance`; neither changed the observed pixels.

## Server Configuration (v2)

v2 Stage 1 adds Hosts' sign-in through Clerk, Immersia's server on Convex and the picture upload path (`Backend/README.md`), and Stage 2 adds Group Films: hosting, joining by link or QR code, shooting the event's Camera offline, Development on the phone, the upload queue and the album (`Sources/GroupFilms.swift` and the `Group*` views; `Evidence/NativeApp/v2-stage2-events-085.md`).
All of it is off unless the Mac that builds has a server configuration, which git ignores: Debug builds read `Config/Server.local.xcconfig`, for the development services, and Release builds read `Config/Server.public.xcconfig`, for the public ones (`Backend/SETUP.md`, step 11).
Without the file, `Config/Server.xcconfig` leaves every value empty, and `Config/check-server-settings.sh` stops a Release build that names a development service and a signed archive that lacks a value.
`bash Scripts/setup-v2-services.sh` sets up the real services with the captain and writes it (`Backend/SETUP.md`, "The guided script"); by hand, copy `Config/Server.local.xcconfig.example` and fill it in from `Backend/SETUP.md`: the Convex deployment's address, Clerk's publishable key, the join host of a Group Film's link, the support address, and the v2 entitlements (Sign in with Apple, push, Declared Age Range and Associated Domains).
With it, Start a Film offers **Host a Group Film**, the Journal lists the Group Films this iPhone takes part in, a Group Film's link opens the app at its Join Confirmation, Settings shows the Account with **Sign Out** and **Delete Account** once signed in, and a Debug build's Settings shows **Server checks** for Stage 1's iPhone proofs (`Evidence/NativeApp/manual-validation.md`, section V).
Without it, the app is the v1 app: no Group Film, no Clerk, no request to any server.
A missing or malformed value counts as no file, including a publishable key Clerk cannot decode, such as the example's `pk_test_REPLACE_ME` (`ServerConfiguration` in `Packages/ImmersiaServer`).
Screen tests open the hosting screens with a stand-in server and sign-in, a Debug build launched with `-ImmersiaDebugHosting signedOut` or `signedIn` (`Sources/DebugHosting.swift`), and Group Films with a stand-in for the event functions, `-ImmersiaDebugGroupFilm open` or `revealed`, opening a link with `-ImmersiaDebugJoinLink <url>` and failing the first readings of the Roll balance with `-ImmersiaDebugFailedBalanceReads <count>` (`Sources/DebugGroupFilms.swift`); the Release check holds them and Server checks out of Release.
A Group Film's page left open asks the server again by itself when the event opens, ends shooting or reveals, and only the server's answer turns it (`GroupFilms.askAtTheTurn`; `Evidence/NativeApp/event-page-turns-138.md`).
A revealed album that does not come is asked for again the same way, and what the Host is reading stays in place as the page changes above it.
Each Group Film picture is checked for nudity on the iPhone before it can be sent (V2-FR-75, ADR 0041), with the model in `Sources/Resources/PictureCheck.mlpackage`; `Sources/PictureCheck.swift` holds the cutoff and the check's version, and `Probes/PictureCheck/README.md` says where the model came from and what scores it is held to.
`-ImmersiaDebugGroupFilm held` and `revealed-held` open a Debug build on a picture held back, before and after the reveal, and with `-ImmersiaDebugPictures <path>,<path>` the picture files named are taken as its guest's and the real model checks them.
An event Roll is a Film in the Group Films' own store, apart from personal Films, whose Trial store refuses every use, so a Roll never touches the Trial.
The store is under `Application Support/GroupFilms`, or in the App Group's container where the build names an App Group (`IMMERSIA_APP_GROUP`), which is the folder the mini-app shares.
A Release build, which talks to the public services, keeps its own in `GroupFilmsPublic` beside it and Clerk's session under its own Keychain service (`ServerServices`).
The pictures of a revealed album that were opened are kept as viewing copies in the app's Caches (`AlbumCopies` in `Packages/ImmersiaServer`), in no backup, up to 200 MB, and are deleted as soon as the album no longer lists them or the event, or its person, leaves the iPhone, when the app is opened a week or more after the album last was, and while the iPhone has less than 2 GB free (`Evidence/NativeApp/album-pictures-kept-128.md`).

## The Mini-app (v2 Stage 3)

Stage 3 adds the mini-app, an App Clip (`ImmersiaClip` in `project.yml`; `Evidence/NativeApp/v2-stage3-miniapp-086.md`).
It builds the full app's own Group Film sources with the `APPCLIP` compilation condition and its own files under `Clip/`; it links no sign-in SDK and leaves out the Journal, the catalog, Settings, the subscription and hosting.
A guest's Group Films are kept in the App Group folder both apps open (`GroupFilmsFolder` in `Packages/ImmersiaServer`), and the mini-app's guest identity in its own Keychain item that the full app reads, so installing the full app finds the same place, Roll, pictures and upload queue.
Three schemes build it:

- `Immersia` is the app alone, as before; every existing test and every v1 build uses it, and it never builds, signs or carries the App Clip.
- `ImmersiaClip` is the App Clip by itself, with its screen tests (`ClipUITests`), which open it by an event's link against the Debug stand-in server; run from Xcode, set its `_XCAppClipURL` to a link.
- `ImmersiaWithClip` is the app with the App Clip inside it, which is what is archived once Stage 3 is proved; it needs the App Clip's App ID, the App Group and the two entitlements files of `Backend/SETUP.md`, step 1a.
  App Store Connect refuses a build number it already has, so raise `CURRENT_PROJECT_VERSION` in `project.yml`, which the app and the App Clip share, and regenerate the project before each upload.

`sh Scripts/verify-app-clip-size.sh` archives `ImmersiaWithClip` unsigned, thins it as the App Store does and fails when the App Clip is over its budget under Apple's 15 MB cap; validation's `app` part runs it and the App Clip's screen tests.
The Host's switch for the view-only web album is on the event's page after the reveal; the join page and the web album themselves are `Backend/worker`.

## Product Configuration

The v1 subscription's live product IDs and prices are intentionally unconfigured. Supply the Info.plist
keys `ImmersiaMonthlyProductID` and `ImmersiaYearlyProductID` only after approved
Apple setup and DEC-02 decisions. The adapter validates a monthly and yearly
auto-renewable subscription in one group. UI displays only StoreKit's localized
prices, verifies transactions, handles pending/cancelled/error states, observes
updates and restores only after the user requests it. Existing Film operations
never depend on a current subscription. No app-maintained paid Boolean is trusted.

Debug builds alone add the captain-requested testing unlock (`Sources/TestingUnlock.swift`, under `#if DEBUG`).
It starts on, loads every Camera as a subscription Film without touching the Trial record or StoreKit, and shows **Testing unlock - Debug build** on the Load Film and Subscription screens.
Settings > Debug testing turns it off for Trial and plan checks; the choice persists on the device.
It appears only when the scheme's Run action uses Debug.
`Scripts/verify-release-excludes-testing-unlock.sh`, run by the local validation script, fails if Release contains it.

Debug builds alone also preview each saved capture (`Sources/DevelopedPreviews.swift` and FilmRuntime's `PreviewDevelopment`, both under `#if DEBUG`), at the captain's request of 2026-10-21.
While **Develop at once - Debug build** is on in Settings (on by default; `-ImmersiaDebugDevelopedPreview NO` turns it off for one launch), every photo of the 6×6 and the Disposable and every clip of the 16mm and the Super 8 shows developed on the shooting screen, marked **Debug preview**, as soon as it is saved.
Those four Cameras' shooting screens show **Develop at once** with a hammer beside **Done** for as long as the switch is on, so its state shows without opening Settings.
It renders through Development's own code with the treatment Development will assign, so a preview is the developed master or Developed Clip; a movie clip keeps its captured sound, while the Developed Movie can replace it with a Soundtrack.
Every capture develops, one at a time in the order it was saved, and each preview takes the card from the one before as it is ready.
The roll stays sealed and develops as before, the Instant is unchanged, and previews live only in the app's Caches folder, removed once nothing shows them, when the roll develops, when the Film is deleted, when the switch is turned off and at launch.
The same Release check fails if Release contains any of it.

In every build the app prepares the saved captures of the Roll or Movie Film whose Film screen was opened last (`Sources/DevelopmentPreparation.swift`, ADR 0038), so Develop Film has little left to do.
It works at low priority behind the camera, a Group Film's too, shows nothing, and waits while the iPhone is hot, in Low Power Mode, short of free space or away from Immersia.
A reading of less than 2 GB free gives back everything it prepared, for every Film.

The app warns before captures and Development while the iPhone has less than 2 GB free (`Sources/LowStorage.swift`), and stops nothing.
A Debug build launched with `-ImmersiaDebugFreeSpace <bytes>` reads that many bytes free instead of the iPhone's own, and any other value, such as `unreadable`, is a reading that fails; screen tests and screenshots use it, and the same script fails if Release contains it.
Launched with `-ImmersiaDebugLoadedFilm <Camera id>` and an empty Journal, it loads a Film in that Camera as the Load screen would, for the screen tests that begin after Load Film.
`Sources/PrivacyInfo.xcprivacy` declares the free-space reading, as Apple requires, with the data the app collects; the App Clip has its own in `Clip/Resources` ([`Privacy/README.md`](../../Privacy/README.md)).

The test target alone bundles `Tests/Fixtures/LocalSubscriptions.storekit`.
Its prices and product IDs are synthetic test data, never live recommendations.
The local StoreKit fixture failed to activate on iOS 26.5, matching an Apple-known
StoreKit Test issue. Billing execution uses iOS 26.2 separately from navigation;
fixture preflight prevents fallback to purchase or restore without test products.
This environment split does not skip the required billing assertions.

The unsigned simulator may reject Keychain queries. That does not prove anything
about iPhone Trial behavior: browsing remains available, activation fails closed,
and Settings reports the actual status. Do not add a simulator Trial bypass.
Physical-phone installation, Keychain probing, delete/reinstall and restore are
deferred to captain-directed manual testing; no device action is authorized here.

`TrialCoordinator` is the single capture/recovery/Trial-start/whole-Film-deletion
owner. Complete verified pending media precedes one Keychain receipt/readback and
idempotent SQL projection. Launch recovery finishes before presenting capacity;
unresolved saves remain visible as pending and can be retried or privately deleted.
Never replay native staging during an active recording. See
`Evidence/TrialKeychainProbe/2026-10-01-production-receipt-integration.md` for exact
fault/native-app gates, historical D3 migration and still-unaccepted hardware limits.

## Provisional Choices and Limits

SwiftUI, raw SQLite and local package boundaries are reversible baseline defaults,
not a newly approved DEC-03.
The captain decided the Darkroom's ranges, the export sizes and formats, the Instant's question about each print's original and that a soundtrack can be changed later on 2026-10-13 (`Evidence/NativeApp/darkroom-export-decisions-060.md`).
His phone feedback of 2026-10-26 (`2026-09-29-film-camera-experience-v1/2026-10-26-film-camera-experience-v1-prd-phone-feedback.md`) moved that question to once after the Instant pack's last print, gave new Super 8 and 16mm Films recorded sound, and changed the Darkroom: Dodge/Burn removed, Crop renamed Adjust with quarter turns and straightening, and Saturation and Vignette added within new limits.
The same day, after a study of preserved 1970s prints, he chose the Instant's contrast, which a Film loaded since develops with as treatment version 4 (`film-look-4`), its print-to-print variation unchanged, and each toner's range, from the untoned print to a strength of 1 (`Evidence/NativeApp/instant-study-and-toning-061.md`).
On 2026-10-30 he gave the Instant the Disposable's flash switch and a flash look of its own, a brighter subject and dark background, which a Film loaded since develops with as treatment version 5 (`film-look-5`) (`Evidence/NativeApp/instant-flash-082.md`).
On 2026-12-21 he chose that bright light sets the Disposable's exposure, on every open Film, and that its look prints brighter, which a Film loaded since develops with as treatment version 6 (`film-look-6`) (`Evidence/NativeApp/disposable-daylight-098.md`).
His own sample shots, instrumental licenses, measured budgets and launch approval remain open.
`Sources/Resources/MediaCatalog.json` configures rights-verified bundled Camera
samples and instrumentals. It holds only the introduction's eight pictures, made from
one CC0 photograph (`Evidence/NativeApp/introduction-089.md`), which a Group Film's
Preview also shows until its Camera has samples (2026-12-31), and the App Clip's own
`Clip/Resources/MediaCatalog.json` none, until he supplies his shots and a license
allows a soundtrack inside exported Movies, so no synthetic sample or unlicensed
music is exposed. See `Packages/MediaCatalog`
and `Evidence/NativeApp/2026-10-01-media-workflows.md` for configuration, retained
audio/license recovery and tests. Chemical toning is offered only on black-and-white
6×6 prints, whose Film Stock makes their print process silver gelatin
(`Evidence/NativeApp/prd-2-slice-3-film-stock.md`). No fixture is displayed as a real
Camera sample. Remaining acceptance gaps and manual procedures live under
`Evidence/` and the canonical requirement map.

The app requests Camera at explicit Load Film/Open Camera, microphone access the
first time a new Super 8 or 16mm Film opens its shooting screen, and Photos
add-only at explicit export. The microphone records sound only during movie
clips on new movie Films; older stored movie Films stay silent and never prompt.
It never requests location or photo-library reading.
PhotoKit exports cannot be recalled. Older iOS backups can restore removed media.
The historical SQL-before-Keychain Trial window has a software correction in the
production receipt report above. Cross-store power-loss, device retention and
two-phone restore remain unaccepted; a software correction is not hardware proof.

For private synthetic populated UI testing, use the separate target and commands
in `Probes/PopulatedJournalHarness/README.md`. It compiles the production views but
is not shipped, does not test capture/Trial, and adds no production fixture hook.
Set `IMMERSIA_WORKFLOW_SIMULATOR_UDID=<task-owned-uuid>` to include those tests in
the validation script. CI prepares all three simulator test selections; no CI
pass is claimed until the pipeline observes it.
