import FilmDomain
import Foundation
@testable import NativeAdapters
import RenderFixtures
import XCTest

/// The rules of saving behind the shutter, which `Evidence/NativeApp/shutter-ready-126.md` states: a capture frees the
/// shutter once it is on disk, and none is lost, reordered or saved twice for it.
final class CaptureSaveQueueTests: XCTestCase {
    private var root: URL!
    /// JPEG, as the camera hands it over.
    private var photo: Data!
    /// 17 frames.
    private var clip: URL!

    /// Written once for the class. Each clip takes a hardware encoder, and most of these tests read none.
    private static let fixtures = FileManager.default.temporaryDirectory
        .appendingPathComponent("CaptureSaveQueueFixtures-\(UUID())")
    private static let manifest = Task {
        try await RenderFixtureGenerator.writeFixtures(
            outputDirectory: fixtures,
            settings: RenderFixtureSettings(
                photoWidth: 64, photoHeight: 64, movieWidth: 64, movieHeight: 64, movieFrameRate: MovieFrames.perSecond,
                movieDurationSeconds: MovieFrames.seconds(17), movieOrientation: .landscape
            )
        )
    }

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("CaptureSaveQueue-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let manifest = try await Self.manifest.value
        photo = try Data(contentsOf: Self.fixtures.appendingPathComponent(manifest.photo.relativePath))
        clip = Self.fixtures.appendingPathComponent(manifest.movie.relativePath)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: root) }
    override class func tearDown() { try? FileManager.default.removeItem(at: fixtures) }

    /// What made the shutter wait was reading the whole capture and committing it. A photo and a clip that no decoder
    /// reads show neither happens first: both free the shutter, and only the save behind it refuses them.
    func testTheShutterIsFreeBeforeACaptureIsReadOrSaved() async throws {
        let damagedClip = root.appendingPathComponent("damaged.mov")
        try Self.damagedClip(Data(contentsOf: clip)).write(to: damagedClip)
        for (camera, media) in [(CameraCatalog.disposable1990s, Media.photo(try Self.damagedPhoto(photo))),
                                (CameraCatalog.super8HomeMovie, .clip(damagedClip))] {
            let backend = try makeBackend(camera)
            let taken = try await backend.take(media)
            let phase = await backend.phase
            XCTAssertEqual(phase, .idle, "The shutter waits for the save")
            try await backend.requireReady()
            let left = await backend.film
            XCTAssertEqual(left?.savedCaptureCount, 1, "What is left does not count the capture taken")

            await backend.save()
            let saved = await backend.committer.saved, reported = await backend.reported
            XCTAssertEqual(saved, [])
            XCTAssertEqual(reported, [.saveFailed("persistenceFailed; staged capture retained")])
            XCTAssertEqual(try backend.staged(), [taken], "A capture that cannot be saved is kept")
        }
    }

    func testCapturesAreSavedInTheOrderTakenAndAStopLeavesThatOrder() async throws {
        let backend = try makeBackend(CameraCatalog.disposable1990s)
        let now = Date()
        // The iPhone's clock is set back an hour between the first photo and the others.
        let taken = [try await backend.take(.photo(photo), at: now),
                     try await backend.take(.photo(photo), at: now.addingTimeInterval(-3_600)),
                     try await backend.take(.photo(photo), at: now.addingTimeInterval(-3_599))]
        XCTAssertEqual(try backend.staged(), taken, "What recovery goes by after a stop")
        await backend.save()
        let saved = await backend.committer.saved, reported = await backend.reported
        XCTAssertEqual(saved, taken)
        XCTAssertEqual(reported.count, 3)
        XCTAssertEqual(try backend.staged(), [])
    }

    func testCapturesWaitingLeaveNoRoomPastAFilmsCapacity() async throws {
        var pack = try Film(camera: CameraCatalog.disposable1990s, title: "Synthetic")
        for _ in 0..<25 { _ = try pack.recordSavedPhoto() }
        let photos = try makeBackend(pack)
        _ = try await photos.take(.photo(photo))
        _ = try await photos.take(.photo(photo))
        do {
            _ = try await photos.take(.photo(photo))
            XCTFail("A 28th photo was taken on a Film of 27")
        } catch { XCTAssertEqual(error as? FilmDomainError, .captureAlreadyComplete) }

        var reel = try Film(camera: CameraCatalog.super8HomeMovie, title: "Synthetic", movieOrientation: .landscape)
        _ = try reel.recordSavedMovieClip(durationSeconds: MovieFrames.seconds(6_000 - 40), orientation: .landscape)
        let clips = try makeBackend(reel)
        for frames in [40, 23, 6] {
            let record = try await clips.begin(.movie)
            XCTAssertEqual(record.remainingFrames, frames, "The longest the next clip can be")
            if frames == 6 { break }
            try await clips.finish(record, with: .clip(clip))
        }
        await clips.save()
        let saved = await clips.committer.saved
        XCTAssertEqual(saved.count, 2)
    }

    /// Ten captures at most wait, so they never fill memory or storage. An Instant's print is made from its saved capture.
    func testTheShutterWaitsForASaveOnceTenCapturesWaitAndOnceOneInstantDoes() async throws {
        for (camera, limit) in [(CameraCatalog.disposable1990s, 10), (CameraCatalog.instant1970s, 1)] {
            let backend = try makeBackend(camera)
            for _ in 1..<limit { _ = try await backend.take(.photo(photo)) }
            var phase = await backend.phase
            XCTAssertEqual(phase, .idle)
            _ = try await backend.take(.photo(photo))
            phase = await backend.phase
            XCTAssertEqual(phase, .savingPhoto, "\(camera.displayName) after \(limit)")
            do { try await backend.requireReady(); XCTFail("The shutter came back") }
            catch { XCTAssertEqual(error as? NativeCaptureError, .busy) }
            await backend.save()
            phase = await backend.phase
            XCTAssertEqual(phase, .idle)
        }
    }

    /// The disk fills up on the second of three. The first stays saved, and the retry saves the others in their order.
    func testAFailedSaveHoldsTheShutterAndEveryCaptureBehindItUntilItsRetry() async throws {
        let backend = try makeBackend(CameraCatalog.disposable1990s)
        var taken: [UUID] = []
        for _ in 0..<3 { taken.append(try await backend.take(.photo(photo))) }
        await backend.committer.refuse(taken[1])
        await backend.save()
        var saved = await backend.committer.saved
        let reported = await backend.reported, phase = await backend.phase, film = await backend.film
        XCTAssertEqual(saved, [taken[0]])
        XCTAssertEqual(reported.count, 2)
        XCTAssertEqual(reported.last, .saveFailed("persistenceFailed; staged capture retained"))
        XCTAssertEqual(phase, .savingPhoto)
        XCTAssertEqual(film?.savedCaptureCount, 3, "The captures kept stay counted")
        XCTAssertEqual(try backend.staged(), [taken[1], taken[2]])

        await backend.committer.refuse(nil)
        try await backend.recover()
        saved = await backend.committer.saved
        XCTAssertEqual(saved, taken)
        XCTAssertEqual(try backend.staged(), [])
    }

    /// A save can fail while the next clip records. The clip is kept, and nothing overtakes the capture that failed.
    func testAClipRecordedWhileASaveFailsWaitsForTheRetryToo() async throws {
        let backend = try makeBackend(CameraCatalog.super8HomeMovie)
        let first = try await backend.take(.clip(clip))
        let second = try await backend.begin(.movie)
        await backend.committer.refuse(first)
        await backend.save()
        var phase = await backend.phase
        XCTAssertEqual(phase, .recordingMovie, "The clip records on")
        try await backend.finish(second, with: .clip(clip))
        phase = await backend.phase
        XCTAssertEqual(phase, .savingMovieClip)
        await backend.save()
        var saved = await backend.committer.saved
        XCTAssertEqual(saved, [])

        await backend.committer.refuse(nil)
        try await backend.recover()
        saved = await backend.committer.saved
        XCTAssertEqual(saved, [first, second.id])
    }

    /// No save has ever kept a photo that does not decode. Those around it are saved, and its loss is told.
    func testADamagedPhotoAmongOthersIsToldAndTheOthersAreSaved() async throws {
        let backend = try makeBackend(CameraCatalog.disposable1990s)
        let first = try await backend.take(.photo(photo))
        _ = try await backend.take(.photo(Self.damagedPhoto(photo)))
        let last = try await backend.take(.photo(photo))
        await backend.save()
        do { try await backend.recover(); XCTFail("A photo was lost without a word") }
        catch { XCTAssertEqual(error as? NativeCaptureError, .invalidMedia) }
        let saved = await backend.committer.saved
        XCTAssertEqual(saved, [first, last])
        XCTAssertEqual(try backend.staged(), [])
        try await backend.recover()
        let phase = await backend.phase
        XCTAssertEqual(phase, .idle, "The next Resume Camera goes on")
    }

    /// Footage is never thrown away, so a clip that does not decode keeps its Film waiting, as it always has.
    func testADamagedClipAmongOthersIsKeptWithEveryClipBehindIt() async throws {
        let damagedClip = root.appendingPathComponent("damaged.mov")
        try Self.damagedClip(Data(contentsOf: clip)).write(to: damagedClip)
        let backend = try makeBackend(CameraCatalog.super8HomeMovie)
        let first = try await backend.take(.clip(clip))
        let damaged = try await backend.take(.clip(damagedClip))
        let last = try await backend.take(.clip(clip))
        await backend.save()
        do { try await backend.recover(); XCTFail("A clip that does not decode was passed over") } catch { }
        let saved = await backend.committer.saved
        XCTAssertEqual(saved, [first])
        XCTAssertEqual(try backend.staged(), [damaged, last])
    }

    /// Closing the camera, Finish & Develop Early and Development go on only with everything taken saved.
    func testFinishingWaitsForEveryCaptureTaken() async throws {
        let backend = try makeBackend(CameraCatalog.super8HomeMovie)
        var taken: [UUID] = []
        for _ in 0..<3 { taken.append(try await backend.take(.clip(clip))) }
        await backend.committer.hold()
        let saving = Task { await backend.save() }
        try await backend.committer.waitForACommit()
        let finishing = Task { try await backend.finishAll(); return await backend.committer.saved }
        await backend.committer.letGo()
        let savedWhenFinished = try await finishing.value
        XCTAssertEqual(savedWhenFinished, taken)
        await saving.value
    }

    /// Leaving the app stops the camera and saves on: what was taken is saved, and nothing more is taken until the camera
    /// runs again.
    func testLeavingTheAppSavesEveryCaptureWaiting() async throws {
        let backend = try makeBackend(CameraCatalog.disposable1990s)
        var taken: [UUID] = []
        for _ in 0..<3 { taken.append(try await backend.take(.photo(photo))) }
        await backend.committer.hold()
        let saving = Task { await backend.save() }
        try await backend.committer.waitForACommit()
        await backend.interrupt()
        await backend.committer.letGo()
        await saving.value
        let saved = await backend.committer.saved, phase = await backend.phase
        XCTAssertEqual(saved, taken)
        XCTAssertEqual(try backend.staged(), [])
        XCTAssertEqual(phase, .interrupted)
        do { try await backend.requireReady(); XCTFail("The shutter works with the camera stopped") }
        catch { XCTAssertEqual(error as? NativeCaptureError, .interrupted) }
    }

    /// Only Delete Film cancels: the save under way ends, nothing more is saved, and no staged file is left.
    func testDeletingTheFilmCancelsEveryCaptureWaiting() async throws {
        let backend = try makeBackend(CameraCatalog.disposable1990s)
        var taken: [UUID] = []
        for _ in 0..<3 { taken.append(try await backend.take(.photo(photo))) }
        await backend.committer.hold()
        let saving = Task { await backend.save() }
        try await backend.committer.waitForACommit()
        let cancelling = Task { try await backend.cancel() }
        while await !backend.isCancelled { await Task.yield() }
        XCTAssertEqual(try backend.staged(), taken, "Files went from under the save in progress")
        await backend.committer.letGo()
        try await cancelling.value
        await saving.value
        let saved = await backend.committer.saved
        XCTAssertEqual(saved, [taken[0]])
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: backend.directory.path).isEmpty)
        do { _ = try await backend.take(.photo(photo)); XCTFail("A capture was taken on a deleted Film") } catch { }
    }

    private func makeBackend(_ camera: CameraPackage) throws -> StandInBackend {
        try makeBackend(Film(camera: camera, title: "Synthetic", movieOrientation: camera.medium == .movie ? .landscape : nil))
    }

    private func makeBackend(_ film: Film) throws -> StandInBackend {
        try StandInBackend(directory: root.appendingPathComponent("Staging-\(UUID())"), film: film)
    }

    /// `file` with a Huffman table overwritten. Its header still reads as a whole picture, and no decoder reads it. ImageIO
    /// decodes a JPEG whose picture data is overwritten or cut off, to a picture of whatever is left.
    private static func damagedPhoto(_ file: Data) throws -> Data {
        var file = file
        let table = try XCTUnwrap(file.range(of: Data([0xFF, 0xC4]))).upperBound + 2
        file.replaceSubrange(table..<(table + 16), with: Data(repeating: 0xFF, count: 16))
        return file
    }

    /// `file` with every byte of its samples zeroed. Its header still gives its length, and no decoder reads it.
    private static func damagedClip(_ file: Data) throws -> Data {
        var file = file
        let box = try XCTUnwrap(file.range(of: Data("mdat".utf8)))
        let size = file[(box.lowerBound - 4)..<box.lowerBound].reduce(0) { $0 << 8 | Int($1) }
        let samples = box.upperBound..<(box.lowerBound - 4 + size)
        file.replaceSubrange(samples, with: Data(count: samples.count))
        return file
    }
}

