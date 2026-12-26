import FilmDomain
import FilmPersistence
import Foundation
import RenderFixtures
import XCTest

final class SourceCleanupTests: XCTestCase {
    func testCompletedRollAcceptsOriginalChoiceBeforeDevelopmentWithoutRevealingSources() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = try FilmRepository(rootURL: root)
        let film = try repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Synthetic")
        try repository.savePhotoCapture(filmID: film.id, sourceData: Data("sealed source".utf8))
        XCTAssertThrowsError(try repository.chooseOriginalExport(filmID: film.id, sequenceNumber: 1, export: false))
        try repository.completeEarly(filmID: film.id)
        try repository.chooseOriginalExport(filmID: film.id, sequenceNumber: 1, export: false)

        let reopened = try FilmRepository(rootURL: root)
        XCTAssertEqual(try reopened.originalDisposition(filmID: film.id, sequenceNumber: 1), .declined)
        XCTAssertEqual(try reopened.film(id: film.id).developmentState, .notStarted)
        XCTAssertEqual(try reopened.film(id: film.id).captures.map(\.revealState), [.sealed])
        XCTAssertThrowsError(try reopened.revealedAsset(filmID: film.id, sequenceNumber: 1, kind: .source))
        XCTAssertThrowsError(try reopened.cleanupSourceAfterVerifiedMaster(filmID: film.id, sequenceNumber: 1))
        XCTAssertTrue(try reopened.assetExists(filmID: film.id, sequenceNumber: 1, kind: .source))
    }

    func testNondecodableMasterAndSealedOriginalCannotAuthorizeCleanupOrExport() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = try FilmRepository(rootURL: root)
        let film = try repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Synthetic")
        try repository.savePhotoCapture(filmID: film.id, sourceData: Data("original".utf8))
        XCTAssertThrowsError(try repository.revealedAsset(filmID: film.id, sequenceNumber: 1, kind: .source))
        XCTAssertThrowsError(try repository.chooseOriginalExport(filmID: film.id, sequenceNumber: 1, export: false))
        try repository.completeEarly(filmID: film.id)
        _ = try repository.beginDevelopment(filmID: film.id)
        try repository.chooseOriginalExport(filmID: film.id, sequenceNumber: 1, export: false)
        try repository.writeDevelopedMaster(filmID: film.id, sequenceNumber: 1, data: Data("not an image".utf8))
        let master = try XCTUnwrap(repository.mediaAsset(filmID: film.id, sequenceNumber: 1, kind: .master))
        XCTAssertThrowsError(try VerifiedMedia.photo(at: master.url))
        XCTAssertThrowsError(try repository.finishVerifiedDevelopment(filmID: film.id, verifiedMedia: []))
        XCTAssertThrowsError(try repository.cleanupSourceAfterVerifiedMaster(filmID: film.id, sequenceNumber: 1))
        XCTAssertTrue(try repository.assetExists(filmID: film.id, sequenceNumber: 1, kind: .source))
    }

    func testExportRequestedCannotDeleteSourceUntilMatchingSuccessfulReceiptAndDecode() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let fixtures = root.appendingPathComponent("Fixtures")
        _ = try await RenderFixtureGenerator.writeFixtures(outputDirectory: fixtures)
        let repository = try FilmRepository(rootURL: root)
        let film = try repository.createFilm(camera: CameraCatalog.instant1970s, title: "Synthetic")
        let data = try Data(contentsOf: fixtures.appendingPathComponent("synthetic-developed-photo.jpg"))
        try repository.savePhotoCapture(filmID: film.id, sourceData: data)
        try repository.writeDevelopedMaster(filmID: film.id, sequenceNumber: 1, data: data)
        try revealTestInstant(repository, filmID: film.id)
        let master = try XCTUnwrap(repository.mediaAsset(filmID: film.id, sequenceNumber: 1, kind: .master))
        let verification = try VerifiedMedia.photo(at: master.url)
        XCTAssertThrowsError(try repository.cleanupSourceAfterVerifiedMaster(filmID: film.id, sequenceNumber: 1, verifiedMedia: [verification]))
        try repository.chooseOriginalExport(filmID: film.id, sequenceNumber: 1, export: true)
        XCTAssertThrowsError(try repository.cleanupSourceAfterVerifiedMaster(filmID: film.id, sequenceNumber: 1, verifiedMedia: [verification])) {
            XCTAssertEqual($0 as? PersistenceError, .originalExportPending)
        }
        XCTAssertThrowsError(try repository.recordSuccessfulOriginalExport(
            filmID: film.id, sequenceNumber: 1, sourceSHA256: "wrong", photosIdentifier: "synthetic-receipt"
        ))
        XCTAssertThrowsError(try repository.recordSuccessfulOriginalExport(
            filmID: film.id, sequenceNumber: 1, sourceSHA256: verification.sha256, photosIdentifier: ""
        ))
        XCTAssertTrue(try repository.assetExists(filmID: film.id, sequenceNumber: 1, kind: .source))
        try repository.recordSuccessfulOriginalExport(
            filmID: film.id, sequenceNumber: 1, sourceSHA256: verification.sha256, photosIdentifier: "synthetic-success"
        )
        let reopened = try FilmRepository(rootURL: root)
        try reopened.cleanupSourceAfterVerifiedMaster(filmID: film.id, sequenceNumber: 1, verifiedMedia: [verification])
        XCTAssertFalse(try reopened.assetExists(filmID: film.id, sequenceNumber: 1, kind: .source))
        XCTAssertEqual(try Data(contentsOf: master.url), data)
    }

    func testChangedMasterAfterDecodeKeepsSource() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let fixtures = root.appendingPathComponent("Fixtures")
        _ = try await RenderFixtureGenerator.writeFixtures(outputDirectory: fixtures)
        let repository = try FilmRepository(rootURL: root)
        let film = try repository.createFilm(camera: CameraCatalog.instant1970s, title: "Synthetic")
        let data = try Data(contentsOf: fixtures.appendingPathComponent("synthetic-developed-photo.jpg"))
        try repository.savePhotoCapture(filmID: film.id, sourceData: data)
        try repository.writeDevelopedMaster(filmID: film.id, sequenceNumber: 1, data: data)
        try revealTestInstant(repository, filmID: film.id)
        try repository.chooseOriginalExport(filmID: film.id, sequenceNumber: 1, export: false)
        let master = try XCTUnwrap(repository.mediaAsset(filmID: film.id, sequenceNumber: 1, kind: .master))
        let verification = try VerifiedMedia.photo(at: master.url)
        try Data("corrupted after decode".utf8).write(to: master.url)
        XCTAssertThrowsError(try repository.cleanupSourceAfterVerifiedMaster(filmID: film.id, sequenceNumber: 1, verifiedMedia: [verification])) {
            XCTAssertEqual($0 as? PersistenceError, .masterChecksumMismatch)
        }
        XCTAssertTrue(try repository.assetExists(filmID: film.id, sequenceNumber: 1, kind: .source))
    }

    func testMovieCleanupRequiresDecodableClipAndFullMovieWhileRetainingBoth() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let fixtures = root.appendingPathComponent("Fixtures")
        let manifest = try await RenderFixtureGenerator.writeFixtures(outputDirectory: fixtures)
        let repository = try FilmRepository(rootURL: root)
        let film = try repository.createFilm(camera: CameraCatalog.super8HomeMovie, title: "Synthetic", movieOrientation: .landscape)
        let data = try Data(contentsOf: fixtures.appendingPathComponent("synthetic-developed-movie.mov"))
        try repository.saveMovieClip(filmID: film.id, sourceData: data, durationSeconds: manifest.movie.durationSeconds, orientation: .landscape)
        try repository.completeEarly(filmID: film.id)
        _ = try repository.beginDevelopment(filmID: film.id)
        try repository.writeDevelopedClip(filmID: film.id, sequenceNumber: 1, data: data)
        try repository.chooseOriginalExport(filmID: film.id, sequenceNumber: 1, export: false)
        let clip = try XCTUnwrap(repository.mediaAsset(filmID: film.id, sequenceNumber: 1, kind: .clip))
        let verification = try await VerifiedMedia.movie(at: clip.url)
        XCTAssertGreaterThan(verification.decodedFrameCount, 1)
        XCTAssertThrowsError(try repository.cleanupSourceAfterVerifiedMaster(filmID: film.id, sequenceNumber: 1, verifiedMedia: [verification]))
        try repository.writeAssembledMovie(filmID: film.id, data: data, clipSequenceNumbers: [1], verification: verification)
        try repository.finishVerifiedDevelopment(filmID: film.id, verifiedMedia: [verification])
        try repository.cleanupSourceAfterVerifiedMaster(filmID: film.id, sequenceNumber: 1, verifiedMedia: [verification])
        XCTAssertFalse(try repository.assetExists(filmID: film.id, sequenceNumber: 1, kind: .source))
        XCTAssertEqual(try Data(contentsOf: clip.url), data)
        XCTAssertTrue(try repository.assembledMovieExists(filmID: film.id))
    }

    /// PRD 2.1 FR-08: a Movie Film's originals go in one removal, so whatever keeps one of them keeps them all.
    func testAMovieFilmsOriginalsAllStayWhileOneOfThemMayNotGo() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = try FilmRepository(rootURL: root)
        let (film, verified) = try await developedMovieFilm(repository, root: root)
        let remove = { try repository.cleanupSourcesAfterVerifiedMasters(filmID: film.id, sequenceNumbers: [1, 2, 3], verifiedMedia: $0) }
        func assertAllStay(_ expected: PersistenceError, _ verifiedMedia: [VerifiedMedia], _ why: String) {
            XCTAssertThrowsError(try remove(verifiedMedia), why) { XCTAssertEqual($0 as? PersistenceError, expected, why) }
            for sequence in 1...3 {
                XCTAssertTrue(try repository.assetExists(filmID: film.id, sequenceNumber: sequence, kind: .source), why)
            }
        }

        try repository.chooseOriginalExport(filmID: film.id, sequenceNumber: 1, export: false)
        try repository.chooseOriginalExport(filmID: film.id, sequenceNumber: 2, export: true)
        assertAllStay(.originalExportPending, verified, "The second original is not saved to Photos yet")
        let second = try XCTUnwrap(repository.mediaAsset(filmID: film.id, sequenceNumber: 2, kind: .source))
        try repository.recordSuccessfulOriginalExport(filmID: film.id, sequenceNumber: 2, sourceSHA256: second.record.sha256,
                                                      photosIdentifier: "synthetic-success")
        assertAllStay(.originalChoiceRequired, verified, "The third original has no choice")
        try repository.chooseOriginalExport(filmID: film.id, sequenceNumber: 3, export: false)

        for (sequence, kind) in [(3, StoredAsset.Kind.clip), (0, .movie)] {
            let asset = try repository.revealedAsset(filmID: film.id, sequenceNumber: sequence, kind: kind)
            assertAllStay(.invalidMedia, verified.filter { $0.sha256 != asset.record.sha256 }, "\(kind) \(sequence) is not verified")
            let whole = try Data(contentsOf: asset.url)
            try (whole.dropLast() + [whole.last! ^ 0xff]).write(to: asset.url)
            assertAllStay(.masterChecksumMismatch, verified, "\(kind) \(sequence) is damaged")
            try FileManager.default.removeItem(at: asset.url)
            assertAllStay(.missingVerifiedMaster, verified, "\(kind) \(sequence) is missing")
            try whole.write(to: asset.url)
        }

        try remove(verified)
        for sequence in 1...3 {
            XCTAssertFalse(try repository.assetExists(filmID: film.id, sequenceNumber: sequence, kind: .source))
            XCTAssertTrue(try repository.assetExists(filmID: film.id, sequenceNumber: sequence, kind: .clip))
        }
        XCTAssertTrue(try repository.assembledMovieExists(filmID: film.id))
    }

    /// PRD 2.1 FR-08: an original the person chose to remove does not stay because its file could not be deleted at once.
    func testAnOriginalWhoseFileCannotBeDeletedYetGoesAtTheNextLaunch() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let manager = FailingRemovalFileManager()
        let repository = try FilmRepository(rootURL: root, fileManager: manager)
        let (film, verified) = try await developedMovieFilm(repository, root: root)
        for sequence in 1...3 { try repository.chooseOriginalExport(filmID: film.id, sequenceNumber: sequence, export: false) }
        let files = try (1...3).map { try XCTUnwrap(repository.mediaAsset(filmID: film.id, sequenceNumber: $0, kind: .source)).url }
        manager.failAtLastPathComponents = [files[1].lastPathComponent]

        XCTAssertThrowsError(try repository.cleanupSourcesAfterVerifiedMasters(
            filmID: film.id, sequenceNumbers: [1, 2, 3], verifiedMedia: verified))
        XCTAssertEqual(files.map { FileManager.default.fileExists(atPath: $0.path) }, [false, true, false])
        XCTAssertNil(try repository.mediaAsset(filmID: film.id, sequenceNumber: 2, kind: .source), "Nothing shows it any more")
        try FilmRepository(rootURL: root).recover()
        XCTAssertFalse(FileManager.default.fileExists(atPath: files[1].path))
        XCTAssertTrue(try repository.assembledMovieExists(filmID: film.id))
    }

    /// A developed Super 8 Film of three clips whose Developed Clips and Movie are four different files, with the
    /// verification of each, and with no choice for its originals.
    private func developedMovieFilm(_ repository: FilmRepository, root: URL) async throws -> (Film, [VerifiedMedia]) {
        let fixtures = root.appendingPathComponent("Fixtures")
        let manifest = try await RenderFixtureGenerator.writeFixtures(outputDirectory: fixtures)
        let data = try Data(contentsOf: fixtures.appendingPathComponent("synthetic-developed-movie.mov"))
        // An empty `free` atom at the end changes a movie's bytes and nothing in it.
        func distinct(_ number: Int) -> Data { (0..<number).reduce(data) { data, _ in data + Data([0, 0, 0, 8]) + Data("free".utf8) } }
        let film = try repository.createFilm(camera: CameraCatalog.super8HomeMovie, title: "Synthetic", movieOrientation: .landscape)
        for _ in 1...3 {
            try repository.saveMovieClip(filmID: film.id, sourceData: data, durationSeconds: manifest.movie.durationSeconds, orientation: .landscape)
        }
        try repository.completeEarly(filmID: film.id)
        _ = try repository.beginDevelopment(filmID: film.id)
        var verified: [VerifiedMedia] = []
        for sequence in 1...3 {
            try repository.writeDevelopedClip(filmID: film.id, sequenceNumber: sequence, data: distinct(sequence))
            let clip = try XCTUnwrap(repository.mediaAsset(filmID: film.id, sequenceNumber: sequence, kind: .clip))
            verified.append(try await VerifiedMedia.movie(at: clip.url))
        }
        let movie = fixtures.appendingPathComponent("assembled.mov")
        try distinct(4).write(to: movie)
        verified.append(try await VerifiedMedia.movie(at: movie))
        try repository.writeAssembledMovie(filmID: film.id, data: distinct(4), clipSequenceNumbers: [1, 2, 3], verification: verified[3])
        try repository.finishVerifiedDevelopment(filmID: film.id, verifiedMedia: verified)
        return (try repository.film(id: film.id), verified)
    }

    private func makeRoot() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("SourceCleanupTests-\(UUID())")
    }
}
