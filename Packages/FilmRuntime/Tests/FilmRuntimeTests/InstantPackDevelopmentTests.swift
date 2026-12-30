import FilmDomain
import FilmPersistence
import FilmRuntime
import Foundation
import RenderFixtures
import XCTest

/// Each print of an Instant pack develops at the camera on its own: its Development checks its own master and no earlier
/// print's (`Evidence/NativeApp/instant-pack-checks-147.md`: the tenth print waited for ten checks). A print still shows
/// only once its stored master is proven (PRD FR-06), and a personal Film's original goes only after a check of its own
/// (PRD FR-08).
final class InstantPackDevelopmentTests: XCTestCase {
    private var root: URL!
    private var source: Data!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("InstantPackDevelopmentTests-\(UUID())")
        var settings = RenderFixtureSettings.defaultExperimental
        settings.photoWidth = 96; settings.photoHeight = 72
        let fixtures = root.appendingPathComponent("Fixtures")
        _ = try await RenderFixtureGenerator.writeFixtures(outputDirectory: fixtures, settings: settings)
        source = try Data(contentsOf: fixtures.appendingPathComponent("synthetic-developed-photo.jpg"))
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
    }

    func testEachPrintOfAPackReadsOnlyItsOwnMaster() async throws {
        let repository = try FilmRepository(rootURL: root)
        let film = try repository.createFilm(camera: CameraCatalog.instant1970s, title: "Synthetic pack")
        let processor = try FilmProcessor(root: root)
        for sequence in 1...10 {
            try repository.savePhotoCapture(filmID: film.id, sourceData: source)
            let reads = try await MediaReads.during { try await processor.develop(filmID: film.id) }
            let read = try (1...sequence).filter { reads.opens[try master(repository, film, $0).lastPathComponent] != nil }
            XCTAssertEqual(read, [sequence])
        }
        XCTAssertEqual(try repository.film(id: film.id).captures.map(\.revealState), Array(repeating: .revealed, count: 10))
    }

    func testADamagedEarlierPrintDoesNotStopTheNextAndKeepsItsOriginal() async throws {
        let repository = try FilmRepository(rootURL: root)
        let film = try repository.createFilm(camera: CameraCatalog.instant1970s, title: "Synthetic pack")
        let processor = try FilmProcessor(root: root)
        try repository.savePhotoCapture(filmID: film.id, sourceData: source)
        try await processor.develop(filmID: film.id)
        try flipLastByte(of: master(repository, film, 1))

        try repository.savePhotoCapture(filmID: film.id, sourceData: source)
        try await processor.develop(filmID: film.id)
        XCTAssertEqual(try repository.film(id: film.id).captures.map(\.revealState), [.revealed, .revealed])

        try repository.chooseOriginalExport(filmID: film.id, sequenceNumber: 1, export: false)
        do { try await processor.cleanupSources(filmID: film.id); XCTFail("An original went with its print damaged") }
        catch PersistenceError.masterChecksumMismatch { }
        XCTAssertTrue(try repository.assetExists(filmID: film.id, sequenceNumber: 1, kind: .source))
    }

    /// Development stopped after it stored a print and before it showed it.
    func testAStoredPrintNotYetShownIsStillCheckedBeforeItIsShown() async throws {
        let repository = try FilmRepository(rootURL: root)
        let film = try repository.createFilm(camera: CameraCatalog.instant1970s, title: "Synthetic pack")
        try repository.savePhotoCapture(filmID: film.id, sourceData: source)
        let stopped = try FilmProcessor(root: root, developmentObserver: { _, stage in
            if stage == .afterPersistence(sequence: 1) { throw CancellationError() }
        })
        do { try await stopped.develop(filmID: film.id); XCTFail("The stop did not reach Development") }
        catch is CancellationError { }
        let stored = try XCTUnwrap(repository.mediaAsset(filmID: film.id, sequenceNumber: 1, kind: .master)).url
        let whole = try Data(contentsOf: stored)
        try flipLastByte(of: stored)

        let processor = try FilmProcessor(root: root)
        do { try await processor.develop(filmID: film.id); XCTFail("A damaged print was accepted") }
        catch PersistenceError.invalidMedia { }
        XCTAssertEqual(try repository.film(id: film.id).captures.map(\.revealState), [.sealed])

        try whole.write(to: stored)
        try await processor.develop(filmID: film.id)
        XCTAssertEqual(try repository.film(id: film.id).captures.map(\.revealState), [.revealed])
    }

    private func master(_ repository: FilmRepository, _ film: Film, _ sequence: Int) throws -> URL {
        try repository.revealedAsset(filmID: film.id, sequenceNumber: sequence, kind: .master).url
    }

    private func flipLastByte(of url: URL) throws {
        var data = try Data(contentsOf: url)
        data[data.count - 1] ^= 0xff
        try data.write(to: url)
    }
}
