import FilmDomain
import FilmPersistence
import FilmRuntime
import Foundation
import NativeAdapters
import RenderFixtures
import XCTest

final class CaptureRecoveryIntegrationTests: XCTestCase {
    func testNativeJournalReopenPreservesDateAndLostAcknowledgementDoesNotDebitTwice() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("CaptureRecoveryTests-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let fixtures = root.appendingPathComponent("Fixtures")
        _ = try await RenderFixtureGenerator.writeFixtures(outputDirectory: fixtures)
        let data = try Data(contentsOf: fixtures.appendingPathComponent("synthetic-developed-photo.jpg"))
        let repository = try FilmRepository(rootURL: root)
        let film = try repository.createFilm(camera: CameraCatalog.instant1970s, title: "Synthetic")
        let staging = try repository.captureStagingDirectory(filmID: film.id)
        let files = try CapturedMediaFiles(directory: staging)
        let id = UUID(), date = Date(timeIntervalSince1970: 5_000)
        try files.prepare(PendingCaptureRecord(id: id, mediaKind: .photo, createdAt: date))
        let photo = try files.savePhoto(data, id: id)
        let store = MemoryDeviceStore()
        let receiver = try await TrialCoordinator(root: root, store: store).receiver(filmID: film.id)
        try await receiver.commit(.photoSaved(photo))
        // Simulate termination after DB commit, before the native staging acknowledgement.
        let reopened = try await TrialCoordinator(root: root, store: store).receiver(filmID: film.id)
        for event in try await CapturedMediaFiles(directory: staging).recoveryEvents() { try await reopened.commit(event) }
        XCTAssertEqual(try repository.film(id: film.id).savedCaptureCount, 1)
        XCTAssertEqual(try repository.film(id: film.id).captures.first?.savedAt, date)
        let processor = try FilmProcessor(root: root)
        try await processor.develop(filmID: film.id)
        try await processor.discard(filmID: film.id, sequence: 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: photo.path))
        XCTAssertTrue(try files.pendingRecords().isEmpty)
        XCTAssertFalse(try repository.assetExists(filmID: film.id, sequenceNumber: 1, kind: .source))
        try await processor.deleteFilm(filmID: film.id)
        XCTAssertFalse(FileManager.default.fileExists(atPath: staging.path))
    }

    func testFinalClipRecordingExactlyTheRemainingFramesCompletesTheFilmInsteadOfBlockingIt() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("CaptureRecoveryTests-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let manifest = try await RenderFixtureGenerator.writeFixtures(
            outputDirectory: root.appendingPathComponent("Fixtures"),
            settings: RenderFixtureSettings(photoWidth: 64, photoHeight: 48, movieWidth: 64, movieHeight: 48,
                movieFrameRate: MovieFrames.perSecond, movieDurationSeconds: MovieFrames.seconds(17),
                movieOrientation: .landscape))
        let clip = root.appendingPathComponent("Fixtures").appendingPathComponent(manifest.movie.relativePath)
        let finalFrames = try XCTUnwrap(MovieFrames.count(seconds: manifest.movie.durationSeconds))
        let repository = try FilmRepository(rootURL: root)
        let film = try repository.createFilm(camera: CameraCatalog.super8HomeMovie, title: "Synthetic reel",
                                             movieOrientation: .landscape)
        try repository.saveMovieClip(filmID: film.id, sourceData: Data(contentsOf: clip),
                                     durationSeconds: MovieFrames.seconds(6_000 - finalFrames), orientation: .landscape)
        let budget = try XCTUnwrap(repository.film(id: film.id).remainingMovieFrames)
        XCTAssertEqual(budget, finalFrames)
        XCTAssertGreaterThan(manifest.movie.durationSeconds, 200 - MovieFrames.seconds(6_000 - finalFrames),
                             "The final clip's seconds exceed the seconds left, as summed durations once required")

        // Stage the final clip exactly as the capture backend leaves it before its commit.
        let files = try CapturedMediaFiles(directory: repository.captureStagingDirectory(filmID: film.id))
        let id = UUID()
        try files.prepare(PendingCaptureRecord(id: id, mediaKind: .movie, orientation: .portrait, remainingFrames: budget))
        try FileManager.default.copyItem(at: clip, to: files.movieDestination(id: id))
        try await TrialCoordinator(root: root, store: MemoryDeviceStore()).recoverSavedCaptures(filmID: film.id)

        let full = try repository.film(id: film.id)
        XCTAssertEqual(full.savedCaptureCount, 2)
        XCTAssertEqual(full.remainingMovieFrames, 0)
        XCTAssertEqual(full.completionState, .capacityFull)
        XCTAssertTrue(full.canStartDevelopment)
        XCTAssertTrue(try files.pendingRecords().isEmpty)
        XCTAssertFalse(try repository.hasPendingCapture(filmID: film.id))
    }

    /// The camera's check is the only one a save makes (`Evidence/NativeApp/capture-save-once-125.md`). Bytes no decoder
    /// reads show it: with the hash of a check they are saved as they are, and without one the save checks them itself.
    func testASaveDecodesOnlyACaptureNobodyHasChecked() async throws {
        for camera in [CameraCatalog.disposable1990s, CameraCatalog.super8HomeMovie] {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("CaptureRecoveryTests-\(UUID())")
            defer { try? FileManager.default.removeItem(at: root) }
            let staged = try await stage(Self.checked, camera: camera, root: root)
            do {
                try await staged.receiver.commit(staged.event(nil))
                XCTFail("A capture nobody checked was saved unread")
            } catch { }
            XCTAssertEqual(try staged.repository.film(id: staged.film.id).savedCaptureCount, 0)
            XCTAssertFalse(try XCTUnwrap(staged.store.read()).isConsumed)

            try await staged.receiver.commit(staged.event(Self.checkedSHA256))
            try assertSaved(staged)
        }
    }

    /// A capture replaced between its check and its save is refused, keeps the Trial unused and waits for its retry.
    func testACaptureReplacedAfterItsCheckIsRefused() async throws {
        for camera in [CameraCatalog.disposable1990s, CameraCatalog.super8HomeMovie] {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("CaptureRecoveryTests-\(UUID())")
            defer { try? FileManager.default.removeItem(at: root) }
            let staged = try await stage(Data("another file in its place".utf8), camera: camera, root: root)
            do {
                try await staged.receiver.commit(staged.event(Self.checkedSHA256))
                XCTFail("A capture replaced after its check was saved")
            } catch { XCTAssertEqual(error as? PersistenceError, .mediaChangedDuringVerification) }
            XCTAssertEqual(try staged.repository.film(id: staged.film.id).savedCaptureCount, 0)
            XCTAssertFalse(try XCTUnwrap(staged.store.read()).isConsumed)
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: staged.commits.path), [])
            XCTAssertTrue(FileManager.default.fileExists(atPath: staged.source.path))

            try Self.checked.write(to: staged.source)
            try await staged.receiver.commit(staged.event(Self.checkedSHA256))
            try assertSaved(staged)
        }
    }

    /// A save that stopped while it copied leaves part of a copy and no record of it. The retry replaces that copy.
    func testACopyLeftByAStoppedSaveIsReplaced() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("CaptureRecoveryTests-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let staged = try await stage(Self.checked, camera: CameraCatalog.disposable1990s, root: root)
        try FileManager.default.createDirectory(at: staged.commits, withIntermediateDirectories: true)
        try Self.checked.prefix(5).write(to: staged.commits.appendingPathComponent(staged.source.lastPathComponent))
        try await staged.receiver.commit(staged.event(Self.checkedSHA256))
        try assertSaved(staged)
    }

    private static let checked = Data("bytes no decoder reads".utf8)
    private static let checkedSHA256 = "325e19a6a91e8ae118c68d90c245018d2066b076efef19f9490f15b0eaacb30d"

    private struct Staged {
        let repository: FilmRepository
        let film: Film
        let store: MemoryDeviceStore
        let receiver: TrialCaptureReceiver
        let source: URL
        var commits: URL { source.deletingLastPathComponent().appendingPathComponent("Commit") }

        func event(_ sha256: String?) -> CaptureSaveEvent {
            film.camera.medium == .photo ? .photoSaved(source, sha256: sha256)
                : .movieClipSaved(url: source, durationSeconds: 1, orientation: .landscape, sha256: sha256)
        }
    }

    /// `bytes` where the camera leaves the first capture of a new Trial Film.
    private func stage(_ bytes: Data, camera: CameraPackage, root: URL) async throws -> Staged {
        let store = MemoryDeviceStore()
        let trial = try TrialCoordinator(root: root, store: store)
        let film = try await trial.start(camera: camera, title: "Synthetic",
                                         orientation: camera.medium == .movie ? .landscape : nil)
        let repository = try FilmRepository(rootURL: root)
        let staging = try repository.captureStagingDirectory(filmID: film.id)
        let files = try CapturedMediaFiles(directory: staging)
        let id = UUID()
        try files.prepare(PendingCaptureRecord(id: id, mediaKind: camera.medium == .photo ? .photo : .movie,
            orientation: camera.medium == .movie ? .landscape : nil, remainingFrames: film.remainingMovieFrames))
        let source = camera.medium == .photo ? staging.appendingPathComponent("\(id.uuidString).photo")
            : files.movieDestination(id: id)
        try bytes.write(to: source)
        return Staged(repository: repository, film: film, store: store,
                      receiver: try await trial.receiver(filmID: film.id), source: source)
    }

    private func assertSaved(_ staged: Staged, file: StaticString = #filePath, line: UInt = #line) throws {
        let film = try staged.repository.film(id: staged.film.id)
        XCTAssertEqual(film.savedCaptureCount, 1, file: file, line: line)
        let saved = try XCTUnwrap(staged.repository.mediaAsset(filmID: film.id, sequenceNumber: 1, kind: .source),
                                  file: file, line: line)
        XCTAssertEqual(try Data(contentsOf: saved.url), Self.checked, file: file, line: line)
        XCTAssertEqual(try staged.store.read()?.consumedFilmID, film.id, file: file, line: line)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: staged.commits.path), [], file: file, line: line)
    }
}
