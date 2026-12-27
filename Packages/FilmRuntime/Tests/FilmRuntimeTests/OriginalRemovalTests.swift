import FilmDomain
import FilmPersistence
import FilmRuntime
import Foundation
import NativeAdapters
import RenderCore
import RenderFixtures
import XCTest

/// Removing a Movie Film's originals (PRD 2.1 FR-08, "Source cleanup must not destroy the only usable developed result"),
/// and what it costs (`Evidence/NativeApp/movie-cleanup-120.md`: it decoded the whole Movie again for every clip).
final class OriginalRemovalTests: XCTestCase {
    /// All three ways in: as Development ends, Remove from Immersia without saving, and after Save Originals to Photos.
    func testEveryWayInDecodesTheMovieAndEachClipAtMostOnceAndKeepsThemUnchanged() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = try await clipFixture(root)

        let repository = try FilmRepository(rootURL: root)
        let film = try movieFilm(repository, source: source, choice: false)
        let developing = try FilmProcessor(root: root, developmentObserver: { _, stage in
            if stage == .beforeRevealOrCleanup(.sourceCleanup) { MediaReads.reset() }
        })
        try await developing.develop(filmID: film.id)
        let asDevelopmentEnds = MediaReads.counts
        XCTAssertEqual(asDevelopmentEnds.decodes, [:], "Development has just decoded them all")
        XCTAssertEqual(asDevelopmentEnds.opens, try developedFiles(repository, film).mapValues { _ in 1 },
                       "Each stored file is still hashed as its originals go")
        XCTAssertEqual(try originals(repository, film), [])

        let processor = try FilmProcessor(root: root)
        let declined = try movieFilm(repository, source: source, choice: nil)
        try await processor.develop(filmID: declined.id)
        for sequence in 1...3 { try repository.chooseOriginalExport(filmID: declined.id, sequenceNumber: sequence, export: false) }
        let kept = try developedFiles(repository, declined)
        let withoutSaving = try await MediaReads.during { try await processor.cleanupSources(filmID: declined.id) }
        XCTAssertEqual(withoutSaving.decodes, kept.mapValues { _ in 1 })
        XCTAssertEqual(try originals(repository, declined), [])
        XCTAssertEqual(try developedFiles(repository, declined), kept)