private enum Media: Sendable { case photo(Data), clip(URL) }

/// Owns a queue as the capture backend does, with files handed over where the camera would.
private actor StandInBackend {
    nonisolated let directory: URL
    nonisolated let committer = StandInCommitter()
    private let saves: CaptureSaveQueue
    private(set) var reported: [CaptureSaveEvent] = []

    init(directory: URL, film: Film) throws {
        self.directory = directory
        let saves = CaptureSaveQueue(files: try CapturedMediaFiles(directory: directory), committer: committer)
        saves.load(film)
        self.saves = saves
    }

    var phase: CapturePhase { saves.operations.phase }
    var film: Film? { saves.operations.film }
    var isCancelled: Bool { saves.isCancelled }
    func requireReady() throws { try saves.requireReady() }
    func interrupt() { saves.interrupt() }

    func begin(_ media: CaptureMediaKind, at date: Date = Date()) throws -> PendingCaptureRecord {
        try saves.requireReady()
        return try saves.begin(media, orientation: media == .movie ? .landscape : nil, at: date)
    }

    func finish(_ record: PendingCaptureRecord, with media: Media) async throws {
        switch media {
        case let .photo(data): try saves.photoTaken(data, for: record)
        case let .clip(url):
            try FileManager.default.copyItem(at: url, to: saves.movieDestination(record))
            saves.stopRecording()
            try await saves.clipTaken(record)
        }
    }

    func take(_ media: Media, at date: Date = Date()) async throws -> UUID {
        let kind: CaptureMediaKind = if case .photo = media { .photo } else { .movie }
        let record = try begin(kind, at: date)
        try await finish(record, with: media)
        return record.id
    }

    func save() async { await saves.saveWaiting { reported.append($0) } }
    func recover() async throws { try await saves.recover { reported.append($0) } }
    func finishAll() async throws { try await saves.finishAll { reported.append($0) } }
    func cancel() async throws { try await saves.cancel() }

    /// The captures on disk, in the order a recovery would save them.
    nonisolated func staged() throws -> [UUID] { try CapturedMediaFiles(directory: directory).pendingRecords().map(\.id) }
}

private actor StandInCommitter: CaptureSaveCommitting {
    private(set) var saved: [UUID] = []
    private var refused: UUID?
    private var holds = false
    private var held: CheckedContinuation<Void, Never>?

    func refuse(_ id: UUID?) { refused = id }
    func hold() { holds = true }

    func letGo() {
        holds = false
        held?.resume()
        held = nil
    }

    func waitForACommit() async throws {
        let deadline = ContinuousClock.now + .seconds(30)
        while held == nil {
            guard ContinuousClock.now < deadline else { throw CocoaError(.executableRuntimeMismatch) }
            try await Task.sleep(for: .milliseconds(1))
        }
    }

    func commit(_ event: CaptureSaveEvent) async throws {
        guard case let .photoSaved(url, _) = event else {
            guard case let .movieClipSaved(url, _, _, _) = event else { return }
            return try await save(url)
        }
        try await save(url)
    }

    private func save(_ url: URL) async throws {
        if holds { await withCheckedContinuation { held = $0 } }
        guard let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent), id != refused else {
            throw CocoaError(.fileWriteOutOfSpace)
        }
        saved.append(id)
    }
}
