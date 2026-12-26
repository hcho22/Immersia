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

    /// Only Films with a staging folder are asked for an unfinished save. A finished Film's empty folder goes at launch, so
    /// Films already shot cost nothing; a folder with a save in it, or one a camera may still write to, stays.
    func testALaunchLeavesStagingFoldersOnlyWhereASaveCanStillBe() throws {
        let journal = try FilmRepository(rootURL: root)
        func film(_ title: String, day: Double, finished: Bool, stagedFile: String? = nil) throws -> URL {
            let film = try journal.createFilm(camera: CameraCatalog.disposable1990s, title: title,
                                              loadedAt: Date(timeIntervalSince1970: 1_790_000_000 + day * 86_400))
            try journal.savePhotoCapture(filmID: film.id, sourceData: Data("source".utf8))
            if finished { try journal.completeEarly(filmID: film.id) }
            let commit = try journal.captureStagingDirectory(filmID: film.id).appendingPathComponent("Commit")
            try FileManager.default.createDirectory(at: commit, withIntermediateDirectories: true)
            if let stagedFile { try Data("{}".utf8).write(to: commit.appendingPathComponent(stagedFile)) }
            return commit
        }
        let finished = try film("Finished", day: 1, finished: true)
        let unfinishedSave = try film("Finished with a save left", day: 2, finished: true, stagedFile: "capture.json")
        let shooting = try film("Still being shot", day: 3, finished: false)
        _ = try journal.createFilm(camera: CameraCatalog.disposable1990s, title: "Never shot")
        let gone = root.appendingPathComponent("Staging/\(UUID())")
        try FileManager.default.createDirectory(at: gone, withIntermediateDirectories: true)

        try journal.recover()
        XCTAssertFalse(FileManager.default.fileExists(atPath: finished.deletingLastPathComponent().path))
        XCTAssertEqual(try Data(contentsOf: unfinishedSave.appendingPathComponent("capture.json")), Data("{}".utf8))
        XCTAssertTrue(FileManager.default.fileExists(atPath: shooting.path))
        XCTAssertEqual(try journal.filmsWithStaging().map(\.title), ["Still being shot", "Finished with a save left"])
        XCTAssertEqual(try journal.filmsWithStaging().map { try journal.hasPendingCapture(filmID: $0.id) }, [false, true])
    }

    /// A staging folder that cannot be looked into never reads as a Film with nothing left to save.
    func testAStagingFolderThatCannotBeReadIsStillReported() throws {
        let journal = try FilmRepository(rootURL: root)
        let film = try journal.createFilm(camera: CameraCatalog.disposable1990s, title: "Finished")
        try journal.savePhotoCapture(filmID: film.id, sourceData: Data("source".utf8))
        try journal.completeEarly(filmID: film.id)
        let staging = root.appendingPathComponent("Staging")
        let commit = staging.appendingPathComponent("\(film.id)/Commit")
        try FileManager.default.createDirectory(at: commit, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: commit.appendingPathComponent("capture.json"))

        for folder in [commit, commit.deletingLastPathComponent(), staging] {
            try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: folder.path)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }
            try journal.recover()
            XCTAssertThrowsError(try journal.filmsWithStaging().map { try journal.hasPendingCapture(filmID: $0.id) },
                                 folder.lastPathComponent) {
                XCTAssertEqual(($0 as? CocoaError)?.code, .fileReadNoPermission)
            }
        }
        XCTAssertEqual(try journal.filmsWithStaging().map { try journal.hasPendingCapture(filmID: $0.id) }, [true])
    }

    /// The walk for leftover media runs while saves go on. One that has moved its file into Media and not yet recorded it
    /// keeps the file, and does not wait for the walk.
    func testASaveInTheMiddleOfTheMediaWalkKeepsItsFile() async throws {
        let journal = try FilmRepository(rootURL: root)
        let film = try journal.createFilm(camera: CameraCatalog.disposable1990s, title: "Still being shot")
        try journal.savePhotoCapture(filmID: film.id, sourceData: Data("first".utf8))
        let folder = root.appendingPathComponent("Media/\(film.id)")
        try Data("moved before a stop".utf8).write(to: folder.appendingPathComponent("source-9.bin"))

        let moved = DispatchSemaphore(value: 0), walked = DispatchSemaphore(value: 0)
        let root = root!
        let save = Task.detached {
            let saving = PausingFileManager(afterMove: { file in
                guard file.lastPathComponent == "source-2.bin" else { return }
                moved.signal()
                XCTAssertEqual(walked.wait(timeout: .now() + 4), .success, "A save waited for the walk")
            })
            try FilmRepository(rootURL: root, fileManager: saving).savePhotoCapture(filmID: film.id, sourceData: Data("second".utf8))
        }
        let walking = PausingFileManager(beforeListing: { listed in
            guard listed.lastPathComponent == film.id.uuidString else { return }
            XCTAssertEqual(moved.wait(timeout: .now() + 4), .success, "A save waited for the walk")
        }, afterListing: { listed in
            if listed.lastPathComponent == film.id.uuidString { walked.signal() }
        })
        try FilmRepository(rootURL: root, fileManager: walking).removeLeftoverMedia()
        try await save.value

        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted(), ["source-1.bin", "source-2.bin"])
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent("source-2.bin")), Data("second".utf8))
        XCTAssertEqual(try journal.film(id: film.id).savedCaptureCount, 2)
    }
}

/// Holds a save after its file is in place, and a walk around the listing of a folder.
private final class PausingFileManager: FileManager, @unchecked Sendable {
    private let afterMove, beforeListing, afterListing: (URL) -> Void

    init(afterMove: @escaping (URL) -> Void = { _ in }, beforeListing: @escaping (URL) -> Void = { _ in },
         afterListing: @escaping (URL) -> Void = { _ in }) {
        (self.afterMove, self.beforeListing, self.afterListing) = (afterMove, beforeListing, afterListing)
        super.init()
    }

    override func moveItem(at source: URL, to destination: URL) throws {
        try super.moveItem(at: source, to: destination)
        afterMove(destination)
    }

    override func contentsOfDirectory(at url: URL, includingPropertiesForKeys keys: [URLResourceKey]?,
                                      options mask: FileManager.DirectoryEnumerationOptions = []) throws -> [URL] {
        beforeListing(url)
        defer { afterListing(url) }
        return try super.contentsOfDirectory(at: url, includingPropertiesForKeys: keys, options: mask)
    }
}