        let exported = try movieFilm(repository, source: source, choice: nil)
        try await processor.develop(filmID: exported.id)
        let saved = try developedFiles(repository, exported)
        let coordinator = PhotoExportCoordinator(authorizer: AuthorizedPhotos(), writer: AcknowledgingWriter())
        let afterSaving = try await MediaReads.during {
            try await processor.export(filmID: exported.id, sequences: [1, 2, 3], originals: true, coordinator: coordinator)
        }
        // The export decodes the originals and its own copies of them; the developed files are the removal's.
        XCTAssertEqual(afterSaving.decodes.filter { saved.keys.contains($0.key) }, saved.mapValues { _ in 1 })
        XCTAssertEqual(try originals(repository, exported), [])
        XCTAssertEqual(try developedFiles(repository, exported), saved)
    }

    /// A Film developed earlier makes its Movie again without decoding it (`Evidence/NativeApp/movie-change-137.md`), so
    /// originals chosen for removal since then still wait for a whole decode of the Movie and of each clip.
    func testAMovieChangeRemovesOriginalsOnlyAfterDecodingTheMovieAndEachClip() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = try FilmRepository(rootURL: root)
        let film = try movieFilm(repository, source: try await clipFixture(root), choice: nil)
        let processor = try FilmProcessor(root: root)
        try await processor.develop(filmID: film.id)
        for sequence in 1...3 { try repository.chooseOriginalExport(filmID: film.id, sequenceNumber: sequence, export: false) }
        let change = try await MediaReads.during {
            try await processor.selectMovieSound(filmID: film.id, choice: .silent, assetID: nil, catalog: nil)
        }
        XCTAssertEqual(change.decodes, try developedFiles(repository, film).mapValues { _ in 1 })
        XCTAssertEqual(try originals(repository, film), [])
    }

    /// `movie-cleanup-120.md`: leaving the app during a removal left chosen originals stored for good.
    func testARemovalStoppedAtAnyDecodeKeepsEveryOriginalAndTheNextPassRemovesThem() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = try FilmRepository(rootURL: root)
        let source = try await clipFixture(root)
        let film = try movieFilm(repository, source: source, choice: nil)
        let processor = try FilmProcessor(root: root)
        try await processor.develop(filmID: film.id)
        for sequence in 1...3 { try repository.chooseOriginalExport(filmID: film.id, sequenceNumber: sequence, export: false) }
        let developed = try developedFiles(repository, film)

        for stop in 1...4 {
            let reads = await MediaReads.during(atDecode: { if $0 == stop { withUnsafeCurrentTask { $0?.cancel() } } }) {
                await processor.finishRemovingOriginals()
            }
            XCTAssertEqual(reads.decodes.values.reduce(0, +), stop, "The stop ended the removal where it reached it")
            XCTAssertEqual(try originals(repository, film), [1, 2, 3])
        }
        MediaReads.reset()
        // The app's next launch.
        try repository.recover()
        await (try FilmProcessor(root: root)).finishRemovingOriginals()
        XCTAssertEqual(try originals(repository, film), [])
        XCTAssertEqual(try developedFiles(repository, film), developed)
    }

    /// The next pass takes only what the person chose to remove, and leaves a damaged Movie's originals to the next launch
    /// instead of decoding the Movie at every return to the app.
    func testTheNextPassKeepsOriginalsNotChosenForRemovalAndThoseOfADamagedMovie() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = try FilmRepository(rootURL: root)
        let source = try await clipFixture(root)
        let undecided = try movieFilm(repository, source: source, choice: nil)
        let toBeSaved = try movieFilm(repository, source: source, choice: true)
        let damaged = try movieFilm(repository, source: source, choice: nil)
        let sealed = try movieFilm(repository, source: source, choice: false)
        let processor = try FilmProcessor(root: root)
        for film in [undecided, toBeSaved, damaged] { try await processor.develop(filmID: film.id) }
        for sequence in 1...3 { try repository.chooseOriginalExport(filmID: damaged.id, sequenceNumber: sequence, export: false) }
        let movie = try repository.revealedAsset(filmID: damaged.id, sequenceNumber: 0, kind: .movie).url
        let whole = try Data(contentsOf: movie)
        try flipLastByte(of: movie)

        let first = await MediaReads.during { await processor.finishRemovingOriginals() }
        XCTAssertNotNil(first.opens[movie.lastPathComponent])
        for film in [undecided, toBeSaved, damaged, sealed] { XCTAssertEqual(try originals(repository, film), [1, 2, 3]) }
        let second = await MediaReads.during { await processor.finishRemovingOriginals() }
        XCTAssertEqual(second, MediaReads.Counts())

        try whole.write(to: movie)
        await (try FilmProcessor(root: root)).finishRemovingOriginals()
        XCTAssertEqual(try originals(repository, damaged), [])
        for film in [undecided, toBeSaved, sealed] { XCTAssertEqual(try originals(repository, film), [1, 2, 3]) }
    }

    /// A Super 8 Film of three clips, complete and not developed, with the choice for its originals if one is given.
    private func movieFilm(_ repository: FilmRepository, source: (data: Data, seconds: Double), choice export: Bool?) throws -> Film {
        let film = try repository.createFilm(camera: CameraCatalog.super8HomeMovie, title: "Synthetic", movieOrientation: .landscape)
        for _ in 1...3 {
            try repository.saveMovieClip(filmID: film.id, sourceData: source.data, durationSeconds: source.seconds, orientation: .landscape)
        }
        try repository.completeEarly(filmID: film.id)
        if let export {
            for sequence in 1...3 { try repository.chooseOriginalExport(filmID: film.id, sequenceNumber: sequence, export: export) }
        }
        return film
    }

    private func clipFixture(_ root: URL) async throws -> (data: Data, seconds: Double) {
        var settings = RenderFixtureSettings.defaultExperimental
        settings.movieWidth = 160; settings.movieHeight = 96; settings.movieDurationSeconds = 0.16
        let fixtures = root.appendingPathComponent("Fixtures")
        let manifest = try await RenderFixtureGenerator.writeFixtures(outputDirectory: fixtures, settings: settings)
        return (try Data(contentsOf: fixtures.appendingPathComponent("synthetic-developed-movie.mov")), manifest.movie.durationSeconds)
    }

    /// The sequence numbers whose original is stored, in the Film's record and on disk alike.
    private func originals(_ repository: FilmRepository, _ film: Film) throws -> [Int] {
        try (1...3).filter { sequence in
            guard let asset = try repository.mediaAsset(filmID: film.id, sequenceNumber: sequence, kind: .source) else { return false }
            XCTAssertTrue(FileManager.default.fileExists(atPath: asset.url.path))
            return true
        }
    }

    /// The Film's Developed Clips and Movie as stored, by file name.
    private func developedFiles(_ repository: FilmRepository, _ film: Film) throws -> [String: Data] {
        let assets = try (1...3).map { try repository.revealedAsset(filmID: film.id, sequenceNumber: $0, kind: .clip) }
            + [repository.revealedAsset(filmID: film.id, sequenceNumber: 0, kind: .movie)]
        return try Dictionary(uniqueKeysWithValues: assets.map { ($0.url.lastPathComponent, try Data(contentsOf: $0.url)) })
    }

    private func flipLastByte(of url: URL) throws {
        var data = try Data(contentsOf: url)
        data[data.count - 1] ^= 0xff
        try data.write(to: url)
    }

    private func makeRoot() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("OriginalRemovalTests-\(UUID())")
    }
}

private struct AuthorizedPhotos: PhotoLibraryAuthorizing {
    func authorizationStatus(for accessLevel: PhotoLibraryAccessLevel) -> PhotoLibraryAuthorizationStatus { .authorized }
    func requestAuthorization(for accessLevel: PhotoLibraryAccessLevel) async -> PhotoLibraryAuthorizationStatus { .authorized }
}

private struct AcknowledgingWriter: PhotoLibraryWriting {
    func write(_ request: PhotoExportRequest) async throws -> PhotoExportReceipt {
        PhotoExportReceipt(localIdentifier: request.fileURL.lastPathComponent)
    }
}
