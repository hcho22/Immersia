@preconcurrency import AVFoundation
import FilmDomain
import FilmPersistence
import FilmRuntime
import Foundation
import NativeAdapters
import ObjectiveC
import RenderCore
import RenderFixtures
import Synchronization
import XCTest

/// Saving a developed result to Photos proves the stored file and its copy by the SHA-256 on record, not by decoding a
/// 200-second Movie twice before Photos is asked, and still hands over nothing whose bytes differ from that record
/// (`Evidence/NativeApp/movie-export-121.md`; PRD FR-08, exports of the developed result and of the originals).
final class ExportProofTests: XCTestCase {
    private var root: URL!

    override func setUp() {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("ExportProofTests-\(UUID())")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
    }

    func testADevelopedMovieReachesPhotosUndecodedAndAnOriginalOnlyAfterTwoWholeDecodes() async throws {
        let (repository, film) = try await developedMovie()
        let movie = try repository.revealedAsset(filmID: film.id, sequenceNumber: 0, kind: .movie).url
        let original = try repository.revealedAsset(filmID: film.id, sequenceNumber: 1, kind: .source).url
        let stored = [try Data(contentsOf: movie), try Data(contentsOf: original)]
        let reads = try ReadersStarted()
        defer { reads.stop() }
        let photos = Photos(reads: reads)
        try await save(film, to: photos)
        try await save(film, originals: true, to: photos)
        let saved = await photos.saved
        XCTAssertEqual(saved.map(\.bytes), stored)
        // The original's picture and its sound are each read whole, where it is stored and in its copy.
        XCTAssertEqual(saved.map(\.readsBefore), [0, 4])
    }

    func testAMovieWithOneByteChangedWhereItIsStoredOrInItsCopyNeverReachesPhotos() async throws {
        let (repository, film) = try await developedMovie()
        let movie = try repository.revealedAsset(filmID: film.id, sequenceNumber: 0, kind: .movie).url
        let whole = try Data(contentsOf: movie)
        let photos = Photos()
        try Self.changeOneByte(of: movie)
        await assertRefused(film, photos)
        try whole.write(to: movie)
        let copies = try DamagedCopies()
        await assertRefused(film, photos)
        copies.stop()
        XCTAssertEqual(copies.damaged, 1, "The copy was damaged after it was made")
        try await save(film, to: photos)
        let saved = await photos.saved
        XCTAssertEqual(saved.map(\.bytes), [whole], "Only the retry of the whole Movie reaches Photos")
        XCTAssertEqual(try Data(contentsOf: movie), whole)
    }

    func testAnUneditedPrintWithOneByteChangedNeverReachesPhotos() async throws {
        let fixtures = root.appendingPathComponent("Fixtures")
        _ = try await RenderFixtureGenerator.writeFixtures(outputDirectory: fixtures)
        let repository = try FilmRepository(rootURL: root)
        let film = try repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Print")
        try repository.savePhotoCapture(filmID: film.id,
            sourceData: Data(contentsOf: fixtures.appendingPathComponent("synthetic-developed-photo.jpg")))
        try repository.completeEarly(filmID: film.id)
        try await FilmProcessor(root: root).develop(filmID: film.id)
        let master = try repository.revealedAsset(filmID: film.id, sequenceNumber: 1, kind: .master).url
        let whole = try Data(contentsOf: master)
        let photos = Photos()
        try Self.changeOneByte(of: master)
        await assertRefused(film, photos)
        try whole.write(to: master)
        try await save(film, to: photos)
        let saved = await photos.saved
        XCTAssertEqual(saved.map(\.bytes), [whole])
    }

    /// A developed Super 8 Film of one clip with Live Audio, its original chosen for Photos.
    private func developedMovie() async throws -> (FilmRepository, Film) {
        let clip = try await RecordedSound.clip(seconds: 0.5, in: root.appendingPathComponent("Fixtures"))
        let repository = try FilmRepository(rootURL: root)
        let film = try repository.createFilm(camera: CameraCatalog.super8HomeMovie, title: "Movie", movieOrientation: .landscape)
        try repository.saveMovieClip(filmID: film.id, sourceData: Data(contentsOf: clip.url), durationSeconds: clip.seconds,
                                     orientation: .landscape)
        try repository.completeEarly(filmID: film.id)
        try repository.chooseOriginalExport(filmID: film.id, sequenceNumber: 1, export: true)
        try await FilmProcessor(root: root).develop(filmID: film.id)
        return (repository, film)
    }

