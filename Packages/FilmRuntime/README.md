# Film Runtime

`FilmProcessor` owns native Development, editing, explicit export and removal.
The ordinary app constructs `FilmProcessor(root:)`. Trial/capture serialization
is separately owned by `TrialCoordinator`; these Development hooks do not alter it.

`preview` draws a Darkroom edit for the screen without making its print, and
keeps the photo decoded in memory for the next edit. `darkroomPrint` and
`saveRecipe` make the print itself, and keep the last one while that Darkroom is
open. Every one of them reads through the same revealed-photo check as `photo`.
Whoever shows the Darkroom calls `closeDarkroom` as it closes and on a memory
warning; a discard of the photo and a Film's deletion let go of both by
themselves (`Evidence/NativeApp/darkroom-preview-127.md`).

`suspendProcessing` stops Development and Movie rebuilds as the app leaves the
screen; exports keep running. A job it stopped reports `DevelopmentSuspended` to
its callers whatever the stopped work ended with, since iOS takes the video
encoder from an app leaving the screen and a clip being written then fails as it
stops (`Evidence/NativeApp/development-stop-079.md`). The app also records
leaving at once with `appLeftTheScreen`, since the work can fail before the stop
reaches it: until `appReturnedToTheScreen`, any failure of a Development, a
discard's Movie rebuild included, is `DevelopmentSuspended`. A full iPhone
(`OutOfSpace`) is reported as itself in both cases. A job stopped by deleting or
discarding still ends with `CancellationError`. Once a Development's result is
made, a failure to remove the originals chosen to be removed after it is
`OriginalsNotRemoved`.

A Movie Film's originals chosen to be removed go together or not at all, once the
Movie and each of their clips are proven once
(`Evidence/NativeApp/movie-cleanup-120.md`); a photo's goes on its own. A removal
that a stop, an exit or a failure cut off leaves the originals stored, and
`finishRemovingOriginals`, which the app calls at launch and at each return to the
screen, finishes it. `suspendProcessing` stops that too. A Film whose removal
failed there is left alone until the next launch.

## Development Observation

The optional `developmentObserver` initializer argument is absent by default.
Every callback and its post-suspension cancellation check is inside `if let
observer`; the default path has no observer await, logging, persistence or job.
No shipping setting or launch argument installs one.

`DevelopmentStage` names five existing phases: before begin, after durable
assignments, after rendering before persistence, after persisted master/clip,
and before reveal/cleanup. The last distinguishes an individual Instant reveal,
whole-Film reveal and source cleanup. Rendering/persistence callbacks occur only
for newly produced master/clip assets, not already-persisted ones. The Movie
assembly is not an additional checkpoint. Standalone export/cleanup operations
do not acquire an observer; the hooks belong only to the Development worker.

An observer may suspend or throw. After it returns, cancellation is checked
before the next side effect. The existing owner propagates errors and retires
its job/removal guard. Persisted assignments/media survive; a thrown callback is
not a transaction rollback. In particular, before source cleanup the reveal may
already be durable. Discard-driven reassembly has already removed its old private
Movie before its Development observer can run. Callers must recover/retry using
the same durable repository; never interpret an exception as restoring deletion.

Observation is a test integration boundary, not a generalized task-state API.
No gate can make native permission, export, capture or physical retention pass.

## Export Proof

An export compares the stored file, then the copy handed to Photos, with the
SHA-256 on the file's record. For an unedited print or a Movie that is the proof
of its whole decode, which Development makes before it reveals anything. An
original and an edited print are decoded whole as well
(`Evidence/NativeApp/movie-export-121.md`).

## Affected Checks

```sh
swift test --package-path Packages/FilmRuntime --filter 'DevelopmentObserverTests|DevelopmentSuspensionTests|FilmProcessorTests|FilmExportTests|OriginalRemovalTests|SoundtrackTests'
SIMULATOR_ID=AA6AD12A-9D0E-4948-ABD2-760AA97B6A60 sh Probes/ExportPrivacyHarness/run-simulator.sh development UNIQUE-LABEL
```

Use only an explicitly authorized, initially stopped simulator. The second
command hosts the package's same observer tests in the separate non-shipping
ExportPrivacyHarness target; it does not install the shipping app or call Photos,
Security, Camera, microphone, StoreKit or network. Native generated media and
snapshots remain under that harness's Documents/DevelopmentScenarios and are
copied into the run's evidence. XCTest asserts native decode/hash results.
Read `Evidence/DevelopmentObserver/036/` for current results and missing evidence.
