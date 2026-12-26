import FilmDomain
@testable import FilmPersistence
import Foundation
import RenderCore
import XCTest

/// A kept thumbnail is a private picture of a revealed print (Evidence/NativeApp/kept-thumbnails-124.md): it is made of
/// nothing sealed, goes with its print whichever way the print goes, and none is left behind by a stop in between
/// (PRD PRV-05, UX-03, STO-11).
final class KeptThumbnailTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("KeptThumbnailTests-\(UUID())")
    private let thumbnail = Data("a print's thumbnail".utf8)

    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    private func developedRoll(_ repository: FilmRepository, exposures: Int = 2, access: FilmAccess = .subscription) async throws -> Film {
        let film = try repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Roll", access: access)
        for _ in 0..<exposures { try repository.savePhotoCapture(filmID: film.id, sourceData: testPhotoData()) }
        try repository.completeEarly(filmID: film.id)
        try await developTestFilm(repository, filmID: film.id)
        return try repository.film(id: film.id)
    }

    @discardableResult
    private func keep(_ repository: FilmRepository, _ film: Film, _ sequence: Int) throws -> URL {
        let file = try repository.thumbnailFile(filmID: film.id, sequence: sequence)
        try repository.keepThumbnail(thumbnail, in: file, filmID: film.id, sequence: sequence)
        XCTAssertEqual(try Data(contentsOf: file), thumbnail)
        return file
    }

    private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    func testDiscardRemovesThePrintsThumbnailAndKeepsTheOthers() async throws {
        let repository = try FilmRepository(rootURL: root)
        let film = try await developedRoll(repository)
        let discarded = try keep(repository, film, 1), other = try keep(repository, film, 2)
        try repository.discardRevealedCapture(filmID: film.id, sequenceNumber: 1)
        XCTAssertFalse(exists(discarded.deletingLastPathComponent()))
        XCTAssertTrue(exists(other))
        XCTAssertThrowsError(try repository.thumbnailFile(filmID: film.id, sequence: 1))
    }

    func testDeleteFilmRemovesEveryThumbnailOfTheFilm() async throws {
        let repository = try FilmRepository(rootURL: root)
        let film = try await developedRoll(repository), survivor = try await developedRoll(repository, exposures: 1)
        let folder = try keep(repository, film, 1).deletingLastPathComponent().deletingLastPathComponent()
        try keep(repository, film, 2)
        let other = try keep(repository, survivor, 1)
        try repository.deleteFilm(filmID: film.id)
        XCTAssertFalse(exists(folder))
        XCTAssertTrue(exists(other))
        XCTAssertThrowsError(try repository.thumbnailFile(filmID: film.id, sequence: 1)) {
            XCTAssertEqual($0 as? PersistenceError, .filmNotFound)
        }
    }

    func testARetiredEventPictureTakesItsThumbnailWithIt() async throws {
        let repository = try FilmRepository(rootURL: root)
        let roll = try await developedRoll(repository, access: .groupRoll(eventID: "event-1"))
        let retired = try keep(repository, roll, 1), other = try keep(repository, roll, 2)
        try repository.retireEventCapture(filmID: roll.id, sequenceNumber: 1)
        XCTAssertFalse(exists(retired))
        XCTAssertTrue(exists(other))
        XCTAssertThrowsError(try repository.thumbnailFile(filmID: roll.id, sequence: 1))
    }

    func testSavingAnEditRemovesTheEarlierEditsThumbnail() async throws {
        let repository = try FilmRepository(rootURL: root)
        let film = try await developedRoll(repository)
        let unedited = try keep(repository, film, 1), other = try keep(repository, film, 2)
        try repository.saveDarkroomRecipe(filmID: film.id, sequence: 1, recipe: DarkroomRecipe(printExposureStops: 1))
        XCTAssertFalse(exists(unedited))
        XCTAssertTrue(exists(other))
        let edited = try keep(repository, film, 1)
        XCTAssertNotEqual(edited, unedited)
        // Reset to Original prints as the unedited print does, and nothing of the edit is left.
        try repository.saveDarkroomRecipe(filmID: film.id, sequence: 1, recipe: DarkroomRecipe())
        XCTAssertFalse(exists(edited))
    }

    /// The removal of the file fails, as it would were the app stopped there: the print is gone and its thumbnail is not.
    func testAThumbnailLeftByAStopAfterTheDiscardIsRemovedAtTheNextLaunch() async throws {
        let failing = FailingRemovals()
        let repository = try FilmRepository(rootURL: root, fileManager: failing)
        let film = try await developedRoll(repository), deleted = try await developedRoll(repository, exposures: 1)
        let discarded = try keep(repository, film, 1), other = try keep(repository, film, 2)
        let ofDeleted = try keep(repository, deleted, 1)
        failing.folder = root.appendingPathComponent("Thumbnails")
        XCTAssertThrowsError(try repository.discardRevealedCapture(filmID: film.id, sequenceNumber: 1))
        XCTAssertThrowsError(try repository.deleteFilm(filmID: deleted.id))
        XCTAssertTrue(exists(discarded) && exists(ofDeleted), "The stop left both files")
        XCTAssertThrowsError(try repository.thumbnailFile(filmID: film.id, sequence: 1), "No screen is given the file meanwhile")

        try FilmRepository(rootURL: root).recover()
        XCTAssertFalse(exists(discarded))
        XCTAssertFalse(exists(ofDeleted))
        XCTAssertTrue(exists(other))
    }

    /// The edit is saved before its earlier thumbnail is removed, so a removal that fails must not undo or fail the Save.
    func testASaveStandsWhenTheEarlierThumbnailCannotBeRemoved() async throws {
        let failing = FailingRemovals()
        let repository = try FilmRepository(rootURL: root, fileManager: failing)
        let film = try await developedRoll(repository)
        let unedited = try keep(repository, film, 1)
        failing.folder = root.appendingPathComponent("Thumbnails")
        let recipe = DarkroomRecipe(printExposureStops: 1)
        try repository.saveDarkroomRecipe(filmID: film.id, sequence: 1, recipe: recipe)
        XCTAssertEqual(try repository.darkroomRecipe(filmID: film.id, sequence: 1), recipe)
        XCTAssertNotEqual(try repository.thumbnailFile(filmID: film.id, sequence: 1), unedited, "The earlier edit's file has no reader")
        failing.folder = nil
        try keep(repository, film, 1)
        XCTAssertFalse(exists(unedited), "It goes when the next thumbnail is kept")
    }

    /// A build from before thumbnails discards a print without knowing of them.
    func testRecoveryRemovesOnlyThumbnailsWithNoPrint() async throws {
        let repository = try FilmRepository(rootURL: root)
        let film = try await developedRoll(repository)
        let kept = try keep(repository, film, 1)
        let withoutPrint = ["\(film.id)/9", "\(UUID())/1"].map { root.appendingPathComponent("Thumbnails/\($0)/1-0.jpg") }
        for file in withoutPrint {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try thumbnail.write(to: file)
        }
        try repository.recover()
        XCTAssertEqual(withoutPrint.map(exists), [false, false])
        XCTAssertEqual(try Data(contentsOf: kept), thumbnail)
    }

    func testAThumbnailMadeBeforeADiscardADeletionOrAnEditIsNotKept() async throws {
        let repository = try FilmRepository(rootURL: root)
        let film = try await developedRoll(repository, exposures: 3)
        let files = try (1...3).map { try repository.thumbnailFile(filmID: film.id, sequence: $0) }
        try repository.saveDarkroomRecipe(filmID: film.id, sequence: 1, recipe: DarkroomRecipe(printExposureStops: 1))
        try repository.keepThumbnail(thumbnail, in: files[0], filmID: film.id, sequence: 1)
        // Another connection discards, as an event Roll's does.
        try FilmRepository(rootURL: root).discardRevealedCapture(filmID: film.id, sequenceNumber: 2)
        XCTAssertThrowsError(try repository.keepThumbnail(thumbnail, in: files[1], filmID: film.id, sequence: 2))
        try FilmRepository(rootURL: root).deleteFilm(filmID: film.id)
        XCTAssertThrowsError(try repository.keepThumbnail(thumbnail, in: files[2], filmID: film.id, sequence: 3))
        XCTAssertEqual(files.map(exists), [false, false, false])
    }

    func testASealedCaptureHasNoThumbnail() throws {
        let repository = try FilmRepository(rootURL: root)
        let film = try repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Roll")
        try repository.savePhotoCapture(filmID: film.id, sourceData: testPhotoData())
        XCTAssertThrowsError(try repository.thumbnailFile(filmID: film.id, sequence: 1)) {
            XCTAssertEqual($0 as? PersistenceError, .mediaNotRevealed)
        }
        try repository.completeEarly(filmID: film.id)
        _ = try repository.beginDevelopment(filmID: film.id)
        try repository.writeDevelopedMaster(filmID: film.id, sequenceNumber: 1, data: testPhotoData())
        XCTAssertThrowsError(try repository.thumbnailFile(filmID: film.id, sequence: 1), "Developed, and not yet revealed") {
            XCTAssertEqual($0 as? PersistenceError, .mediaNotRevealed)
        }
    }

    func testThumbnailsStayOutOfTheBackup() throws {
        _ = try FilmRepository(rootURL: root)
        let folder = root.appendingPathComponent("Thumbnails")
        XCTAssertEqual(try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
    }
}

/// Refuses to remove anything inside `folder`, as a file system error or a stopped app would.
private final class FailingRemovals: FileManager, @unchecked Sendable {
    var folder: URL?

    override func removeItem(at url: URL) throws {
        if let folder, url.standardizedFileURL.path.hasPrefix(folder.standardizedFileURL.path + "/") {
            throw CocoaError(.fileWriteNoPermission)
        }
        try super.removeItem(at: url)
    }
}