    private func save(_ film: Film, originals: Bool = false, to photos: Photos) async throws {
        try await FilmProcessor(root: root).export(filmID: film.id, sequences: [1], originals: originals,
            coordinator: PhotoExportCoordinator(authorizer: Allowed(), writer: photos))
    }

    private func assertRefused(_ film: Film, _ photos: Photos, file: StaticString = #filePath, line: UInt = #line) async {
        let before = await photos.saved.count
        do {
            try await save(film, to: photos)
            XCTFail("Bytes that differ from the record were saved", file: file, line: line)
        } catch {
            XCTAssertTrue(error is PersistenceError, "\(error)", file: file, line: line)
        }
        let after = await photos.saved.count
        XCTAssertEqual(after, before, file: file, line: line)
        let work = try? FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("Work/\(film.id)").path)
        XCTAssertEqual(work, [], "No copy is left behind", file: file, line: line)
    }

    fileprivate static func changeOneByte(of url: URL) throws {
        let file = try FileHandle(forUpdating: url)
        defer { try? file.close() }
        let middle = try file.seekToEnd() / 2
        try file.seek(toOffset: middle)
        let byte = try XCTUnwrap(file.read(upToCount: 1)?.first)
        try file.seek(toOffset: middle)
        try file.write(contentsOf: Data([byte ^ 0xFF]))
    }
}

private struct Allowed: PhotoLibraryAuthorizing {
    func authorizationStatus(for accessLevel: PhotoLibraryAccessLevel) -> PhotoLibraryAuthorizationStatus { .authorized }
    func requestAuthorization(for accessLevel: PhotoLibraryAccessLevel) async -> PhotoLibraryAuthorizationStatus { .authorized }
}

/// Stands in for Photos: keeps the bytes it is handed and how many media reads its export had begun by then.
private actor Photos: PhotoLibraryWriting {
    private(set) var saved: [(bytes: Data, readsBefore: Int)] = []
    private let reads: ReadersStarted?

    init(reads: ReadersStarted? = nil) { self.reads = reads }

    func write(_ request: PhotoExportRequest) async throws -> PhotoExportReceipt {
        saved.append((try Data(contentsOf: request.fileURL), reads?.take() ?? 0))
        return PhotoExportReceipt(localIdentifier: "synthetic-\(saved.count)")
    }
}

/// Counts every `AVAssetReader` started, at AVFoundation itself, so a decode is seen whichever code asks for it.
private final class ReadersStarted: Sendable {
    private let count = Mutex(0)
    private nonisolated(unsafe) let method: Method
    private nonisolated(unsafe) let original: IMP

    init() throws {
        let selector = #selector(AVAssetReader.startReading)
        method = try XCTUnwrap(class_getInstanceMethod(AVAssetReader.self, selector))
        original = method_getImplementation(method)
        typealias Start = @convention(c) (AVAssetReader, Selector) -> Bool
        let start = unsafeBitCast(original, to: Start.self)
        let counted: @convention(block) (AVAssetReader) -> Bool = { [weak self] reader in
            self?.count.withLock { $0 += 1 }
            return start(reader, selector)
        }
        method_setImplementation(method, imp_implementationWithBlock(counted))
    }

    /// The reads begun since the last call.
    func take() -> Int { count.withLock { reads in defer { reads = 0 }; return reads } }

    func stop() { method_setImplementation(method, original) }
}

/// Changes one byte of every file `FileManager` copies, as storage that fails while the export copies would.
private final class DamagedCopies: Sendable {
    private let count = Mutex(0)
    private nonisolated(unsafe) let method: Method
    private nonisolated(unsafe) let original: IMP

    init() throws {
        let selector = #selector(FileManager.copyItem(at:to:))
        method = try XCTUnwrap(class_getInstanceMethod(FileManager.self, selector))
        original = method_getImplementation(method)
        typealias Copy = @convention(c) (FileManager, Selector, NSURL, NSURL, UnsafeMutableRawPointer?) -> Bool
        let copy = unsafeBitCast(original, to: Copy.self)
        let damaging: @convention(block) (FileManager, NSURL, NSURL, UnsafeMutableRawPointer?) -> Bool = { [weak self] files, from, to, error in
            guard copy(files, selector, from, to, error) else { return false }
            guard (try? ExportProofTests.changeOneByte(of: to as URL)) != nil else { return true }
            self?.count.withLock { $0 += 1 }
            return true
        }
        method_setImplementation(method, imp_implementationWithBlock(damaging))
    }

    var damaged: Int { count.withLock { $0 } }

    func stop() { method_setImplementation(method, original) }
}
