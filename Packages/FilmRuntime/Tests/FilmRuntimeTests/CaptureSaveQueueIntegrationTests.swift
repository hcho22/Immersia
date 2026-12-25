import FilmDomain
import FilmPersistence
import FilmRuntime
import Foundation
@testable import NativeAdapters
import RenderFixtures
import XCTest

/// Captures waiting behind the shutter, saved into a real Film on this iPhone's Trial. The rule is that none is lost,
/// reordered or counted twice wherever the app stops (`Evidence/NativeApp/shutter-ready-126.md`).
final class CaptureSaveQueueIntegrationTests: XCTestCase {
    private enum Stop: CaseIterable {
        /// Taken, and nothing saved yet.
        case waiting
        /// In the save of the second of three, at each step it writes.
        case prepared, receiptResolved, projected
        /// The second is saved, and its staged file is still there.
        case savedNotRemoved
    }

    private struct Stopped: Error { }

    func testAStopWithCapturesWaitingLosesNoneAndSavesEachOnceInOrder() async throws {
        for camera in [CameraCatalog.disposable1990s, CameraCatalog.super8HomeMovie] {
            for stop in Stop.allCases {
                // The first capture is the one that uses the Trial, so each stop is met in it and in a later one.
                for stoppedCapture in 1...2 {
                    try await check(camera, stop: stop, at: stoppedCapture)
                }
            }
        }
    }

    private func check(_ camera: CameraPackage, stop: Stop, at stoppedCapture: Int) async throws {
        let context = "\(camera.displayName), \(stop) at \(stoppedCapture)"
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("CaptureSaveQueue-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let media = try await fixtures(at: root.appendingPathComponent("Fixtures"), camera: camera)
        let store = MemoryDeviceStore()
        let commits = Counter()
        let trial = try TrialCoordinator(root: root, store: store) { step in
            let reached: Bool = switch (step, stop) {
            case (.prepared, .prepared), (.receiptResolved, .receiptResolved), (.projected, .projected): true
            default: false
            }
            if reached, await commits.value == stoppedCapture { throw Stopped() }
        }
        let film = try await trial.start(camera: camera, title: "Synthetic",
                                         orientation: camera.medium == .movie ? .landscape : nil)
        let repository = try FilmRepository(rootURL: root)
        let staging = try repository.captureStagingDirectory(filmID: film.id)
        let receiver = try await trial.receiver(filmID: film.id)
        let backend = StandInBackend(files: try CapturedMediaFiles(directory: staging), film: film, committer: Committer {
            await commits.add()
            try await receiver.commit($0)
            if stop == .savedNotRemoved, await commits.value == stoppedCapture { throw Stopped() }
        })
        var taken: [PendingCaptureRecord] = []
        for file in media { taken.append(try await backend.take(file)) }
        if stop != .waiting { await backend.save() }
        XCTAssertLessThan(try repository.film(id: film.id).savedCaptureCount, 3, "\(context): the stop came too late")

        // The app starts again: everything in memory is gone, and the files are as the stop left them.
        try await TrialCoordinator(root: root, store: store).recoverSavedCaptures()

        let recovered = try FilmRepository(rootURL: root).film(id: film.id)
        XCTAssertEqual(recovered.captures.map(\.savedAt), taken.map(\.createdAt), context)
        XCTAssertEqual(recovered.captures.map(\.sequenceNumber), [1, 2, 3], context)
        for (sequence, file) in zip(1..., media) {
            let source = try XCTUnwrap(repository.mediaAsset(filmID: film.id, sequenceNumber: sequence, kind: .source), context)
            XCTAssertEqual(try Data(contentsOf: source.url), try Data(contentsOf: file), "\(context): capture \(sequence)")
        }
        let receipt = try XCTUnwrap(store.read())
        XCTAssertEqual(receipt.consumedFilmID, film.id, context)
        XCTAssertEqual(receipt.consumedAt, taken[0].createdAt, "\(context): the first capture uses the Trial")
        XCTAssertFalse(try repository.hasPendingCapture(filmID: film.id), context)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: staging.path).filter { $0 != "Commit" }, [], context)
    }

    /// Three captures whose files differ, so one saved in another's place shows.
    private func fixtures(at directory: URL, camera: CameraPackage) async throws -> [URL] {
        var files: [URL] = []
        for index in 0..<3 {
            let folder = directory.appendingPathComponent("\(index)")
            let manifest = try await RenderFixtureGenerator.writeFixtures(outputDirectory: folder, settings: RenderFixtureSettings(
                photoWidth: 64 + 16 * index, photoHeight: 64, movieWidth: 64, movieHeight: 64,
                movieFrameRate: MovieFrames.perSecond, movieDurationSeconds: MovieFrames.seconds(9 + index),
                movieOrientation: .landscape))
            files.append(folder.appendingPathComponent(camera.medium == .photo ? manifest.photo.relativePath : manifest.movie.relativePath))
        }
        return files
    }
}

private actor Counter {
    private(set) var value = 0
    func add() { value += 1 }
}

private struct Committer: CaptureSaveCommitting {
    let save: @Sendable (CaptureSaveEvent) async throws -> Void
    func commit(_ event: CaptureSaveEvent) async throws { try await save(event) }
}

/// Owns a queue as the capture backend does, with files handed over where the camera would.
private actor StandInBackend {
    private let saves: CaptureSaveQueue

    init(files: CapturedMediaFiles, film: Film, committer: any CaptureSaveCommitting) {
        let saves = CaptureSaveQueue(files: files, committer: committer)
        saves.load(film)
        self.saves = saves
    }

    func take(_ file: URL) async throws -> PendingCaptureRecord {
        try saves.requireReady()
        let isClip = file.pathExtension == "mov"
        let record = try saves.begin(isClip ? .movie : .photo, orientation: isClip ? .landscape : nil)
        if isClip {
            try FileManager.default.copyItem(at: file, to: saves.movieDestination(record))
            try await saves.clipTaken(record)
        } else {
            try saves.photoTaken(Data(contentsOf: file), for: record)
        }
        return record
    }

    func save() async { await saves.saveWaiting { _ in } }
}
