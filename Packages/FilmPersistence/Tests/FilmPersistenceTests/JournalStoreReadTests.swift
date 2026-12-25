import FilmDomain
@testable import FilmPersistence
import Foundation
import XCTest

/// What a launch and a refresh of the Journal read from the store, and what they may never miss or remove
/// (`Evidence/NativeApp/journal-store-reads-122.md`).
final class JournalStoreReadTests: XCTestCase {
    private var root: URL!

    override func setUp() {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("JournalStoreReadTests-\(UUID())")
    }

    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    /// A refresh with nothing changed decodes nothing, and one after another connection's write shows the write.
    func testAFilmIsDecodedAgainOnlyWhenItsStoredBytesChange() throws {
        let journal = try FilmRepository(rootURL: root)
        let film = try journal.createFilm(camera: CameraCatalog.disposable1990s, title: "Stored")
        XCTAssertEqual(try journal.allFilms().map(\.title), ["Stored"])

        // Stands in for the Film decoded from these bytes, so a second decode of them would show the stored title.
        let decoded = try XCTUnwrap(journal.decodedFilms[film.id.uuidString])
        let marked = try Film(id: film.id, camera: film.camera, title: "Decoded before", loadedAt: film.loadedAt)
        journal.decodedFilms[film.id.uuidString] = (decoded.data, marked)
        XCTAssertEqual(try journal.allFilms().map(\.title), ["Decoded before"])
        XCTAssertEqual(try journal.film(id: film.id).title, "Decoded before")

        let elsewhere = try FilmRepository(rootURL: root)
        try elsewhere.rename(filmID: film.id, title: "Renamed elsewhere")
        XCTAssertEqual(try journal.allFilms().map(\.title), ["Renamed elsewhere"])
        XCTAssertEqual(try journal.film(id: film.id).title, "Renamed elsewhere")

        try elsewhere.deleteFilm(filmID: film.id)
        XCTAssertEqual(try journal.allFilms(), [])
        XCTAssertThrowsError(try journal.film(id: film.id)) { XCTAssertEqual($0 as? PersistenceError, .filmNotFound) }
        XCTAssertTrue(journal.decodedFilms.isEmpty, "A deleted Film stays nowhere")
    }

    /// Films loaded at one instant list with the one saved last first, on every refresh.
    func testFilmsLoadedAtOneInstantKeepTheStoresOrder() throws {
        let journal = try FilmRepository(rootURL: root)
        let loaded = Date(timeIntervalSince1970: 1_790_000_000)
        let films = try ["A", "B", "C", "D", "E"].map {
            try journal.createFilm(camera: CameraCatalog.disposable1990s, title: $0, loadedAt: loaded)
        }
        XCTAssertEqual(try journal.allFilms().map(\.title), ["E", "D", "C", "B", "A"])
        try journal.savePhotoCapture(filmID: films[1].id, sourceData: Data("source".utf8))
        for _ in 1...2 { XCTAssertEqual(try journal.allFilms().map(\.title), ["B", "E", "D", "C", "A"]) }
    }
}
