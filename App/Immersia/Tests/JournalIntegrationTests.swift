import Accessibility
import EntitlementCore
import FilmDomain
import FilmPersistence
import FilmRuntime
import NativeAdapters
import Observation
import RenderCore
import Security
import SwiftUI
import Synchronization
import UIKit
import XCTest
@testable import Immersia

@MainActor
final class JournalIntegrationTests: XCTestCase {
    func testExistingFilmDevelopEditResetDiscardArchiveAndDeleteWithoutSubscription() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("JournalIntegration-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try JournalModel(root: root)
        await model.recoverAtLaunch()
        XCTAssertFalse(model.billing.configured)
        let film = try model.repository.createFilm(camera: CameraCatalog.disposable1990s,
                                                   title: "Synthetic existing Film", access: .subscription)
        let source = try syntheticPhoto()
        for _ in 0..<2 { try model.repository.savePhotoCapture(filmID: film.id, sourceData: source) }
        model.refresh()
        XCTAssertEqual(model.film(film.id)?.captures.map(\.revealState), [.sealed, .sealed])
        do { _ = try await model.processor.photo(filmID: film.id, sequence: 1); XCTFail("Sealed photo leaked") }
        catch { }
        _ = try model.repository.completeEarly(filmID: film.id, confirmedCaptureCount: 2)
        XCTAssertEqual(try model.repository.film(id: film.id).remainingLabel, "25 exposures wasted")
        XCTAssertEqual(try model.repository.film(id: film.id).progress, 1)
        try model.chooseOriginals(film.id, sequences: [1, 2], export: false)
        XCTAssertThrowsError(try model.repository.revealedAsset(filmID: film.id, sequenceNumber: 1, kind: .source))
        try await model.develop(film.id)
        XCTAssertEqual(model.film(film.id)?.captures.map(\.revealState), [.revealed, .revealed])
        XCTAssertFalse(try model.repository.assetExists(filmID: film.id, sequenceNumber: 1, kind: .source))
        let original = try await model.processor.photo(filmID: film.id, sequence: 1)
        let second = try await model.processor.photo(filmID: film.id, sequence: 2)
        XCTAssertNotNil(DisplayPhoto.image(original))
        let edited = try await model.processor.saveRecipe(filmID: film.id, sequence: 1,
            recipe: DarkroomRecipe(printExposureStops: 0.5, dodgeBurnMasks: [
                LocalMask(kind: .burn, points: [MaskPoint(x: 0.5, y: 0.5)], exposureStops: 0.4)
            ]))
        XCTAssertNotEqual(edited, original)
        let reset = try await model.processor.saveRecipe(filmID: film.id, sequence: 1, recipe: .original)
        XCTAssertEqual(reset, original)
        let unchanged = try await model.processor.photo(filmID: film.id, sequence: 2)
        XCTAssertEqual(unchanged, second)
        try model.chooseOriginals(film.id, sequences: [1, 2], export: false)
        try await model.processor.cleanupSources(filmID: film.id)
        XCTAssertFalse(try model.repository.assetExists(filmID: film.id, sequenceNumber: 1, kind: .source))

        let master = try model.repository.revealedAsset(filmID: film.id, sequenceNumber: 1, kind: .master)
        let revision = model.mediaRevision
        try await model.remove(film.id, sequence: 1)
        XCTAssertNotEqual(model.mediaRevision, revision)
        XCTAssertEqual(model.film(film.id)?.discardedPlaceholderSequenceNumbers, [1])
        XCTAssertEqual(model.film(film.id)?.remainingExposures, 25)
        XCTAssertEqual(model.film(film.id)?.remainingLabel, "25 exposures wasted")
        XCTAssertEqual(model.film(film.id)?.progress, 1)
        XCTAssertNotEqual(model.film(film.id)?.completionState, .open)
        XCTAssertFalse(FileManager.default.fileExists(atPath: master.url.path))
        XCTAssertThrowsError(try model.repository.revealedAsset(filmID: film.id, sequenceNumber: 1, kind: .master))
        try model.repository.rename(filmID: film.id, title: "Renamed")
        try model.repository.setArchived(filmID: film.id, archived: true)
        let reopened = try JournalModel(root: root)
        await reopened.recoverAtLaunch()
        XCTAssertEqual(reopened.film(film.id)?.title, "Renamed")
        XCTAssertEqual(reopened.film(film.id)?.isArchived, true)
        let retained = try await reopened.processor.photo(filmID: film.id, sequence: 2)
        XCTAssertEqual(retained, second)
        try await reopened.remove(film.id)
        XCTAssertNil(reopened.film(film.id))
        XCTAssertTrue(try reopened.repository.allFilms().isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("Media/\(film.id)").path))
    }

    func testPermissionAndStorageFailuresGiveGuidanceWithoutPlaceholderErrorText() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("FailureCopy-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try JournalModel(root: root)
        model.report(FilmExportError.permissionDenied)
        let alert = try XCTUnwrap(model.alert)
        XCTAssertEqual(alert.title, "Could not finish")
        XCTAssertTrue(alert.message.contains("Photos access is off"), alert.message)
        XCTAssertFalse(alert.message.contains("storage"), alert.message)
        model.alert = nil
        model.report(CancellationError())
        XCTAssertNil(model.alert)

        // The simulator cannot stage a denied camera, so the reopen copy is checked here.
        let camera = try XCTUnwrap(FailureCopy.message(for: JournalError.cameraDenied))
        XCTAssertTrue(camera.contains("iPhone Settings"), camera)
        XCTAssertFalse(camera.contains("No new Film"), "Reopening an existing Film's camera loads nothing")
        let keychain = try XCTUnwrap(FailureCopy.message(for: trialRecordFailure(errSecInteractionNotAllowed)))
        XCTAssertFalse(keychain.contains("storage"), keychain)
        XCTAssertTrue(keychain.contains("has not been reset"), keychain)
        // Only a full iPhone is told about space (DevelopmentStopTests has every Development failure).
        XCTAssertEqual(FailureCopy.message(for: CocoaError(.fileWriteOutOfSpace)), FailureCopy.outOfSpace)
        let unreadClip = NSError(domain: "AVFoundationErrorDomain", code: -11880, userInfo: [
            NSLocalizedDescriptionKey: "Invalid sample cursor",
            NSUnderlyingErrorKey: NSError(domain: NSOSStatusErrorDomain, code: -12551)
        ])
        XCTAssertEqual(FailureCopy.message(for: NativeRenderError.invalidMovie(underlying: unreadClip)),
                       FailureCopy.message(for: NativeRenderError.invalidMovie()))
        XCTAssertEqual(FailureCopy.message(for: NativeRenderError.invalidMovie()), FailureCopy.retry)
        // A picture read that a decoder ended partway, status failed (3), as the 2026-10-28 sighting could have been.
        let unreadMovie = PersistenceError.unreadableMedia(MediaReadFailure(stage: .picture, framesRead: 13, status: 3, errors: [
            .init(domain: "AVFoundationErrorDomain", code: -11821, description: "Cannot Decode"),
            .init(domain: NSOSStatusErrorDomain, code: -12137, description: "The operation couldn’t be completed.")
        ]))
        XCTAssertEqual(FailureCopy.message(for: unreadMovie), FailureCopy.message(for: PersistenceError.invalidMedia))
        XCTAssertEqual(FailureCopy.message(for: unreadMovie), FailureCopy.retry)
        let failures: [Error] = [JournalError.cameraDenied, FilmExportError.permissionDenied, FilmExportError.needsPermission,
                                 FilmExportError.writeFailed("synthetic"), FilmExportError.missingReceipt,
                                 PersistenceError.invalidMedia, unreadMovie, NativeCaptureError.invalidMedia,
                                 CocoaError(.fileReadNoPermission), trialRecordFailure(errSecNotAvailable)]
        for failure in failures {
            let message = try XCTUnwrap(FailureCopy.message(for: failure))
            XCTAssertFalse(message.contains("couldn’t be completed"), message)
            XCTAssertFalse(message.contains("error"), message)
        }
    }

    func testJournalThatCannotOpenItsStorageFailsWithoutCrashing() async throws {
        // A regular file where the Journal directory belongs, as when app storage cannot be opened.
        let blocker = FileManager.default.temporaryDirectory.appendingPathComponent("JournalBlocked-\(UUID())")
        try Data().write(to: blocker)
        defer { try? FileManager.default.removeItem(at: blocker) }
        XCTAssertThrowsError(try JournalModel(root: blocker.appendingPathComponent("FilmJournal")))
    }

    /// `Evidence/NativeApp/unfinished-deletion-170.md`: one picture that iOS will not remove kept the whole Journal from
    /// opening, at every launch.
    func testADeletionThatCannotBeFinishedKeepsNoOtherFilmFromOpening() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("JournalUnfinishedDeletion-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try JournalModel(root: root)
        await model.recoverAtLaunch()
        let kept = try model.repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Synthetic kept roll")
        let deleted = try model.repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Synthetic deleted roll")
        for film in [kept, deleted] { try model.repository.savePhotoCapture(filmID: film.id, sourceData: try syntheticPhoto()) }
        let folder = root.appendingPathComponent("Media/\(deleted.id)")
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path) }
        do { try await model.remove(deleted.id); XCTFail("The picture cannot be removed, which the person is told") } catch { }

        for launch in 1...2 {
            let launcher = JournalLauncher { try JournalModel(root: root) }
            await launcher.open()
            let opened = try XCTUnwrap(launcher.model, "Launch \(launch): \(launcher.failureDetail ?? "no detail")")
            XCTAssertEqual(opened.films.map(\.id), [kept.id])
            XCTAssertTrue(try opened.repository.assetExists(filmID: kept.id, sequenceNumber: 1, kind: .source))
            XCTAssertNil(try opened.repository.mediaAsset(filmID: deleted.id, sequenceNumber: 1, kind: .source))
            XCTAssertNil(opened.alert, opened.alert?.message ?? "")
            XCTAssertTrue(try FileManager.default.itemExists(at: folder.appendingPathComponent("source-1.bin")), "Still to be removed")
        }

        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        let opened = try JournalModel(root: root)
        XCTAssertFalse(try FileManager.default.itemExists(at: folder), "Tried again, and finished")
        XCTAssertEqual(opened.films.map(\.id), [kept.id])
    }

    /// The staged copy of a capture already saved is a deletion too: where it cannot be finished, it holds back its own
    /// Film's next save alone, and no other Film's.
    func testAStagedCopyThatCannotBeRemovedHoldsBackNoOtherFilm() async throws {
        for permissions in [0o500, 0o000] {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("JournalStagedCopy-\(UUID())")
            defer { try? FileManager.default.removeItem(at: root) }
            let repository = try FilmRepository(rootURL: root)
            let waiting = try repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Synthetic waiting roll")
            let saved = try repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Synthetic saved roll")
            let photo = try syntheticPhoto()
            _ = try CapturedMediaFiles(directory: repository.captureStagingDirectory(filmID: waiting.id)).savePhoto(photo, id: UUID())
            let staging = try repository.captureStagingDirectory(filmID: saved.id)
            let copy = try CapturedMediaFiles(directory: staging).savePhoto(photo, id: UUID())
            // Saved last, so recovery comes to it first.
            try repository.savePhotoCapture(filmID: saved.id, sourceData: photo, captureID: copy.lastPathComponent)
            try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: staging.path)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: staging.path) }

            let model = try JournalModel(root: root)
            await model.recoverAtLaunch()
            XCTAssertEqual(model.film(waiting.id)?.savedCaptureCount, 1, "The other Film's capture is saved")
            XCTAssertFalse(model.hasPendingSave(waiting.id))
            XCTAssertEqual(model.film(saved.id)?.savedCaptureCount, 1, "The copy is never saved twice")
            XCTAssertTrue(model.hasPendingSave(saved.id))
            XCTAssertNotNil(model.alert)
        }
    }

    func testTryAgainWhileTheJournalIsOpeningOpensOnlyOneJournal() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("JournalLauncher-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        var opened = 0
        let launcher = JournalLauncher {
            opened += 1
            return try JournalModel(root: root, trialStore: KeychainDeviceTrialStore(calls: HeldReceiptCalls()),
                                    cameraAuthorizer: SyntheticCamera(granted: true))
        }
        async let first: Void = launcher.open()
        async let second: Void = launcher.open()
        _ = await (first, second)
        XCTAssertEqual(opened, 1, "A second open would add a second Trial owner for the same storage")
        XCTAssertNotNil(launcher.model)
        XCTAssertFalse(launcher.opening)
    }

    func testRemovalWhileTheFilmIsAlreadyBeingRemovedIsRefusedAndKeepsItHidden() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("JournalRemoval-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try JournalModel(root: root)
        await model.recoverAtLaunch()
        let film = try model.repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Synthetic roll")
        model.refresh()
        // A Discard or Delete Film for this Film is still in flight.
        model.hiddenFilms.insert(film.id)
        do { try await model.remove(film.id); XCTFail("A second removal must wait for the first") }
        catch JournalError.operationInProgress { }
        XCTAssertTrue(model.hiddenFilms.contains(film.id))
        XCTAssertNotNil(model.film(film.id))
        XCTAssertEqual(FailureCopy.message(for: JournalError.operationInProgress),
                       "Another change to this Film is still finishing. Try again when it completes.")
    }

    func testEarlyCompletionWarningStatesExactUnusedSecondsWhileTheRowShowsMinutesAndSeconds() throws {
        var film = try Film(camera: CameraCatalog.super8HomeMovie, title: "Synthetic reel", movieOrientation: .landscape)
        _ = try film.recordSavedMovieClip(durationSeconds: MovieFrames.seconds(104), orientation: .landscape)
        XCTAssertEqual(film.exactWasteLabel, "196.533 unused seconds")
        XCTAssertEqual(film.remainingLabel, "3:17 left")
        XCTAssertEqual(film.remainingSpokenLabel, "3 minutes 17 seconds left")
        _ = try film.completeEarly()
        XCTAssertEqual(film.remainingLabel, "3:17 wasted")
        XCTAssertEqual(film.remainingSpokenLabel, "3 minutes 17 seconds wasted")
    }

    func testNewMovieFilmRowMatchesTheLoadScreenCapacity() throws {
        for camera in [CameraCatalog.super8HomeMovie, CameraCatalog.cinema16mm] {
            let film = try Film(camera: camera, title: "Synthetic reel", movieOrientation: .landscape, filmStock: camera.defaultFilmStock)
            XCTAssertEqual("\(film.remainingLabel.dropLast(" left".count)) of film", camera.capacityLabel)
            XCTAssertEqual("\(film.remainingSpokenLabel.dropLast(" left".count)) of film", camera.capacitySpokenLabel)
        }
        let film = try Film(camera: CameraCatalog.cinema16mm, title: "Synthetic reel", movieOrientation: .landscape, filmStock: .color)
        XCTAssertEqual(film.remainingLabel, "2:47 left")
        XCTAssertEqual(film.remainingSpokenLabel, "2 minutes 47 seconds left")
        XCTAssertEqual(CameraCatalog.cinema16mm.capacitySpokenLabel, "2 minutes 47 seconds of film")
        XCTAssertEqual(CameraCatalog.super8HomeMovie.capacityLabel, "3:20 of film")
        XCTAssertEqual(CameraCatalog.super8HomeMovie.capacitySpokenLabel, "3 minutes 20 seconds of film")
    }

    func testRecordingLineCountsDownFromTheRestingLineOnceASecond() throws {
        let film = try Film(camera: CameraCatalog.cinema16mm, title: "Synthetic reel", movieOrientation: .landscape, filmStock: .color)
        XCTAssertEqual(film.remainingLabel(recordedFor: 0), film.remainingLabel)
        XCTAssertEqual(film.remainingAmountLabel(recordedFor: 0), "2:47")
        XCTAssertEqual(film.remainingAmountLabel(recordedFor: 47), "2:00")
        XCTAssertEqual(film.remainingLabel(recordedFor: 0.9), "2:47 left")
        XCTAssertEqual(film.remainingLabel(recordedFor: 1), "2:46 left")
        XCTAssertEqual(film.remainingLabel(recordedFor: 1.9), "2:46 left")
        XCTAssertEqual(film.remainingLabel(recordedFor: 47), "2:00 left")
        XCTAssertEqual(film.remainingSpokenLabel(recordedFor: 47), "2 minutes left")
        XCTAssertEqual(film.remainingLabel(recordedFor: 166.99), "0:01 left", "Any frame left is not 0:00")
        XCTAssertEqual(film.remainingLabel(recordedFor: 167), "0:00 left")
        XCTAssertEqual(film.remainingLabel(recordedFor: 170), "0:00 left")
        // A partial second left at rest holds until it has recorded, then the line drops a whole second.
        var reel = try Film(camera: CameraCatalog.super8HomeMovie, title: "Synthetic reel", movieOrientation: .landscape)
        _ = try reel.recordSavedMovieClip(durationSeconds: MovieFrames.seconds(104), orientation: .landscape)
        XCTAssertEqual(reel.remainingLabel, "3:17 left")
        XCTAssertEqual(reel.remainingLabel(recordedFor: 0.5), "3:17 left")
        XCTAssertEqual(reel.remainingLabel(recordedFor: 0.6), "3:16 left")
        XCTAssertEqual(reel.remainingSpokenLabel(recordedFor: 0.6), "3 minutes 16 seconds left")
        XCTAssertEqual(reel.remainingAmountLabel(recordedFor: 0.6), "3:16")
    }

    func testRecordingProgressCountsTheClipBeingRecorded() throws {
        var reel = try Film(camera: CameraCatalog.super8HomeMovie, title: "Synthetic reel", movieOrientation: .landscape)
        XCTAssertEqual(reel.progress(recordedFor: 0), reel.progress)
        XCTAssertEqual(reel.progress(recordedFor: 50), 0.25, accuracy: 0.0001)
        XCTAssertEqual(reel.progress(recordedFor: 300), 1, "A clip never shows more than the whole Film used")
        _ = try reel.recordSavedMovieClip(durationSeconds: MovieFrames.seconds(1500), orientation: .landscape)
        XCTAssertEqual(reel.progress(recordedFor: 50), (50 + 50) / 200, accuracy: 0.0001)
        try reel.completeEarly()
        XCTAssertEqual(reel.progress(recordedFor: 50), 1, "A Film completed early is used whole")
        let roll = try Film(camera: CameraCatalog.disposable1990s, title: "Synthetic roll")
        XCTAssertEqual(roll.progress(recordedFor: 30), 0, "A photo Film counts only saved exposures")
    }

    func testCaptureHeaderKeepsCompactCountsAndFullSpokenStates() throws {
        let disposable = try Film(camera: CameraCatalog.disposable1990s, title: "Synthetic roll")
        XCTAssertEqual(CaptureHeaderStatus.make(for: disposable, finishingSave: false, recordedFor: 0),
                       CaptureHeaderStatus(visible: "27", spoken: "Disposable, 27 exposures left"))
        XCTAssertEqual(CaptureHeaderStatus.make(for: disposable, finishingSave: true, recordedFor: 0),
                       CaptureHeaderStatus(visible: "Finishing save", spoken: "Disposable, Finishing save"))

        var early = disposable
        _ = try early.recordSavedPhoto()
        _ = try early.completeEarly()
        XCTAssertEqual(CaptureHeaderStatus.make(for: early, finishingSave: false, recordedFor: 0),
                       CaptureHeaderStatus(visible: "Ended early", spoken: "Disposable, Ended early, 26 exposures wasted"))

        var instant = try Film(camera: CameraCatalog.instant1970s, title: "Synthetic pack")
        for _ in 0..<10 { _ = try instant.recordSavedPhoto() }
        XCTAssertEqual(CaptureHeaderStatus.make(for: instant, finishingSave: false, recordedFor: 0),
                       CaptureHeaderStatus(visible: "Pack complete", spoken: "Instant, Pack complete"))

        let sixBySix = try Film(camera: CameraCatalog.mediumFormat6x6, title: "Synthetic square", filmStock: .color)
        XCTAssertEqual(CaptureHeaderStatus.make(for: sixBySix, finishingSave: false, recordedFor: 0).spoken,
                       "6 by 6, 12 exposures left")
    }

    /// PRD 2.1 sections 6.1 and 6.2 as Load Film shows them: what each Camera does, how it develops, and never a maker
    /// or film name (ADR 0015). The 6×6 is spoken as "6 by 6" wherever its name is shown.
    func testLoadFilmCopyFollowsPRD21AndNeverNamesAFormatReference() {
        let copy = Dictionary(uniqueKeysWithValues: CameraCatalog.all.map {
            ($0.id, "\($0.controlsLabel). \($0.lookLines(filmStock: $0.defaultFilmStock).joined(separator: ". "))")
        })
        XCTAssertTrue(copy[.disposable1990s]!.contains("1990s"), "The Disposable description carries its era")
        XCTAssertTrue(copy[.instant1970s]!.contains("1970s"), "The Instant description carries its era")
        XCTAssertTrue(copy[.super8HomeMovie]!.contains("1960s"), "The Super 8 description carries its era")
        for id in [CameraID.mediumFormat6x6, .cinema16mm] {
            for era in ["1990s", "1970s", "1960s"] {
                XCTAssertFalse(copy[id]!.contains(era), "The 6×6 and 16mm descriptions carry no decade")
            }
        }
        XCTAssertTrue(copy[.disposable1990s]!.contains("low-light cue"))
        XCTAssertTrue(copy[.disposable1990s]!.contains("3:2"))
        // The Instant's faded look is the captain's exception to PRD 2.1 section 6.1's wording (ADR 0016).
        XCTAssertTrue(copy[.instant1970s]!.contains("white card") && copy[.instant1970s]!.contains("faded color"))
        // A Camera names the optional flash exactly where its shooting screen offers the flash switch.
        for camera in CameraCatalog.all {
            XCTAssertEqual(camera.controlsLabel.contains("optional flash"), CaptureBehavior.for(camera.id).offersFlash, camera.displayName)
        }
        XCTAssertTrue(copy[.mediumFormat6x6]!.contains("optical focus only") && copy[.mediumFormat6x6]!.contains("Borderless square"))
        // The Super 8's muted color and glow are the captain's exception to PRD 2.1 section 6.2's wording (ADR 0016).
        XCTAssertTrue(copy[.super8HomeMovie]!.contains("muted color, a warm glow") && copy[.super8HomeMovie]!.contains("18 frames"))
        XCTAssertTrue(copy[.cinema16mm]!.contains("24 frames"))
        // The two Cameras with a Film Stock describe both looks (PRD 2.1 sections 6.1 and 6.2).
        XCTAssertTrue(copy[.mediumFormat6x6]!.contains("Color: natural, warm color")
                      && copy[.mediumFormat6x6]!.contains("Black and white: high contrast and distinct grain"))
        // The 16mm names the glow its chosen Film Stock develops: red on color, neutral on black-and-white.
        XCTAssertEqual(CameraCatalog.cinema16mm.lookLines(filmStock: .color),
                       ["Visible grain, a red highlight glow, minor jitter and weave, soft dark edges"])
        XCTAssertEqual(CameraCatalog.cinema16mm.lookLines(filmStock: .blackAndWhite),
                       ["Visible grain, a neutral highlight glow, minor jitter and weave, soft dark edges"])
        XCTAssertEqual(CameraCatalog.mediumFormat6x6.lookLines(filmStock: .blackAndWhite),
                       CameraCatalog.mediumFormat6x6.lookLines(filmStock: .color), "The 6×6 describes both stocks either way")
        for camera in CameraCatalog.all where camera.filmStocks.isEmpty {
            XCTAssertFalse(copy[camera.id]!.localizedCaseInsensitiveContains("black and white"), camera.displayName)
        }
        XCTAssertEqual(FilmStock.allCases.map(\.label), ["Color", "Black and white"])
        let forbidden = ["Kodak", "Polaroid", "Hasselblad", "Bolex", "Fun Saver", "Portra", "Tri-X", "Kodachrome", "Instamatic",
                         "Vision3", "Double-X", "Eastman", "500C"]
        for camera in CameraCatalog.all {
            let shown = [camera.shortName, camera.controlsLabel]
                + ([nil] + FilmStock.allCases.map(Optional.some)).flatMap { camera.lookLines(filmStock: $0) }
                + camera.filmStocks.map(\.label)
            for text in shown { for name in forbidden { XCTAssertFalse(text.contains(name), "\(camera.displayName): \(text)") } }
        }
    }

    /// The 6×6 is drawn as "6×6" and spoken as "6 by 6"; stored package labels stay intact but are not shown.
    func testSixBySixIsSpokenAsSixBySixWhereverItsNameIsShown() {
        let medium = CameraCatalog.mediumFormat6x6
        XCTAssertEqual(medium.shortName, "6×6")
        XCTAssertEqual(medium.displayName, "6×6 Medium Format")
        assertShown(medium.shortName, spokenAs: "6 by 6")
        for camera in CameraCatalog.all where camera.id != .mediumFormat6x6 {
            assertShown(camera.shortName, spokenAs: camera.shortName)
        }
        let oldSixteen = CameraPackage(id: .cinema16mm, displayName: "1960s 16mm Cinema", medium: .movie,
                                       capacity: .seconds(165), revealRule: .movieDevelopment)
        XCTAssertEqual(oldSixteen.displayName, "1960s 16mm Cinema", "The Film's stored package is not rewritten")
        XCTAssertEqual(oldSixteen.shortName, "16mm", "The UI name comes from the Camera ID")
    }

    /// A Film keeps its title as given, and VoiceOver reads any "6×6" in it as "6 by 6": the title Load Film suggests
    /// for a 6×6 Film as well as a typed one, wherever the title is shown (the Journal row and the Film screen's title).
    func testFilmTitlesKeepTheirTextAndAreSpokenWithSixBySix() throws {
        let medium = CameraCatalog.mediumFormat6x6
        let suggested = try Film(camera: medium, title: medium.suggestedTitle(roll: 1), filmStock: .color)
        XCTAssertEqual(suggested.title, "6×6 - Roll #01")
        assertShown(suggested.title, spokenAs: "6 by 6 - Roll #01")
        let typed = try Film(camera: CameraCatalog.disposable1990s, title: "Square 6×6 prints")
        XCTAssertEqual(typed.title, "Square 6×6 prints")
        assertShown(typed.title, spokenAs: "Square 6 by 6 prints")
        for camera in CameraCatalog.all where camera.id != .mediumFormat6x6 {
            let film = try Film(camera: camera, title: camera.suggestedTitle(roll: 12),
                                movieOrientation: camera.medium == .movie ? .portrait : nil, filmStock: camera.defaultFilmStock)
            assertShown(film.title, spokenAs: film.title)
        }
    }

    /// `text` is drawn as written, with a "6 by 6" pronunciation on its "6×6" when `spoken` differs from it, and a
    /// navigation title showing it is labeled `spoken`.
    private func assertShown(_ text: String, spokenAs spoken: String, file: StaticString = #filePath, line: UInt = #line) {
        let shown = SpokenText.shown(text)
        XCTAssertEqual(String(shown.characters), text, file: file, line: line)
        let pronounced = shown.runs.compactMap { run in
            run.accessibilitySpeechPhoneticNotation.map { "\(String(shown[run.range].characters)): \($0)" }
        }
        XCTAssertEqual(pronounced, spoken == text ? [] : ["6×6: sɪks baɪ sɪks"], text, file: file, line: line)
        XCTAssertEqual(SpokenText.of(text), spoken, file: file, line: line)
    }

    /// FR-22's order, ends and labels (P8): a 12-exposure 6×6 whose photo 4 is discarded reads its last print as
    /// "Photo 12, 11 of 11"; the ends offer no move beyond them; Discard shows the next print, else the previous one.
    func testPhotoNavigationFollowsTheDevelopedPrintsInCaptureOrder() {
        let developed = Array(1...12).filter { $0 != 4 }
        let last = PhotoNavigation(developed: developed, shown: 12)
        XCTAssertEqual(last.label, "Photo 12, 11 of 11")
        XCTAssertNil(last.next)
        XCTAssertEqual(last.previous, 11)
        let first = PhotoNavigation(developed: developed, shown: 1)
        XCTAssertEqual(first.label, "Photo 1, 1 of 11")
        XCTAssertNil(first.previous)
        XCTAssertEqual(first.next, 2)
        XCTAssertEqual(PhotoNavigation(developed: developed, shown: 3).next, 5, "The discarded frame is skipped")
        XCTAssertEqual(PhotoNavigation(developed: developed, shown: 5).previous, 3)

        XCTAssertEqual(PhotoNavigation.afterDiscarding(5, remaining: [1, 2, 3, 6, 7]), 6, "The next later print")
        XCTAssertEqual(PhotoNavigation.afterDiscarding(7, remaining: [1, 2, 3, 6]), 6, "The last in order shows the previous")
        XCTAssertNil(PhotoNavigation.afterDiscarding(1, remaining: []), "None left closes the view")
    }

    /// The control band owns errors and controls; neither changes the print area above it.
    func testDarkroomPrintAreaStaysFixedWhenControlsAndErrorsGrow() async throws {
        let probe = DarkroomLayoutProbe()
        let scene = try await hostWindowScene()
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: DarkroomLayoutProbeView(probe: probe))
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }

        let resting = try await settledFrames(probe)
        probe.extraControlsHeight = 700
        let crowded = try await settledFrames(probe)
        XCTAssertEqual(crowded.print, resting.print, "A tall tool scrolls inside the controls band")
        XCTAssertGreaterThan(crowded.controls.height, resting.controls.height)

        probe.extraControlsHeight = 0
        probe.error = String(repeating: "The print could not be rendered. ", count: 80)
        let failed = try await settledFrames(probe)
        XCTAssertEqual(failed.print, resting.print, "An error scrolls inside the band without resizing the print")
        XCTAssertGreaterThan(failed.controls.minY, resting.controls.minY + 200,
                             "The long error sits above the controls inside the band")

        probe.error = nil
        let cleared = try await settledFrames(probe)
        XCTAssertEqual(cleared.print, resting.print)
        XCTAssertEqual(cleared.controls, resting.controls)
    }

    /// Dynamic Type changes the control content, while the print area stays exactly where it was.
    func testDarkroomPrintAreaStaysFixedAtEveryTextSize() async throws {
        let probe = DarkroomLayoutProbe()
        let scene = try await hostWindowScene()
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: DarkroomLayoutProbeView(probe: probe))
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }

        let resting = try await settledFrames(probe)
        for size in DynamicTypeSize.allCases where size >= .large {
            probe.dynamicTypeSize = size
            let resized = try await settledFrames(probe)
            XCTAssertEqual(resized.print, resting.print, "The print area is fixed at \(size)")
        }
    }

    /// Compact height must keep the same vertical order; Darkroom itself is held upright by its presentation modifier.
    func testDarkroomLayoutStaysStackedInCompactSizeClass() async throws {
        let probe = DarkroomLayoutProbe()
        probe.landscape = true
        let scene = try await hostWindowScene()
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: DarkroomLayoutProbeView(probe: probe))
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }

        let frames = try await settledFrames(probe)
        XCTAssertEqual(frames.controls.minY, probe.toolsFrame.maxY + 12, accuracy: 0.5,
                       "The tools and controls remain below the print in compact size class")
        XCTAssertEqual(probe.toolsFrame.minY, frames.print.maxY + 16, accuracy: 0.5)
        XCTAssertGreaterThan(frames.print.width, frames.print.height * 0.7,
                             "The print remains in a full-width area above the controls")
    }

    /// The frames once two looks 50 ms apart agree after SwiftUI has completed layout.
    private func settledFrames(_ probe: DarkroomLayoutProbe) async throws -> (print: CGRect, controls: CGRect) {
        var last: (print: CGRect, controls: CGRect)?
        for _ in 0..<100 {
            try await Task.sleep(for: .milliseconds(50))
            let now = (print: probe.printFrame, controls: probe.controlsFrame)
            if !now.print.isNull, !now.controls.isNull, let last, last.print == now.print, last.controls == now.controls {
                return now
            }
            last = now
        }
        throw DarkroomLayoutDidNotSettle()
    }

    /// DEC-11 (the captain, 2026-10-13): the Instant asks about the original after each print is revealed. The question
    /// reaches only revealed, kept prints with no choice recorded, never a sealed frame, and an answer for one print
    /// leaves every other print's original as it was.
    func testTheInstantAsksOnlyAboutRevealedPrintsWithNoRecordedChoice() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("JournalIntegration-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try JournalModel(root: root)
        await model.recoverAtLaunch()
        let film = try model.repository.createFilm(camera: CameraCatalog.instant1970s, title: "Synthetic pack", access: .subscription)
        let source = try syntheticPhoto()
        for _ in 0..<2 { try model.repository.savePhotoCapture(filmID: film.id, sourceData: source) }
        model.refresh()
        try await model.develop(film.id)
        try model.repository.savePhotoCapture(filmID: film.id, sourceData: source)
        model.refresh()
        XCTAssertEqual(model.film(film.id)?.captures.map(\.revealState), [.revealed, .revealed, .sealed])
        XCTAssertEqual(model.revealedInstantPrints(film.id), [1, 2])
        XCTAssertEqual(model.printsAwaitingOriginalChoice(film.id, among: [1, 2, 3]), [1, 2], "The sealed frame is never asked about")
        XCTAssertEqual(model.printsAwaitingOriginalChoice(film.id, among: [2]), [2], "The question is for the print just revealed")

        // Print 2's original is declined: it alone is removed, and print 1 still waits for its own answer.
        try model.chooseOriginals(film.id, sequences: model.printsAwaitingOriginalChoice(film.id, among: [2]), export: false)
        try await model.processor.cleanupSources(filmID: film.id)
        XCTAssertFalse(try model.repository.assetExists(filmID: film.id, sequenceNumber: 2, kind: .source))
        XCTAssertTrue(try model.repository.assetExists(filmID: film.id, sequenceNumber: 1, kind: .source))
        XCTAssertTrue(try model.repository.assetExists(filmID: film.id, sequenceNumber: 3, kind: .source))
        XCTAssertNil(try model.repository.originalDisposition(filmID: film.id, sequenceNumber: 1))
        XCTAssertNil(try model.repository.originalDisposition(filmID: film.id, sequenceNumber: 3))
        XCTAssertEqual(model.printsAwaitingOriginalChoice(film.id, among: [1, 2, 3]), [1])

        // Print 1's original is to be saved: it is kept until Photos has it, and the answer is not asked for again.
        try model.chooseOriginals(film.id, sequences: [1], export: true)
        try await model.processor.cleanupSources(filmID: film.id)
        XCTAssertTrue(try model.repository.assetExists(filmID: film.id, sequenceNumber: 1, kind: .source))
        XCTAssertEqual(model.printsAwaitingOriginalChoice(film.id, among: [1, 2, 3]), [])

        // A discarded print is not asked about, and no other Camera's Film is.
        try await model.develop(film.id)
        XCTAssertEqual(model.printsAwaitingOriginalChoice(film.id, among: [3]), [3])
        try await model.remove(film.id, sequence: 3)
        XCTAssertEqual(model.printsAwaitingOriginalChoice(film.id, among: [1, 2, 3]), [])
        let roll = try model.repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Synthetic roll", access: .subscription)
        model.refresh()
        XCTAssertEqual(model.revealedInstantPrints(roll.id), [])
    }

    /// DEV-12: what the Instant's question at the end of its pack covers. Nothing while the pack has an exposure left or a
    /// kept print of the full pack is still sealed; once every print is revealed, every revealed print still undecided.
    /// Only the model is checked: the shooting screen asks it as a print closes.
    func testThePackEndQuestionCoversNothingUntilEveryPrintOfTheFullPackIsRevealed() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("JournalIntegration-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try JournalModel(root: root)
        await model.recoverAtLaunch()
        let film = try model.repository.createFilm(camera: CameraCatalog.instant1970s, title: "Synthetic pack", access: .subscription)
        let source = try syntheticPhoto()
        for _ in 0..<9 { try model.repository.savePhotoCapture(filmID: film.id, sourceData: source) }
        model.refresh()
        try await model.develop(film.id)
        XCTAssertEqual(model.packEndOriginalQuestion(film.id), [], "The pack still has an exposure")

        try model.repository.savePhotoCapture(filmID: film.id, sourceData: source)
        model.refresh()
        XCTAssertEqual(model.film(film.id)?.remainingExposures, 0)
        XCTAssertEqual(model.film(film.id)?.captures.last?.revealState, .sealed)
        XCTAssertEqual(model.packEndOriginalQuestion(film.id), [], "Nothing while the pack's last print is sealed")

        try model.chooseOriginals(film.id, sequences: [4], export: false)
        try await model.develop(film.id)
        XCTAssertEqual(model.packEndOriginalQuestion(film.id), [1, 2, 3, 5, 6, 7, 8, 9, 10],
                       "Every revealed print still undecided, the last one with them")
    }

    /// The Journal lays out every Film at once but loads a developed Film's picture only within one screen of sight, and
    /// lets it go beyond that, so the circles in sight never wait for the rest (journal-pictures-near-123.md). Counted by
    /// which masters are read, from the files' access times.
    func testTheJournalReadsOnlyThePrintsNearTheScreenAndLetsTheRestGo() async throws {
        // Spotlight leaves a .noindex folder alone, so nothing but the app reads the masters.
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("JournalIntegration-\(UUID()).noindex")
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try JournalModel(root: root)
        await model.recoverAtLaunch()
        for index in 1...60 { _ = try await developedDisposable(titled: "Synthetic Film \(index)", in: model) }
        let masters = try model.films.map { try model.repository.revealedAsset(filmID: $0.id, sequenceNumber: 1, kind: .master).url }
        try forgetReads(of: masters)
        let window = UIWindow(windowScene: try await hostWindowScene())
        window.rootViewController = UIHostingController(rootView: JournalView().environment(model))
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }

        // Sixty Films are thirty rows, about 5,800 points; a screen holds at most five rows and the reach is one more.
        let opened = try await settledReads(of: masters, including: Array(0..<6))
        XCTAssertTrue(opened.isDisjoint(with: 24..<60), "Prints more than a screen away were read: \(opened.sorted())")

        let list = try XCTUnwrap(views(in: window).compactMap { $0 as? UIScrollView }.max { $0.contentSize.height < $1.contentSize.height })
        XCTAssertGreaterThan(list.contentSize.height, list.bounds.height * 5)
        let top = list.contentOffset.y
        try forgetReads(of: masters)
        list.contentOffset.y = list.contentSize.height - list.bounds.height + list.adjustedContentInset.bottom
        let atTheEnd = try await settledReads(of: masters, including: Array(54..<60))
        XCTAssertTrue(atTheEnd.isDisjoint(with: 0..<36), "Prints more than a screen away were read: \(atTheEnd.sorted())")

        try forgetReads(of: masters)
        list.contentOffset.y = top
        let back = try await settledReads(of: masters, including: Array(0..<6))
        XCTAssertTrue(back.isDisjoint(with: 24..<60), "The first Films' pictures were let go, so they alone are read again")
    }

    /// A picture whose view no longer waits for it is not a failed one: while the picture that replaced it is still on its
    /// way, the view shows it as loading, never the failure triangle (journal-pictures-near-123.md). The earlier request
    /// waits its turn behind other prints when Films change, as it does in a Journal of many Films.
    func testAPictureNoLongerWaitedForNeverShowsAsFailed() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("JournalIntegration-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try JournalModel(root: root)
        await model.recoverAtLaunch()
        let film = try await developedDisposable(titled: "Synthetic Film", in: model)
        let views: [(String, AnyView)] = [("the thumbnail", AnyView(RevealedPhoto(filmID: film.id, sequence: 1))),
                                          ("the photo view", AnyView(PhotoView(filmID: film.id, sequence: 1)))]
        for (name, view) in views {
            let window = UIWindow(windowScene: try await hostWindowScene())
            defer { window.isHidden = true; window.rootViewController = nil }
            func isLoading() -> Bool { self.views(in: window).contains { $0 is UIActivityIndicatorView } }

            // The view's request is to wait behind `ahead`, and the one that replaces it behind `between`.
            let ahead = try await holdPrints(of: film.id, in: model)
            window.rootViewController = UIHostingController(rootView: view.environment(model))
            window.makeKeyAndVisible()
            try await waitUntil { isLoading() }
            try await Task.sleep(for: .milliseconds(100))
            let between = try await holdPrints(of: film.id, in: model)
            XCTAssertTrue(isLoading() && !ahead.isFinished, "\(name): the first request still waits when Films change")
            model.mediaRevision = UUID()
            try await waitUntil { ahead.isFinished }
            var looks = 0
            while !between.isFinished {
                try await Task.sleep(for: .milliseconds(20))
                guard !between.isFinished else { break }
                XCTAssertTrue(isLoading(), "\(name) shows as failed while its picture is on its way")
                looks += 1
            }
            XCTAssertGreaterThan(looks, 5, name)
            try await waitUntil { !isLoading() }
        }
    }

    /// A swipe in the photo view shows a print made while the person looked at the one before, and makes one more, always
    /// each page's own print (prints-in-hand-140.md). The access times of the masters say which were read.
    func testASwipeShowsAPrintAlreadyMadeAndMakesOneMore() async throws {
        let shown = try await developedPhotos(5, opening: 2)
        let opened = try await settledReads(of: shown.masters, including: [0, 1, 2])
        XCTAssertEqual(opened, [0, 1, 2], "The print shown and the one on each side")
        try await shown.assertShows(2)

        try forgetReads(of: shown.masters)
        shown.swipe(1)
        try await shown.assertShows(3)
        let after = try await settledReads(of: shown.masters, including: [3])
        XCTAssertEqual(after, [3], "Print 3 was in hand, so only the next is made")

        // Swipes faster than prints are made, past the last print and back past the first.
        for _ in 1...4 { shown.swipe(1) }
        try await shown.assertShows(5)
        for _ in 1...3 { shown.swipe(-1); try await Task.sleep(for: .milliseconds(10)) }
        try await shown.assertShows(2)
        for _ in 1...4 { shown.swipe(-1) }
        try await shown.assertShows(1)
    }

    /// The camera's reveal swipes nowhere, so nothing is made ready there.
    func testTheRevealAtTheCameraMakesOnlyItsOwnPrint() async throws {
        let shown = try await developedPhotos(3, opening: 2, isInstantReveal: true)
        try await shown.assertShows(2)
        let reads = try await settledReads(of: shown.masters, including: [1])
        XCTAssertEqual(reads, [1])
    }

    /// The Darkroom's print would wait behind an edited one being made, so an edited print is made only once a person swipes
    /// to it. The one just left stays in hand, so the way back to it is at once.
    func testAnEditedPrintIsMadeBySwipingToItAndIsInHandOnTheWayBack() async throws {
        let shown = try await developedPhotos(4, opening: 1)
        _ = try await settledReads(of: shown.masters, including: [0, 1])
        let edited = try await shown.model.processor.saveRecipe(filmID: shown.film.id, sequence: 2,
                                                                recipe: DarkroomRecipe(printExposureStops: 0.5))
        try forgetReads(of: shown.masters)
        shown.model.mediaRevision = UUID()
        let opened = try await settledReads(of: shown.masters, including: [0])
        XCTAssertEqual(opened, [0], "The edited print beside it is left for the swipe to it")

        try forgetReads(of: shown.masters)
        shown.swipe(1)
        try await shown.assertShows(2, as: edited)
        let first = try await settledReads(of: shown.masters, including: [1, 2])
        XCTAssertEqual(first, [1, 2], "The print swiped to, then the next")
        try forgetReads(of: shown.masters)
        shown.swipe(-1)
        try await shown.assertShows(1)
        shown.swipe(1)
        try await shown.assertShows(2, as: edited)
        let back = try await settledReads(of: shown.masters, including: [2])
        XCTAssertEqual(back, [2], "Both prints were in hand, so only the next is made")
    }

    /// While the Darkroom is open no print is made beside its own, a save included; once it closes, every print in hand
    /// was made after the save.
    func testASaveInTheDarkroomMakesThePrintsInHandAgainOnceItCloses() async throws {
        let shown = try await developedPhotos(3, opening: 2)
        _ = try await settledReads(of: shown.masters, including: [0, 1, 2])
        shown.probe.darkroomPresses += 1
        try await waitUntil { shown.host.presentedViewController != nil }
        try await shown.assertShows(2)

        let edited = try await shown.model.processor.saveRecipe(filmID: shown.film.id, sequence: 3,
                                                                recipe: DarkroomRecipe(printExposureStops: -2))
        try forgetReads(of: shown.masters)
        shown.model.mediaRevision = UUID()
        let besideTheDarkroom = try await settledReads(of: shown.masters, including: [1])
        XCTAssertEqual(besideTheDarkroom, [1])
        shown.probe.cancelPresses += 1
        try await waitUntil { shown.host.presentedViewController == nil }
        let closed = try await settledReads(of: shown.masters, including: [0, 1])
        XCTAssertEqual(closed, [0, 1], "The edited print beside it is left for the swipe to it")
        shown.swipe(1)
        try await shown.assertShows(3, as: edited)
    }

    func testAMemoryWarningAndTheBackgroundLetThePrintsInHandGoUntilTheNextSwipe() async throws {
        for notification in [UIApplication.didReceiveMemoryWarningNotification, UIApplication.didEnterBackgroundNotification] {
            let shown = try await developedPhotos(5, opening: 2)
            _ = try await settledReads(of: shown.masters, including: [0, 1, 2])
            try forgetReads(of: shown.masters)
            NotificationCenter.default.post(name: notification, object: UIApplication.shared)
            let after = try await settledReads(of: shown.masters, including: [])
            XCTAssertEqual(after, [], "\(notification.rawValue): none is made again until the next print is shown")
            // As when another Film's Development ends.
            shown.model.mediaRevision = UUID()
            let changed = try await settledReads(of: shown.masters, including: [1])
            XCTAssertEqual(changed, [1], "\(notification.rawValue): only the print shown is made again")
            shown.swipe(1)
            try await shown.assertShows(3)
            let next = try await settledReads(of: shown.masters, including: [1, 2, 3])
            XCTAssertEqual(next, [1, 2, 3], "\(notification.rawValue): the prints either side are made once more")
            shown.close()
        }
    }

    /// A Film being removed is hidden first, and the photo view that showed it closes: a print still to be made beside the
    /// shown one is not made any more. It waits its turn behind other prints, as `testAPictureNoLongerWaitedFor...`'s do.
    func testNoPrintIsMadeForAHiddenFilmOrAClosedPhotoView() async throws {
        for leaving in ["hidden", "closed"] {
            let shown = try await developedPhotos(5, opening: 2)
            _ = try await settledReads(of: shown.masters, including: [0, 1, 2])
            // Any Development changes the media, and the prints in hand are made again once it ends.
            try forgetReads(of: shown.masters)
            let other = try await developedDisposable(titled: "Synthetic other", in: shown.model)
            _ = try await settledReads(of: shown.masters, including: [0, 1, 2])
            let ahead = try await holdPrints(of: other.id, in: shown.model)
            try forgetReads(of: shown.masters)
            shown.swipe(1)
            try await shown.assertShows(3)
            XCTAssertFalse(ahead.isFinished, "Print 4 still waits its turn")
            if leaving == "hidden" {
                shown.model.hiddenFilms.insert(shown.film.id)
                shown.model.mediaRevision = UUID()
            } else { shown.close() }
            try await waitUntil { ahead.isFinished }
            let after = try await settledReads(of: shown.masters, including: [])
            XCTAssertEqual(after, [], leaving)
            shown.close()
        }
    }

    /// A print that cannot be made says so only as the shown print.
    func testAPrintThatCannotBeMadeFailsOnlyOnceItIsShown() async throws {
        let shown = try await developedPhotos(4, opening: 1)
        _ = try await settledReads(of: shown.masters, including: [0, 1])
        try Data("no picture".utf8).write(to: shown.masters[2])
        shown.swipe(1)
        _ = try await settledReads(of: shown.masters, including: [2])
        try await shown.assertShows(2)
        shown.swipe(1)
        try await waitUntil { shown.print == nil && !self.views(in: shown.window).contains { $0 is UIActivityIndicatorView } }
    }

    /// The crop box sits over the print made for the recipe's other edits as they are: its own crop, angle, quarter turns
    /// and vignette, which the box shows itself, change nothing; after Reset or another edit, the earlier print is never
    /// shown under it.
    func testTheCropBoxShowsOnlyThePrintMadeForTheEditsAsTheyAre() {
        var recipe = DarkroomRecipe(printExposureStops: 0.5, crop: Crop(x: 0.1, y: 0.1, width: 0.5, height: 0.5),
                                    rotationQuarterTurns: 1, straighteningDegrees: 2.5, vignetteStops: 2)
        let flat = UncroppedPrint.recipe(for: recipe)
        XCTAssertNil(flat.crop)
        XCTAssertNil(flat.straighteningDegrees)
        XCTAssertNil(flat.rotationQuarterTurns)
        XCTAssertNil(flat.vignetteStops, "The print under the box has no vignette")
        let made = UncroppedPrint(recipe: flat, picture: ZoomedPicture(), pixelSize: CGSize(width: 300, height: 200))
        XCTAssertTrue(made.matches(recipe))
        recipe.straighteningDegrees = -7.1
        recipe.crop = Crop(x: 0, y: 0, width: 0.3, height: 0.8)
        recipe.rotateLeft()
        recipe.vignetteStops = -1.5
        XCTAssertTrue(made.matches(recipe), "The box's own crop, angle and turns, and a vignette, show over the same print")
        var reset = recipe
        reset.resetToOriginal()
        XCTAssertFalse(made.matches(reset), "Reset needs its own print")
        var brighter = recipe
        brighter.printExposureStops = 1
        XCTAssertFalse(made.matches(brighter), "Another edit needs its own print")
    }

    /// Stops as the Darkroom shows and speaks them (DEC-11): in tenths, never "-0.0", and inside the limits.
    func testStopsTextShowsSpeaksAndKeepsTenthsInsideTheLimits() {
        XCTAssertEqual(StopsText.shown(0), "0.0 stops")
        XCTAssertEqual(StopsText.shown(-0.0000001), "0.0 stops")
        XCTAssertEqual(StopsText.shown(3), "3.0 stops")
        XCTAssertEqual(StopsText.shown(-3), "-3.0 stops")
        XCTAssertEqual(StopsText.shown(1.4999999), "1.5 stops")
        XCTAssertEqual(StopsText.spoken(0), "0 stops")
        XCTAssertEqual(StopsText.spoken(-0.0000001), "0 stops")
        XCTAssertEqual(StopsText.spoken(3), "plus 3 stops")
        XCTAssertEqual(StopsText.spoken(-3), "minus 3 stops")
        XCTAssertEqual(StopsText.spoken(1), "plus 1 stop")
        XCTAssertEqual(StopsText.spoken(-1.5), "minus 1.5 stops")
        XCTAssertEqual(StopsText.spoken(0.4, signed: false), "0.4 stops")
        XCTAssertEqual(StopsText.spoken(1, signed: false), "1 stop")
        let limits = DarkroomLimits.printExposureStops
        XCTAssertEqual(StopsText.tenths(3.0000000000000004, in: limits), 3)
        XCTAssertEqual(StopsText.tenths(-3.0000000000000004, in: limits), -3)
        XCTAssertEqual(StopsText.tenths(2.9999999999999996, in: limits), 3)
        XCTAssertEqual(StopsText.tenths(0.30000000000000004, in: limits), 0.3)
        XCTAssertEqual(StopsText.tenths(-0.04, in: limits).sign, .plus, "Never a negative zero")
        // Every position of both sliders is a recipe the renderer accepts.
        for step in -30...30 {
            let stops = StopsText.tenths(limits.lowerBound + Double(step + 30) * DarkroomLimits.exposureStep, in: limits)
            XCTAssertNoThrow(try NativePhotoRenderer.validate(DarkroomRecipe(printExposureStops: stops, dodgeBurnMasks: [
                LocalMask(kind: .dodge, points: [MaskPoint(x: 0.5, y: 0.5)], exposureStops: abs(stops))
            ]), camera: CameraCatalog.disposable1990s), "\(step)")
        }
    }

    /// A print whose saved recipe is outside the limits says so, and says how to print it again.
    func testAPrintOutsideTheDarkroomLimitsExplainsItselfAndTheWayBack() throws {
        let message = try XCTUnwrap(FailureCopy.message(for: NativeRenderError.invalidRecipe))
        XCTAssertTrue(message.contains("Reset to Original"))
        XCTAssertTrue(message.contains("developed photo is unchanged"))
        XCTAssertFalse(message.contains(FailureCopy.retry), "Not the general words, which name no cause")
    }

    func testPhotoFilmRowsKeepExposureCounts() throws {
        let film = try Film(camera: CameraCatalog.disposable1990s, title: "Synthetic roll")
        XCTAssertEqual(film.remainingLabel, "27 exposures left")
        XCTAssertEqual(film.remainingSpokenLabel, "27 exposures left")
        XCTAssertEqual(CameraCatalog.disposable1990s.capacityLabel, "27 exposures")
        XCTAssertEqual(CameraCatalog.disposable1990s.capacitySpokenLabel, "27 exposures")
    }

    func testMovieDurationTextRoundsPartialSecondsUpFromWholeFrames() {
        XCTAssertEqual(MovieDurationText.wholeSeconds(0), 0)
        XCTAssertEqual(MovieDurationText.wholeSeconds(-1), 0)
        XCTAssertEqual(MovieDurationText.wholeSeconds(MovieFrames.seconds(1)), 1, "One frame left is not 0:00")
        XCTAssertEqual(MovieDurationText.wholeSeconds(MovieFrames.seconds(30)), 1)
        XCTAssertEqual(MovieDurationText.wholeSeconds(MovieFrames.seconds(31)), 2)
        XCTAssertEqual(MovieDurationText.wholeSeconds(59.5), 60)
        XCTAssertEqual(MovieDurationText.wholeSeconds(120), 120)
        // Summed frame seconds can land a hair off the whole second; frames keep it exact.
        XCTAssertEqual(MovieDurationText.wholeSeconds(MovieFrames.seconds(4950)), 165)
        XCTAssertEqual(MovieDurationText.wholeSeconds(MovieFrames.seconds(5896)), 197)
    }

    func testMovieDurationTextClockAndSpokenForms() {
        let cases: [(Int, String, String)] = [
            (0, "0:00", "0 seconds"), (1, "0:01", "1 second"), (9, "0:09", "9 seconds"), (59, "0:59", "59 seconds"),
            (60, "1:00", "1 minute"), (61, "1:01", "1 minute 1 second"), (120, "2:00", "2 minutes"),
            (165, "2:45", "2 minutes 45 seconds"), (167, "2:47", "2 minutes 47 seconds"), (200, "3:20", "3 minutes 20 seconds"), (600, "10:00", "10 minutes"),
        ]
        for (seconds, clock, spoken) in cases {
            XCTAssertEqual(MovieDurationText.clock(seconds), clock)
            XCTAssertEqual(MovieDurationText.spoken(seconds), spoken)
        }
    }

    func testLoadSheetDescribesTheEntitlementThatLoadingWillUse() {
        XCTAssertEqual(LoadCopy.note(access: .active, trial: .unused, camera: CameraCatalog.disposable1990s, subscriptionsAvailable: true),
                       "This Film is included in your subscription. Your Camera cannot change after loading.")
        XCTAssertEqual(LoadCopy.note(access: .notPurchased, trial: .unused, camera: CameraCatalog.super8HomeMovie, subscriptionsAvailable: true),
                       "The first saved capture uses this iPhone's Trial. Your Camera and Movie Orientation cannot change after loading.")
        let consumed = DeviceTrialState.consumed(record: DeviceTrialConsumptionRecord(filmID: UUID(), consumedAt: Date()))
        XCTAssertEqual(LoadCopy.note(access: .expired, trial: consumed, camera: CameraCatalog.instant1970s, subscriptionsAvailable: true),
                       "This iPhone's Trial is used. A subscription is required to load another Film. Your Camera cannot change after loading.")
        XCTAssertEqual(LoadCopy.note(access: .notPurchased, trial: nil, camera: CameraCatalog.disposable1990s, subscriptionsAvailable: true),
                       "Your Camera cannot change after loading.")
        // Load Film fixes the Film Stock on the two Cameras that offer one (ADR 0014).
        XCTAssertEqual(LoadCopy.note(access: .active, trial: .unused, camera: CameraCatalog.mediumFormat6x6, subscriptionsAvailable: true),
                       "This Film is included in your subscription. Your Camera and Film Stock cannot change after loading.")
        XCTAssertEqual(LoadCopy.note(access: .notPurchased, trial: .unused, camera: CameraCatalog.cinema16mm, subscriptionsAvailable: true),
                       "The first saved capture uses this iPhone's Trial. Your Camera, Film Stock and Movie Orientation cannot change after loading.")
    }

    func testLoadSheetNeverSuggestsSubscribingInABuildWithoutSubscriptions() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("LoadCopyUnconfigured-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try JournalModel(root: root)
        XCTAssertFalse(model.billing.configured)
        let consumed = DeviceTrialState.consumed(record: DeviceTrialConsumptionRecord(filmID: UUID(), consumedAt: Date()))
        XCTAssertEqual(LoadCopy.note(access: model.billing.access, trial: consumed, camera: CameraCatalog.instant1970s,
                                     subscriptionsAvailable: model.billing.configured),
                       "This iPhone's Trial is used. Subscriptions are not available in this build. Your Camera cannot change after loading.")
        XCTAssertEqual(LoadCopy.note(access: model.billing.access, trial: .emptyFilmInProgress(filmID: UUID()), camera: CameraCatalog.super8HomeMovie,
                                     subscriptionsAvailable: model.billing.configured),
                       "This iPhone's Trial Film is already loaded. Open or delete it first. Your Camera and Movie Orientation cannot change after loading.")
    }

    func testEmptyFilmCannotDevelopAndCanBeDeleted() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("EmptyJournalIntegration-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try JournalModel(root: root)
        await model.recoverAtLaunch()
        let film = try model.repository.createFilm(camera: CameraCatalog.super8HomeMovie,
                                                   title: "Empty synthetic Movie", movieOrientation: .portrait)
        model.refresh()
        XCTAssertFalse(try XCTUnwrap(model.film(film.id)).canStartDevelopment)
        XCTAssertThrowsError(try model.repository.completeEarly(filmID: film.id, confirmedCaptureCount: 0))
        try await model.remove(film.id)
        XCTAssertNil(model.film(film.id))
    }

    func testLaunchAndResumeSaveUseReceiptOwnerBeforeShowingUsableCapacity() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("JournalPending-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let calls = JournalReceiptCalls()
        let store = KeychainDeviceTrialStore(calls: calls)
        let owner = try TrialCoordinator(root: root, store: store)
        let film = try await owner.start(camera: CameraCatalog.disposable1990s, title: "Pending private capture")
        let repository = try FilmRepository(rootURL: root)
        let files = try CapturedMediaFiles(directory: repository.captureStagingDirectory(filmID: film.id))
        let source = try files.savePhoto(syntheticPhoto(), id: UUID())
        calls.rejectUpdate = true
        let receiver = try await owner.receiver(filmID: film.id)
        do { try await receiver.commit(.photoSaved(source)); XCTFail("Unknown save must remain pending") } catch { }
        let model = try JournalModel(root: root, trialStore: store)
        XCTAssertTrue(model.hasPendingSave(film.id))
        await model.recoverAtLaunch()
        XCTAssertTrue(model.hasPendingSave(film.id))
        XCTAssertEqual(model.film(film.id)?.savedCaptureCount, 0)
        XCTAssertNotNil(model.alert)
        do { try await model.develop(film.id); XCTFail("Cannot develop a pending capture") }
        catch JournalError.operationInProgress { }
        calls.rejectUpdate = false
        try await model.recoverCapture(film.id)
        XCTAssertFalse(model.hasPendingSave(film.id))
        XCTAssertEqual(model.film(film.id)?.savedCaptureCount, 1)
        XCTAssertEqual(model.film(film.id)?.remainingExposures, 26)
        XCTAssertEqual(model.film(film.id)?.captures.first?.revealState, .sealed)
        XCTAssertFalse(FileManager.default.fileExists(atPath: source.path))
        XCTAssertFalse(calls.calledOnMain, "UI-originated recovery must not call Security on main")
        XCTAssertEqual(try store.read()?.consumedCaptureID, source.lastPathComponent)
        try await model.remove(film.id)
        XCTAssertNil(model.film(film.id))
        guard case .consumed = try await model.trial.state() else { return XCTFail("Delete cannot refund") }
    }

    func testWholeFilmDeletionCanRemoveUnresolvedSaveWithoutReadingUnavailableKeychain() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("JournalUnknownDelete-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let calls = JournalReceiptCalls()
        let store = KeychainDeviceTrialStore(calls: calls)
        let model = try JournalModel(root: root, trialStore: store)
        await model.recoverAtLaunch()
        let film = try await model.trial.start(camera: CameraCatalog.instant1970s, title: "Unknown first save")
        let files = try CapturedMediaFiles(directory: model.repository.captureStagingDirectory(filmID: film.id))
        let source = try files.savePhoto(syntheticPhoto(), id: UUID())
        calls.hideReadAfterUpdate = true
        let receiver = try await model.trial.receiver(filmID: film.id)
        do { try await receiver.commit(.photoSaved(source)); XCTFail("Readback unavailable") } catch { }
        model.refresh()
        XCTAssertTrue(model.hasPendingSave(film.id))
        try await model.remove(film.id)
        XCTAssertNil(model.film(film.id))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("Staging/\(film.id)").path))
        calls.makeReadable()
        guard case .consumed = try await model.trial.state() else { return XCTFail("Unknown committed outcome cannot refund") }
    }

    func testFilmDeletedBetweenListingAndPendingSaveCheckLeavesTheJournalWithoutAnAlert() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("JournalConcurrentDelete-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try JournalModel(root: root)
        let kept = try model.repository.createFilm(camera: CameraCatalog.disposable1990s,
                                                   title: "Synthetic kept roll", access: .subscription)
        let deleted = try model.repository.createFilm(camera: CameraCatalog.mediumFormat6x6,
                                                      title: "Synthetic deleted roll", filmStock: .color, access: .subscription)
        let files = try CapturedMediaFiles(directory: model.repository.captureStagingDirectory(filmID: kept.id))
        _ = try files.savePhoto(syntheticPhoto(), id: UUID())
        // Another owner deletes a Film once the Journal has listed it, before its pending-save check.
        withObservationTracking { _ = model.films } onChange: {
            do { try FilmRepository(rootURL: root).deleteFilm(filmID: deleted.id) }
            catch { XCTFail("Concurrent deletion failed: \(error)") }
        }
        model.refresh()
        XCTAssertEqual(try model.repository.allFilms().map(\.id), [kept.id])
        XCTAssertNil(model.alert, model.alert?.message ?? "")
        XCTAssertEqual(model.films.map(\.id), [kept.id])
        XCTAssertEqual(model.pendingFilms, [kept.id])
        XCTAssertTrue(model.hasPendingSave(kept.id))
    }

    /// A Disposable Film with one photo, developed by the app's own Development.
    private func developedDisposable(titled title: String, in model: JournalModel) async throws -> Film {
        let film = try model.repository.createFilm(camera: CameraCatalog.disposable1990s, title: title, access: .subscription)
        try model.repository.savePhotoCapture(filmID: film.id, sourceData: try syntheticPhoto())
        _ = try model.repository.completeEarly(filmID: film.id, confirmedCaptureCount: 1)
        try await model.develop(film.id)
        return film
    }

    /// The photo view open at one print of a Disposable Film, each print of a tone of its own.
    @MainActor private final class ShownPhotos {
        let model: JournalModel
        let film: Film
        let masters: [URL]
        let window: UIWindow
        let host: UIViewController
        let probe: PhotoViewProbe
        private let prints: [Data]

        /// `prints` are made before the masters' reads are counted, so that a check of the screen reads none.
        init(model: JournalModel, film: Film, masters: [URL], prints: [Data], window: UIWindow, host: UIViewController,
             probe: PhotoViewProbe) {
            (self.model, self.film, self.masters, self.prints) = (model, film, masters, prints)
            (self.window, self.host, self.probe) = (window, host, probe)
        }

        var print: PrintZoomScrollView? { scrolls(in: window).first }

        func swipe(_ step: Int) { print?.swipe?(step) }

        func close() { window.isHidden = true; window.rootViewController = nil }

        /// Waits until the picture on screen has the tone of the print at `sequence`, or of `print`.
        func assertShows(_ sequence: Int, as print: Data? = nil, line: UInt = #line) async throws {
            let expected = tone(of: try XCTUnwrap(UIImage(data: print ?? prints[sequence - 1])))
            let deadline = ContinuousClock.now + .seconds(60)
            while true {
                let onScreen = picture.map(tone(of:))
                if let onScreen, abs(onScreen - expected) <= 3 { return }
                guard ContinuousClock.now < deadline else {
                    return XCTFail("Print \(sequence) has tone \(expected), the screen \(String(describing: onScreen))", line: line)
                }
                try await Task.sleep(for: .milliseconds(5))
            }
        }

        private var picture: UIImage? {
            guard let print else { return nil }
            return (print.viewForZooming(in: print)?.subviews.first as? UIImageView)?.image
        }

        private func scrolls(in view: UIView) -> [PrintZoomScrollView] {
            (view as? PrintZoomScrollView).map { [$0] } ?? view.subviews.flatMap { scrolls(in: $0) }
        }

        private func tone(of image: UIImage) -> Int {
            var pixel: UInt8 = 0
            let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 1,
                                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            context?.draw(image.cgImage!, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return Int(pixel)
        }
    }

    private func developedPhotos(_ count: Int, opening sequence: Int, isInstantReveal: Bool = false) async throws -> ShownPhotos {
        // Spotlight leaves a .noindex folder alone, so nothing but the app reads the masters.
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("JournalIntegration-\(UUID()).noindex")
        let model = try JournalModel(root: root)
        await model.recoverAtLaunch()
        let film = try model.repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Synthetic", access: .subscription)
        for print in 1...count {
            try model.repository.savePhotoCapture(filmID: film.id, sourceData: try photo(tone: CGFloat(print) / CGFloat(count + 1)))
        }
        _ = try model.repository.completeEarly(filmID: film.id, confirmedCaptureCount: count)
        try await model.develop(film.id)
        let masters = try (1...count).map {
            try model.repository.revealedAsset(filmID: film.id, sequenceNumber: $0, kind: .master).url
        }
        var prints: [Data] = []
        for print in 1...count { prints.append(try await model.processor.photo(filmID: film.id, sequence: print)) }
        try forgetReads(of: masters)
        let window = UIWindow(windowScene: try await hostWindowScene())
        let probe = PhotoViewProbe()
        let host = UIHostingController(rootView: PhotoView(filmID: film.id, sequence: sequence, isInstantReveal: isInstantReveal)
            .environment(model).environment(\.photoViewProbe, probe))
        window.rootViewController = host
        window.makeKeyAndVisible()
        let shown = ShownPhotos(model: model, film: film, masters: masters, prints: prints, window: window, host: host, probe: probe)
        addTeardownBlock { @MainActor in
            shown.close()
            try? FileManager.default.removeItem(at: root)
        }
        try await waitUntil { shown.print != nil }
        return shown
    }

    private func photo(tone: CGFloat) throws -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 128, height: 96), format: format).image {
            UIColor(white: tone, alpha: 1).setFill()
            $0.fill(CGRect(x: 0, y: 0, width: 128, height: 96))
        }
        return try XCTUnwrap(image.jpegData(compressionQuality: 0.9))
    }

    private static let longAgo = Date(timeIntervalSince1970: 1_000_000_000)

    /// Sets the files' access times far back; the next read of one sets it to now.
    private func forgetReads(of files: [URL]) throws {
        for file in files {
            var times = [timespec(tv_sec: Int(Self.longAgo.timeIntervalSince1970), tv_nsec: 0), timespec(tv_sec: 0, tv_nsec: Int(UTIME_OMIT))]
            guard utimensat(AT_FDCWD, file.path, &times, 0) == 0 else { throw CocoaError(.fileWriteUnknown) }
        }
    }

    /// The places of the files read since `forgetReads`, once those at `needed` are among them and no more has been read
    /// for a second.
    private func settledReads(of files: [URL], including needed: [Int]) async throws -> Set<Int> {
        func reads() throws -> Set<Int> {
            Set(try files.indices.filter {
                var status = stat()
                guard lstat(files[$0].path, &status) == 0 else { throw CocoaError(.fileReadUnknown) }
                return status.st_atimespec.tv_sec != Int(Self.longAgo.timeIntervalSince1970)
            })
        }
        try await waitUntil { (try? reads().isSuperset(of: needed)) == true }
        var last = try reads()
        while true {
            try await Task.sleep(for: .seconds(1))
            let now = try reads()
            if now == last { return now }
            last = now
        }
    }

    private final class HeldPrints {
        var isFinished = false
    }

    /// Asks for enough prints that whatever is asked for once this returns waits behind them for a second or more.
    private func holdPrints(of filmID: UUID, in model: JournalModel) async throws -> HeldPrints {
        let held = HeldPrints()
        let edit = DarkroomRecipe(printExposureStops: 0.5)
        Task {
            await withTaskGroup(of: Void.self) { group in
                for _ in 0..<300 { group.addTask { _ = try? await model.processor.photo(filmID: filmID, sequence: 1, recipe: edit) } }
            }
            held.isFinished = true
        }
        try await Task.sleep(for: .milliseconds(100))
        return held
    }

    private func views(in view: UIView) -> [UIView] {
        [view] + view.subviews.flatMap { views(in: $0) }
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(60)
        while !condition() {
            guard ContinuousClock.now < deadline else {
                XCTFail("Timed out waiting for the Journal")
                throw CancellationError()
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}

/// The error the production store raises when Keychain returns `status`.
private func trialRecordFailure(_ status: OSStatus) -> Error {
    do { _ = try KeychainDeviceTrialStore(calls: FailingReceiptCalls(status: status)).read() }
    catch { return error }
    XCTFail("Keychain status \(status) did not fail the Trial record read")
    return CancellationError()
}

private struct FailingReceiptCalls: TrialKeychainCalling {
    let status: OSStatus
    func read(service: String) -> TrialKeychainRead { TrialKeychainRead(status: status, data: nil) }
    func add(service: String, data: Data) -> OSStatus { status }
    func update(service: String, data: Data) -> OSStatus { status }
}

private final class JournalReceiptCalls: TrialKeychainCalling, Sendable {
    private struct State {
        var data = try! JSONEncoder().encode(DeviceTrialRecord())
        var rejectUpdate = false
        var hideReadAfterUpdate = false
        var unreadable = false
        var onMain = false
    }
    private let state = Mutex(State())
    var rejectUpdate: Bool {
        get { state.withLock { $0.rejectUpdate } }
        set { state.withLock { $0.rejectUpdate = newValue } }
    }
    var hideReadAfterUpdate: Bool {
        get { state.withLock { $0.hideReadAfterUpdate } }
        set { state.withLock { $0.hideReadAfterUpdate = newValue } }
    }
    var calledOnMain: Bool { state.withLock { $0.onMain } }
    func makeReadable() { state.withLock { $0.unreadable = false; $0.hideReadAfterUpdate = false } }
    func read(service: String) -> TrialKeychainRead {
        state.withLock {
            $0.onMain = $0.onMain || Thread.isMainThread
            return TrialKeychainRead(status: $0.unreadable ? errSecInteractionNotAllowed : errSecSuccess,
                data: $0.unreadable ? nil : $0.data)
        }
    }
    func add(service: String, data: Data) -> OSStatus { errSecDuplicateItem }
    func update(service: String, data: Data) -> OSStatus {
        state.withLock {
            $0.onMain = $0.onMain || Thread.isMainThread
            if !$0.rejectUpdate { $0.data = data }
            $0.unreadable = $0.hideReadAfterUpdate
            return $0.rejectUpdate ? errSecNotAvailable : errSecSuccess
        }
    }
}

/// Records the frames a hosted `DarkroomLayout` gives a stand-in print and its controls.
@MainActor @Observable
private final class DarkroomLayoutProbe {
    var error: String?
    /// Height added under the stand-in controls.
    var extraControlsHeight: CGFloat = 0
    var dynamicTypeSize = DynamicTypeSize.large
    /// Whether the layout is told it has a compact vertical size class.
    var landscape = false
    /// The number of stand-in tool buttons.
    var toolCount = 1
    /// The height the layout is given, or the window's.
    var height: CGFloat?
    @ObservationIgnored var printFrame = CGRect.null
    @ObservationIgnored var controlsFrame = CGRect.null
    @ObservationIgnored var toolFrames: [Int: CGRect] = [:]
    var toolsFrame: CGRect { toolFrames[0] ?? .null }
}

private struct DarkroomLayoutProbeView: View {
    let probe: DarkroomLayoutProbe

    var body: some View {
        DarkroomLayout(rendering: false, error: probe.error) {
            Color.gray.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { probe.printFrame = $0 }
        } tools: {
            // Stand-in tool buttons, each in portrait the whole row's height. Like the Darkroom's, they stop growing with
            // the text size at the largest ordinary size.
            ForEach(0..<probe.toolCount, id: \.self) { index in
                Button { } label: { Image(systemName: "sun.max").frame(maxWidth: .infinity, minHeight: 44) }
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { probe.toolFrames[index] = $0 }
            }
        } controls: {
            VStack(spacing: 18) {
                Text("Exposure").font(.headline)
                Slider(value: .constant(0.5))
                Color.clear.frame(height: probe.extraControlsHeight)
            }.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { probe.controlsFrame = $0 }
        } resetToOriginal: { }
        .dynamicTypeSize(probe.dynamicTypeSize)
        .transformEnvironment(\.verticalSizeClass) { if probe.landscape { $0 = .compact } }
        .frame(height: probe.height)
    }
}

private struct DarkroomLayoutDidNotSettle: Error {}
