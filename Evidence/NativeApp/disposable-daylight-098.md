# The Disposable in Daylight (098)

The captain reported: "for disposible camera, shooting at daytime, the sky is over blown. we need to revisit how the profile set up."
On 2026-12-21 he chose two changes, recorded in [ADR 0036](../../2026-09-29-film-camera-experience-v1/adr/0036-the-disposable-exposes-for-bright-light-and-prints-brighter.md): bright light sets the Disposable's exposure, and its look prints brighter for Films loaded afterwards.
This is software and render evidence only.
The simulator has no camera, so no picture has been taken by the new rule; SK01 in [manual-validation.md](manual-validation.md#sk01---a-sunny-sky-and-a-dim-room-on-the-disposable) is the check on a real iPhone, and the captain accepted merging before it.

## Why the sky was lost

The Disposable held one light value, EV 12, for every scene (`capture-behavior-prd2-slice2.md`), which suits open shade.
Full sun is near EV 15, so the sensor took about eight times too much light and the sky was already white in the saved capture.
The developed look runs after that and only turned the white to cream; nothing in Development could bring the sky back.
The viewfinder meters automatically, so it still showed a good sky.

Two iPhone raw files taken in full sun, at EV 15.4 and EV 14.95 by the exposure each iPhone recorded, show it.
Each was developed twice with Core Image's raw filter, at the exposure the iPhone chose and at the one EV 12 would have given, and then with the app's own Development.
The mean color of the sky, red, green and blue from 0 to 255:

| Scene | EV 12, version 5 (before) | The iPhone's exposure, version 5 | The iPhone's exposure, version 6 (now) |
| --- | --- | --- | --- |
| Lake, the top 42 percent | 243, 240, 233 | 143, 164, 193 | 169, 197, 219 |
| Coast from the air, the top 27 percent | 244, 239, 233 | 150, 180, 204 | 178, 213, 228 |

These are older iPhones' files and the exposure is simulated, so they show that the light at the shutter decides the sky, not that a new iPhone chooses as well.

## What changed

- **The exposure rule** (`Packages/NativeAdapters`).
  - `FixedExposure.holds(sceneEV100:)`: a scene dimmer than EV 12 holds the fixed exposure; one at EV 12 or brighter, or with no usable reading, keeps the phone's automatic exposure.
  - `SceneLight.settledEV100` reads the automatic exposure at the shutter and looks again every 20 ms while it is still moving, for half a second at most, then uses the reading as it stands.
  - `AVFoundationCaptureBackend.capturePhoto` asks both before it holds anything. The held exposure keeps `photoQualityPrioritization = .speed`, which AVFoundation needs for a custom exposure; the automatic one keeps the default.
  - After a held exposure the lens still reports the held values for a moment, so a reading equal to them counts as moving and a second picture taken at once does not read the first one's exposure as the scene's light.
  - Both cameras follow it, on every open Disposable Film, a guest's included, since how a Camera exposes is never locked with a Film.
- **The brighter print** (`Packages/RenderCore`), treatment version 6, `film-look-6`.
  - `ColorEmulsion.printGain`, 1.8 on the Disposable and 1 everywhere else, opens the middle tones in linear light and leaves white where it is (`L` becomes `gL / (1 + (g - 1)L)`), so it cannot lose a sky the capture kept.
  - With it the Disposable's contrast goes from 1.1 to 1.25, saturation from 1.1 to 1.2 and the green layer's share of blue from -0.05 to 0.08, which leans the sky to cyan and not to violet; black goes from 0.015 to 0.01, so the deepest black stays inside ADR 0013's limit.
  - Grain, lens, flash and every other value are the same, and so is every other Camera and Film Stock.
  - `FilmLook.disposableVersion5` keeps versions 3 to 5's Disposable. A Film loaded before this build records its own version and keeps that print.
- **What a new Film records**: `CameraCatalog.treatmentVersion`, "film-look-6". A Group Film records the version the Host's phone sends at Load Film, which is the same value from the Host's app.
  `CameraPackageVersion` in `Backend/convex/lib/versions.ts` moves with it, but only labels the server's own proof events; changing it changes no Group Film.
- **Words**: Load Film says "no exposure control" where it said "fixed exposure"; the note on a lens that cannot hold an exposure says "Dim scenes come out brighter on this lens" where it said "Fixed exposure unavailable on this lens"; the product site's chip says "Point and shoot".
- **The introduction's and the site's Disposable picture** is developed again with version 6, from the same photograph (`introduction-089.md`).

## What the brighter print costs

Measured on flat gray patches and on the board's scenes, version 5 against version 6:

- Flash-lit faces and skies are paler.
- Grain is finer where the picture is bright, since bright tones are printed closer to white, and nearly the same where it is dark: 5.65 levels where it was 7.21 on middle gray, and 9.98 where it was 10.05 in deep shadow.
- A dim scene is very slightly lighter: a room darkened by four stops averages 42 levels where it was 38.

The captain was shown these costs beside the pictures and approved the look on 2026-12-22: "Use the brighter look".
The approved board is [Evidence/AssetReview/looks/disposable](../AssetReview/looks/disposable/index.html), with the earlier print beside it.

## What stays as it was

The other four Cameras, the 3:2 crop, focus, flash, the viewfinder, the low-light cue and its threshold, and every picture already saved.
EV 12 and the half second are provisional until SK01 has run.

Reverting: once a build with version 6 has shipped, a build that does not know `film-look-6` refuses to develop the Films loaded with it, so a wrong print is put right by a version 7 with version 6 kept.

## Outcomes

Run on 2026-12-22 with Xcode 27.3 and an iPhone 17 Pro simulator on iOS 27.2:

- `NativeAdaptersTests/CaptureBehaviorTests`: the rule at full sun, at EV 12 exactly, on a dull day, in a dim room and with a failed reading; the reading that settles; the half-second limit. Each of the three tests fails when its behavior is broken and passes ten times in a row with it.
- `RenderCoreTests/FilmLookTests`, `InstantVersionTests` and `FilmStockRenderTests`: version 6 changes the Disposable alone, versions 3 to 5 keep the darker print value for value, and a kept blue sky stays blue and below white. The ranking of grain across the Cameras, the print curve, the soft dark corners and the 16mm's glow are held on the version a new Film gets.
- `FilmRuntimeTests/TreatmentVersionDevelopmentTests`: a Disposable Film loaded under version 5 with an exposure still to take keeps version 5's print for both, and a new Film's print is lighter.
- The app's hosted tests of the shooting screen, the introduction and the Film Journal (92), and the Film Stock and introduction screen tests (9), which hold the new words on Load Film.

`testColorFilmStockDevelopsExactlyAsAFilmWithoutOne`, which reads back two 16mm clips and compares them byte for byte, failed one run in eight here and one in eight on the code before this change, so it is not this change's; the Disposable is not in it.
The cause was found on 2026-12-24, and the test compares rendered frames since (`clip-encoder-variance-102.md`).
