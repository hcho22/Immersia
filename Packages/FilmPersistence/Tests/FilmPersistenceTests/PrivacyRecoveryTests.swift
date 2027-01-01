import FilmDomain
@testable import FilmPersistence
import Foundation
import XCTest

final class PrivacyRecoveryTests: XCTestCase {
    func testRenderExportWorkIsRetiredWithDiscardAndInterruptedWorkClearsOnRecovery() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = try FilmRepository(rootURL: root)
        let film = try repository.createFilm(camera: CameraCatalog.instant1970s, title: "Synthetic work")
        try repository.savePhotoCapture(filmID: film.id, sourceData: Data("source".utf8))
        try revealTestInstant(repository, filmID: film.id)
        let work = root.appendingPathComponent("Work/\(film.id)/Export-interrupted")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        try Data("private exported pixels".utf8).write(to: work.appendingPathComponent("print.jpg"))
        try repository.discardRevealedCapture(filmID: film.id, sequenceNumber: 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: work.path))
        let orphanWork = root.appendingPathComponent("Work/\(UUID())/Render-interrupted")
        try FileManager.default.createDirectory(at: orphanWork, withIntermediateDirectories: true)
        try Data("orphan pixels".utf8).write(to: orphanWork.appendingPathComponent("clip.mov"))
        try repository.recover()
        XCTAssertFalse(FileManager.default.fileExists(atPath: orphanWork.path))
        XCTAssertEqual(try repository.film(id: film.id).discardedPlaceholderSequenceNumbers, [1])
    }

    /// ADR 0038: a launch keeps what was prepared for a Film still to develop, and clears what a stop left half made and
    /// everything prepared for a Film that is developed or gone.
    func testRecoveryKeepsPreparedCapturesOnlyForAFilmStillToDevelop() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = try FilmRepository(rootURL: root)
        let camera = CameraCatalog.disposable1990s
        let unfinished = try repository.createFilm(camera: camera, title: "Unfinished")
        let developed = try repository.createFilm(camera: camera, title: "Developed")
        for film in [unfinished, developed] { try repository.savePhotoCapture(filmID: film.id, sourceData: Data("source".utf8)) }
        try repository.completeEarly(filmID: developed.id)
        try await developTestFilm(repository, filmID: developed.id)
        for filmID in [unfinished.id, developed.id, UUID()] {
            let made = root.appendingPathComponent("Work/\(filmID)/\(UUID())/developed.jpg")
            try FileManager.default.createDirectory(at: made.deletingLastPathComponent(), withIntermediateDirectories: true)
            try testPhotoData().write(to: made)
            try await PreparedCaptures(rootURL: root, filmID: filmID).keep(made, sequenceNumber: 1, origin: "origin", camera: camera)
            try Data("half made".utf8).write(to: made)
        }

        try FilmRepository(rootURL: root).recover()
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("Work").path), ["\(unfinished.id)"])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("Work/\(unfinished.id)").path), ["Prepared"])
        let kept = try XCTUnwrap(PreparedCaptures(rootURL: root, filmID: unfinished.id).take(sequenceNumber: 1, origin: "origin"))
        XCTAssertEqual(kept.data, try testPhotoData())
    }

    /// An iPhone gives the folder the app shares with its mini-app as /private/var/..., and Foundation drops the /private
    /// only from a path that exists. A Film's folders that were never made, or already gone, then read as outside the
    /// store, and their deletion stayed unfinished: every later opening of the store failed, and Group Films with it.
    func testADeletedFilmLeavesAStoreThatOpensWhereTheIPhoneSpellsItsFolderWithPrivate() throws {
        let root = URL(filePath: "/private" + makeRoot().path, directoryHint: .isDirectory)
        XCTAssertTrue(root.path.hasPrefix("/private/var/"), "The spelling an iPhone gives the shared folder")
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = try FilmRepository(rootURL: root)
        let empty = try repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Nothing shot")
        let shot = try repository.createFilm(camera: CameraCatalog.disposable1990s, title: "One picture")
        try repository.savePhotoCapture(filmID: shot.id, sourceData: Data("source".utf8))
        for folder in ["Staging", "Work"] {
            try FileManager.default.createDirectory(at: root.appending(path: folder), withIntermediateDirectories: true)
        }

        for film in [empty, shot] {
            XCTAssertNoThrow(try repository.deleteFilm(filmID: film.id), film.title)
        }
        XCTAssertNoThrow(try FilmRepository(rootURL: root).recover(), "The next launch opens the store")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.appending(path: "Media").path), [])
    }

    /// What the builds before left behind on such an iPhone: the deleted Film's folder by its name alone.
    func testADeletionAnEarlierBuildCouldNotFinishEndsAtTheNextLaunch() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = try FilmRepository(rootURL: root)
        let filmID = UUID()
        try repository.database.enqueueDeletion(filmID: filmID, relativePath: filmID.uuidString)

        XCTAssertNoThrow(try repository.recover())
        XCTAssertEqual(try repository.database.pendingDeletionPaths(), [])
    }

    func testConcurrentCaptureAndRenderCannotOverwriteDiscardedStateAcrossConnections() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = try FilmRepository(rootURL: root)
        let film = try repository.createFilm(camera: CameraCatalog.instant1970s, title: "Synthetic")
        try repository.savePhotoCapture(filmID: film.id, sourceData: Data("discard-me".utf8))
        try revealTestInstant(repository, filmID: film.id)
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask {
                let worker = try FilmRepository(rootURL: root)
                try worker.discardRevealedCapture(filmID: film.id, sequenceNumber: 1)
            }
            group.addTask {
                let worker = try FilmRepository(rootURL: root)
                do {
                    try worker.writeDevelopedMaster(filmID: film.id, sequenceNumber: 1, data: Data("render".utf8))
                } catch PersistenceError.captureRemoved { }
                catch PersistenceError.treatmentConflict { }
            }
            for sequence in 2...8 {
                group.addTask {
                    let worker = try FilmRepository(rootURL: root)
                    try worker.savePhotoCapture(filmID: film.id, sourceData: Data("source-\(sequence)".utf8))
                }
            }
            try await group.waitForAll()
        }
        let after = try repository.film(id: film.id)
        XCTAssertEqual(after.savedCaptureCount, 8)
        XCTAssertEqual(after.remainingExposures, 2)
        XCTAssertEqual(after.discardedPlaceholderSequenceNumbers, [1])
        XCTAssertFalse(try repository.assetExists(filmID: film.id, sequenceNumber: 1, kind: .master))
        XCTAssertFalse(try repository.assetExists(filmID: film.id, sequenceNumber: 1, kind: .source))
        for sequence in 2...8 {
            XCTAssertTrue(try repository.assetExists(filmID: film.id, sequenceNumber: sequence, kind: .source))
        }
    }

    func testPartialDiscardFailureKeepsTombstoneRejectsLateMasterAndResumesAfterReopen() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let manager = FailingRemovalFileManager()
        var repository = try FilmRepository(rootURL: root, fileManager: manager)
        let film = try repository.createFilm(camera: CameraCatalog.instant1970s, title: "Synthetic")
        try repository.savePhotoCapture(filmID: film.id, sourceData: Data("first-source".utf8))
        try repository.savePhotoCapture(filmID: film.id, sourceData: Data("surviving-source".utf8))
        try revealTestInstant(repository, filmID: film.id)
        manager.failAtLastPathComponents = ["source-1.bin"]

        XCTAssertThrowsError(try repository.discardRevealedCapture(filmID: film.id, sequenceNumber: 1))
        XCTAssertEqual(try repository.film(id: film.id).discardedPlaceholderSequenceNumbers, [1])
        XCTAssertFalse(try repository.assetExists(filmID: film.id, sequenceNumber: 1, kind: .source))
        let directory = root.appendingPathComponent("Media/\(film.id.uuidString)")
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.appendingPathComponent("master-1.bin").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.appendingPathComponent("source-1.bin").path))
        XCTAssertThrowsError(try repository.writeDevelopedMaster(
            filmID: film.id, sequenceNumber: 1, data: Data("late-render".utf8)
        )) { XCTAssertEqual($0 as? PersistenceError, .captureRemoved) }

        repository = try FilmRepository(rootURL: root)
        try repository.recover()
        try repository.recover()
        let retried = try repository.discardRevealedCapture(filmID: film.id, sequenceNumber: 1)
        XCTAssertEqual(retried.discardedPlaceholderSequenceNumbers, [1])
        XCTAssertEqual(retried.remainingExposures, 8)
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.appendingPathComponent("source-1.bin").path))
        XCTAssertEqual(try Data(contentsOf: directory.appendingPathComponent("source-2.bin")), Data("surviving-source".utf8))
    }

    func testDiscardKeepsTombstoneWhenExistingStagedCopyCannotBeInspected() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = try FilmRepository(rootURL: root)
        let film = try repository.createFilm(camera: CameraCatalog.instant1970s, title: "Synthetic")
        let captureID = "\(UUID().uuidString).photo"
        try repository.savePhotoCapture(filmID: film.id, sourceData: Data("first-source".utf8), captureID: captureID)
        try repository.savePhotoCapture(filmID: film.id, sourceData: Data("surviving-source".utf8))
        try revealTestInstant(repository, filmID: film.id)
        // A staged copy left by an interrupted backend cleanup; launch recovery never sweeps Staging.
        let staging = try repository.captureStagingDirectory(filmID: film.id)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        let residual = staging.appendingPathComponent(captureID)
        try Data("private staged pixels".utf8).write(to: residual)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: staging.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: staging.path) }

        XCTAssertThrowsError(try repository.discardRevealedCapture(filmID: film.id, sequenceNumber: 1)) {
            XCTAssertEqual(($0 as? CocoaError)?.code, .fileWriteNoPermission)
        }
        XCTAssertEqual(try repository.film(id: film.id).discardedPlaceholderSequenceNumbers, [1])
        XCTAssertThrowsError(try repository.hasPendingCapture(filmID: film.id)) {
            XCTAssertEqual(($0 as? CocoaError)?.code, .fileReadNoPermission)
        }

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: staging.path)
        XCTAssertTrue(FileManager.default.fileExists(atPath: residual.path))
        try FilmRepository(rootURL: root).recover()
        XCTAssertFalse(FileManager.default.fileExists(atPath: residual.path))
        XCTAssertFalse(try repository.hasPendingCapture(filmID: film.id))
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("Media/\(film.id.uuidString)/source-2.bin")),
                       Data("surviving-source".utf8))
    }

    func testFailedWholeFilmCleanupRemainsDeletedAndRetryFinishesWithoutTouchingAnotherFilm() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let manager = FailingRemovalFileManager()
        var repository = try FilmRepository(rootURL: root, fileManager: manager)
        let film = try repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Synthetic deleted")
        let survivor = try repository.createFilm(camera: CameraCatalog.mediumFormat6x6, title: "Synthetic survivor", filmStock: .color)
        try repository.savePhotoCapture(filmID: film.id, sourceData: Data("private-source".utf8))
        try repository.savePhotoCapture(filmID: survivor.id, sourceData: Data("survivor".utf8))
        manager.failAtLastPathComponents = [film.id.uuidString]

        XCTAssertThrowsError(try repository.deleteFilm(filmID: film.id))
        XCTAssertThrowsError(try repository.film(id: film.id)) {
            XCTAssertEqual($0 as? PersistenceError, .filmNotFound)
        }
        XCTAssertThrowsError(try repository.savePhotoCapture(filmID: film.id, sourceData: Data("late-save".utf8)))
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent("Media/\(film.id.uuidString)").path))

        repository = try FilmRepository(rootURL: root)
        try repository.deleteFilm(filmID: film.id)
        try repository.recover()
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("Media/\(film.id.uuidString)").path))
        XCTAssertEqual(try repository.film(id: survivor.id).savedCaptureCount, 1)
        XCTAssertTrue(try repository.assetExists(filmID: survivor.id, sequenceNumber: 1, kind: .source))
    }

    func testRecoveryCleansEveryOtherFilmAndSweepWhenOneTombstoneCannotBeRemoved() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let failing = FailingRemovalFileManager()
        let repository = try FilmRepository(rootURL: root, fileManager: failing)
        let discarded = try repository.createFilm(camera: CameraCatalog.instant1970s, title: "Synthetic discarded")
        try repository.savePhotoCapture(filmID: discarded.id, sourceData: Data("first".utf8), captureID: "stuck.photo")
        try revealTestInstant(repository, filmID: discarded.id)
        let staging = try repository.captureStagingDirectory(filmID: discarded.id)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        let stuck = staging.appendingPathComponent("stuck.photo")
        try Data("private staged pixels".utf8).write(to: stuck)
        failing.failAtLastPathComponents = ["stuck.photo"]
        XCTAssertThrowsError(try repository.discardRevealedCapture(filmID: discarded.id, sequenceNumber: 1))

        let deleted = try repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Synthetic deleted")
        try repository.savePhotoCapture(filmID: deleted.id, sourceData: Data("private".utf8))
        let deletedStaging = try repository.captureStagingDirectory(filmID: deleted.id)
        let deletedWork = root.appendingPathComponent("Work/\(deleted.id)/Render-interrupted")
        for directory in [deletedStaging, deletedWork] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try Data("private".utf8).write(to: directory.appendingPathComponent("leftover"))
        }
        failing.failAtLastPathComponents = ["stuck.photo", deleted.id.uuidString]
        // The process exits before deleting the Film's files; its tombstones remain.
        XCTAssertThrowsError(try repository.deleteFilm(filmID: deleted.id))
        let temporary = root.appendingPathComponent("Temporary/interrupted-copy")
        try Data("private".utf8).write(to: temporary)

        failing.failAtLastPathComponents = ["stuck.photo"]
        XCTAssertThrowsError(try FilmRepository(rootURL: root, fileManager: failing).recover()) {
            XCTAssertEqual(($0 as? CocoaError)?.code, .fileWriteNoPermission)
        }
        for removed in [root.appendingPathComponent("Media/\(deleted.id)"), deletedStaging,
                        root.appendingPathComponent("Work/\(deleted.id)"), temporary] {
            XCTAssertFalse(FileManager.default.fileExists(atPath: removed.path), removed.lastPathComponent)
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: stuck.path), "The failed tombstone stays for the next retry")

        try FilmRepository(rootURL: root).recover()
        XCTAssertFalse(FileManager.default.fileExists(atPath: stuck.path))
    }

    /// A removed picture whose deletion the store cannot record keeps its tombstone, and the store opens all the same. A
    /// constraint that SQLite checks only at COMMIT stands in for a write the iPhone refuses there.
    func testADeletionTheStoreCannotRecordLeavesItReadableAndIsTriedAgain() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = try FilmRepository(rootURL: root)
        let kept = try repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Synthetic kept")
        let path = "Media/\(UUID())"
        try FileManager.default.createDirectory(at: root.appendingPathComponent(path), withIntermediateDirectories: true)
        try repository.database.enqueueDeletion(filmID: UUID(), relativePath: path)
        try repository.database.execute("CREATE TABLE refused (film_id TEXT REFERENCES films(id) DEFERRABLE INITIALLY DEFERRED);")
        try repository.database.execute("""
            CREATE TRIGGER refuse AFTER DELETE ON pending_deletions BEGIN INSERT INTO refused VALUES ('no Film'); END;
            """)

        XCTAssertNotNil(try repository.removeLeftovers())
        XCTAssertEqual(try repository.database.pendingDeletionPaths(), [path])
        XCTAssertEqual(try repository.allFilms().map(\.id), [kept.id])
        try repository.database.execute("DROP TRIGGER refuse;")
        XCTAssertNil(try repository.removeLeftovers())
        XCTAssertEqual(try repository.database.pendingDeletionPaths(), [])
    }

    func testOrphanSweepThatCannotReadAFilmFolderFailsInsteadOfReportingSuccess() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = try FilmRepository(rootURL: root)
        let film = try repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Synthetic")
        try repository.savePhotoCapture(filmID: film.id, sourceData: Data("kept".utf8))
        let folder = root.appendingPathComponent("Media/\(film.id.uuidString)")
        let orphan = folder.appendingPathComponent("source-2.bin")
        try Data("moved before its debit committed".utf8).write(to: orphan)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }

        XCTAssertThrowsError(try repository.recover()) {
            XCTAssertEqual(($0 as? CocoaError)?.code, .fileReadNoPermission)
        }

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
        try repository.recover()
        XCTAssertFalse(FileManager.default.fileExists(atPath: orphan.path))
        XCTAssertTrue(try repository.assetExists(filmID: film.id, sequenceNumber: 1, kind: .source))
    }

    func testFailedDurableMoveLeavesNoPrivateTemporaryCopy() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = try FilmRepository(rootURL: root)
        let film = try repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Synthetic")
        try repository.savePhotoCapture(filmID: film.id, sourceData: Data("first".utf8))
        let folder = root.appendingPathComponent("Media/\(film.id.uuidString)")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }

        XCTAssertThrowsError(try repository.savePhotoCapture(filmID: film.id, sourceData: Data("second".utf8)))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("Temporary").path), [])
        XCTAssertEqual(try repository.film(id: film.id).savedCaptureCount, 1)
    }

    func testMovieRemovalRetiresAssemblyBeforeFailedCleanupAndRejectsLateClipOrOldPlan() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let manager = FailingRemovalFileManager()
        var repository = try FilmRepository(rootURL: root, fileManager: manager)
        let film = try repository.createFilm(
            camera: CameraCatalog.super8HomeMovie, title: "Synthetic", movieOrientation: .landscape
        )
        for sequence in 1...2 {
            try repository.saveMovieClip(
                filmID: film.id, sourceData: Data("source-\(sequence)".utf8),
                durationSeconds: 0.5, orientation: .portrait
            )
        }
        try repository.completeEarly(filmID: film.id)
        try await developTestFilm(repository, filmID: film.id)
        let surviving = try Data(contentsOf: repository.mediaAsset(filmID: film.id, sequenceNumber: 1, kind: .clip)!.url)
        let retiredURL = try repository.mediaAsset(filmID: film.id, sequenceNumber: 0, kind: .movie)!.url
        let verifiedSurvivor = try await VerifiedMedia.movie(at: repository.mediaAsset(filmID: film.id, sequenceNumber: 1, kind: .clip)!.url)
        manager.failAtLastPathComponents = [retiredURL.lastPathComponent]
        XCTAssertThrowsError(try repository.discardRevealedCapture(filmID: film.id, sequenceNumber: 2))
        XCTAssertFalse(try repository.assembledMovieExists(filmID: film.id))
        XCTAssertEqual(try repository.film(id: film.id).playableMovieClipSequenceNumbers, [1])
        XCTAssertThrowsError(try repository.writeDevelopedClip(filmID: film.id, sequenceNumber: 2, data: Data("late-clip".utf8))) {
            XCTAssertEqual($0 as? PersistenceError, .captureRemoved)
        }
        XCTAssertThrowsError(try repository.writeAssembledMovie(
            filmID: film.id, data: Data("stale-rebuild".utf8), clipSequenceNumbers: [1, 2]
        ))

        repository = try FilmRepository(rootURL: root)
        try repository.recover()
        let directory = root.appendingPathComponent("Media/\(film.id.uuidString)")
        XCTAssertFalse(FileManager.default.fileExists(atPath: retiredURL.path))
        XCTAssertEqual(try Data(contentsOf: directory.appendingPathComponent("clip-1.mov")), surviving)
        try repository.writeAssembledMovie(filmID: film.id, data: surviving, clipSequenceNumbers: [1], verification: verifiedSurvivor)
        XCTAssertTrue(try repository.assembledMovieExists(filmID: film.id))
        XCTAssertEqual(try repository.film(id: film.id).consumedMovieSeconds, 1)
    }

    private func makeRoot() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("PrivacyRecoveryTests-\(UUID())")
    }
}

final class FailingRemovalFileManager: FileManager, @unchecked Sendable {
    var failAtLastPathComponents: Set<String> = []

    override func removeItem(at url: URL) throws {
        if failAtLastPathComponents.contains(url.lastPathComponent) {
            throw CocoaError(.fileWriteNoPermission)
        }
        try super.removeItem(at: url)
    }
}
