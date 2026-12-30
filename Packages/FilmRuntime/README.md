# Film Runtime

`FilmProcessor` owns native Development, editing, explicit export and removal.
The ordinary app constructs `FilmProcessor(root:)`. Trial/capture serialization
is separately owned by `TrialCoordinator`; these Development hooks do not alter it.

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

`discard` returns once the capture, its copies and every Movie that holds it are
gone, so a person waits for the removal alone. Where clips are left it has by then
started the Movie's rebuild, and returns that task for the caller to follow. The
rebuild is a job like any Development: the Film refuses a sound change or an export
beside it, and `suspendProcessing`, Delete Film and the next discard stop it. Await
the task before you read the new Movie
(`Evidence/NativeApp/discard-answers-first-159.md`).

A Movie Film's originals chosen to be removed go together or not at all, once the
Movie and each of their clips are proven once
(`Evidence/NativeApp/movie-cleanup-120.md`); a photo's goes on its own. A removal
that a stop, an exit or a failure cut off leaves the originals stored, and
`finishRemovingOriginals`, which the app calls at launch and at each return to the
screen, finishes it. `suspendProcessing` stops that too. A Film whose removal
failed there is left alone until the next launch.

## Preparing Captures

`prepareNextCapture` develops one saved capture of a Roll Film or a Movie Film before Develop Film is tapped (ADR 0038), through `CaptureDevelopment` and with `DevelopmentRun.plannedAssignment`, so what it makes is what Development would.
The app calls it once per capture, in the order they were saved (`App/Immersia/Sources/DevelopmentPreparation.swift`), and it returns false when none is left or other work on Films runs.
The developed file is decoded whole and kept in the Film's folder of unfinished work under a name that holds the capture's number, its origin and its SHA-256 (`PreparedCaptures` in FilmPersistence).
The origin is one hash of the original's SHA-256, the seed, the treatment version and the renderer, which is this build of the app on this version of iOS.
No table of the store knows of these files, and only Development reads them.

Development takes a prepared capture where the origin it works out itself is the same and the file still has its SHA-256, and the decode made when it was prepared is then that capture's proof.
In every other case it develops the capture.
A tap while a capture is being prepared waits for that one capture and does not develop it twice.
`suspendProcessing` and `deleteFilm` stop it; a photo's rendering cannot be stopped, but one that was being rendered as the app left the screen is not kept.
Development removes each file it took and at its end the folder, `removePreparedCaptures` gives back the space of every Film's while the iPhone is low on it, and `FilmRepository.recover` clears the files of a Film that is gone or developed.
It works at the priority of its caller, so call it from a task of low priority.

## Prints Made Ahead

`photoAhead` gives the print `photo` makes, for a view a person will likely want it in
next, where that is only a read: it refuses an edited print, since the Darkroom, an
export and every other print would wait behind its render. It refuses while a
Development, an export or a removal runs too, and a caller that has gone before its
turn comes makes nothing (`Evidence/NativeApp/prints-in-hand-140.md`).

## Development Observation

The optional `developmentObserver` initializer argument is absent by default.
Every callback and its post-suspension cancellation check is inside `if let
observer`; the default path has no observer await, logging, persistence or job.
No shipping setting or launch argument installs one.

`DevelopmentStage` names five existing phases: before begin, after durable
assignments, after rendering before persistence, after persisted master/clip,
and before reveal/cleanup. The last distinguishes an individual Instant reveal,
whole-Film reveal and source cleanup. Rendering/persistence callbacks occur only
for newly produced master/clip assets, not already-persisted ones, and an Instant
reveal's only for a print not yet revealed: one already revealed is not checked
again (`Evidence/NativeApp/instant-pack-checks-147.md`). The Movie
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
that it decodes whole, which Development makes before it reveals anything (see
Movie Proof). An original and an edited print are decoded whole as well
(`Evidence/NativeApp/movie-export-121.md`).

A Group Film's print is held to its record in the same way before it is queued to
be sent (`EventPictureDevelopment.developed`), since the server's word that it
arrived whole is what deletes its original
(`Evidence/NativeApp/damaged-instant-print-158.md`).

## Movie Proof

A Film's first Development decodes every Developed Clip and the Movie whole
before it reveals them. A Movie is made again from the same clips when its sound
changes or a clip is discarded: a revealed clip is then proven by the SHA-256 on
its record (`VerifiedMedia.developedClip`), and the new Movie by comparing its
compressed frames with the clips' (`VerifiedMedia.assembledMovie`). Its sound is
always decoded. Wherever that proves nothing, the clip or the Movie is decoded
whole. No original is removed on such a proof: a change that finds originals
waiting for their removal decodes every clip and the Movie first
(`Evidence/NativeApp/movie-change-137.md`).

## Affected Checks

```sh
swift test --package-path Packages/FilmRuntime --filter 'DevelopmentObserverTests|DevelopmentSuspensionTests|FilmProcessorTests|FilmExportTests|InstantPackDevelopmentTests|MovieChangeTests|OriginalRemovalTests|SoundtrackTests'
SIMULATOR_ID=AA6AD12A-9D0E-4948-ABD2-760AA97B6A60 sh Probes/ExportPrivacyHarness/run-simulator.sh development UNIQUE-LABEL
```

Use only an explicitly authorized, initially stopped simulator. The second
command hosts the package's same observer tests in the separate non-shipping
ExportPrivacyHarness target; it does not install the shipping app or call Photos,
Security, Camera, microphone, StoreKit or network. Native generated media and
snapshots remain under that harness's Documents/DevelopmentScenarios and are
copied into the run's evidence. XCTest asserts native decode/hash results.
Read `Evidence/DevelopmentObserver/036/` for current results and missing evidence.
