import CoreGraphics
import FilmDomain
@testable import FilmPersistence
import FilmRuntime
import Foundation
import ImageIO
import NativeAdapters
import RenderCore
import RenderFixtures
import XCTest

/// The Film screen's grid and the Journal show a print by the thumbnail kept of it, so a print is made once for each edit
/// and never again for each visit, and what they show stays what the whole print would show
/// (Evidence/NativeApp/kept-thumbnails-124.md).
final class PrintThumbnailTests: XCTestCase {
    private let edit = DarkroomRecipe(printExposureStops: 0.7, contrastGrade: 3, rotationQuarterTurns: 1)
    private var root: URL!
    private var repository: FilmRepository!
    private var processor: FilmProcessor!
    private var film: Film!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("PrintThumbnailTests-\(UUID())")
        let fixtures = root.appendingPathComponent("Fixtures")
        _ = try await RenderFixtureGenerator.writeFixtures(outputDirectory: fixtures)
        let source = try Data(contentsOf: fixtures.appendingPathComponent("synthetic-developed-photo.jpg"))
        repository = try FilmRepository(rootURL: root)
        film = try repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Roll")
        for _ in 0..<2 { try repository.savePhotoCapture(filmID: film.id, sourceData: source) }
        try repository.completeEarly(filmID: film.id)
        processor = try FilmProcessor(root: root, freeSpace: FreeSpace(availableBytes: LowStorage.thresholdBytes))
        try await processor.develop(filmID: film.id)
        _ = try await processor.saveRecipe(filmID: film.id, sequence: 2, recipe: edit)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    /// With both masters unreadable, any look that made a print again would fail.
    func testALaterVisitReadsTheKeptThumbnailAndMakesNoPrint() async throws {
        for sequence in 1...2 { _ = try await processor.thumbnail(filmID: film.id, sequence: sequence) }
        let kept = [try await keptThumbnail(1), try await keptThumbnail(2)]
        for sequence in 1...2 {
            let master = try repository.revealedAsset(filmID: film.id, sequenceNumber: sequence, kind: .master)
            try Data("no picture".utf8).write(to: master.url)
        }
        let relaunched = try FilmProcessor(root: root)
        for sequence in 1...2 {
            let shown = try await relaunched.thumbnail(filmID: film.id, sequence: sequence)
            XCTAssertTrue(try pixels(shown) == pixels(kept[sequence - 1]))
        }
    }

    func testTheThumbnailIsThePrintsOwnPictureAndTheKeptOneLooksTheSame() async throws {
        for sequence in 1...2 {
            let print = try await processor.photo(filmID: film.id, sequence: sequence)
            let expected = try reduced(print)
            let first = try await processor.thumbnail(filmID: film.id, sequence: sequence)
            XCTAssertTrue(try pixels(first) == pixels(expected), "The first look is the print itself, reduced")
            let kept = try await keptThumbnail(sequence)
            XCTAssertEqual([kept.width, kept.height], [expected.width, expected.height])
            XCTAssertEqual(kept.colorSpace?.name, expected.colorSpace?.name)
            XCTAssertLessThan(try meanDifference(kept, expected), 1)
        }
    }

    func testADamagedKeptThumbnailIsMadeAgain() async throws {
        _ = try await processor.thumbnail(filmID: film.id, sequence: 2)
        let whole = try pixels(try await keptThumbnail(2)), file = try repository.thumbnailFile(filmID: film.id, sequence: 2)
        let data = try Data(contentsOf: file)
        let expected = try pixels(reduced(try await processor.photo(filmID: film.id, sequence: 2)))
        let half = data.count / 2
        for damaged in [Data(), Data("no picture".utf8), data.prefix(200), data.prefix(half), data.dropLast(20),
                        data.prefix(half) + Data(count: data.count - half)] {
            try damaged.write(to: file)
            let shown = try await processor.thumbnail(filmID: film.id, sequence: 2)
            XCTAssertTrue(try pixels(shown) == expected, "\(damaged.count) of \(data.count) bytes")
            try await wait { try Data(contentsOf: file) != damaged }
            let remade = try await keptThumbnail(2)
            XCTAssertTrue(try pixels(remade) == whole)
        }
    }

    /// The app warns there that a capture may not save, so what is left is for captures (DEC-12).
    func testNoThumbnailIsKeptWhileTheAppWarnsOfLowStorage() async throws {
        let low = try FilmProcessor(root: root, freeSpace: FreeSpace(availableBytes: LowStorage.thresholdBytes - 1))
        let expected = try pixels(reduced(try await processor.photo(filmID: film.id, sequence: 1)))
        let shown = try await low.thumbnail(filmID: film.id, sequence: 1)
        XCTAssertTrue(try pixels(shown) == expected)
        // Print 2, asked for later and with room, is kept: print 1 would have been by then.
        _ = try await processor.thumbnail(filmID: film.id, sequence: 2)
        _ = try await keptThumbnail(2)
        XCTAssertFalse(FileManager.default.fileExists(atPath: try repository.thumbnailFile(filmID: film.id, sequence: 1).path))
    }

    /// As where the file system refuses the file: the picture shows, and the file is made once it can be.
    func testAThumbnailThatCannotBeKeptIsStillShown() async throws {
        let folder = root.appendingPathComponent("Thumbnails")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }
        let expected = try pixels(reduced(try await processor.photo(filmID: film.id, sequence: 2)))
        for _ in 0..<2 {
            let shown = try await processor.thumbnail(filmID: film.id, sequence: 2)
            XCTAssertTrue(try pixels(shown) == expected)
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
        _ = try await processor.thumbnail(filmID: film.id, sequence: 2)
        _ = try await keptThumbnail(2)
    }

    func testASavedEditShowsInPlaceOfTheKeptThumbnail() async throws {
        let unedited = try await processor.thumbnail(filmID: film.id, sequence: 1)
        _ = try await keptThumbnail(1)
        let earlier = try repository.thumbnailFile(filmID: film.id, sequence: 1)
        let print = try await processor.saveRecipe(filmID: film.id, sequence: 1, recipe: edit)
        XCTAssertFalse(FileManager.default.fileExists(atPath: earlier.path))
        let shown = try await processor.thumbnail(filmID: film.id, sequence: 1)
        XCTAssertTrue(try pixels(shown) == pixels(reduced(print)))
        XCTAssertFalse(try pixels(shown) == pixels(unedited))
    }

    func testTwoScreensAskingAtOnceShowTheSamePicture() async throws {
        let (processor, film) = (processor!, film!)
        let shown = try await withThrowingTaskGroup(of: CGImage.self) { group in
            for _ in 0..<2 { group.addTask { try await processor.thumbnail(filmID: film.id, sequence: 2) } }
            return try await group.reduce(into: []) { $0.append($1) }
        }
        XCTAssertTrue(try pixels(shown[0]) == pixels(shown[1]))
        _ = try await keptThumbnail(2)
        let folder = try repository.thumbnailFile(filmID: film.id, sequence: 2).deletingLastPathComponent()
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).count, 1)
    }

    /// A view that has gone waits for nothing (Evidence/NativeApp/journal-pictures-near-123.md), a kept file included.
    func testAThumbnailNobodyWaitsForIsNotRead() async throws {
        let (processor, film) = (processor!, film!)
        _ = try await processor.thumbnail(filmID: film.id, sequence: 2)
        _ = try await keptThumbnail(2)
        let left = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await processor.thumbnail(filmID: film.id, sequence: 2)
        }
        do { _ = try await left.value; XCTFail("A thumbnail nobody waits for was read") }
        catch { XCTAssertTrue(error is CancellationError, "\(error)") }
    }

    func testDiscardedAndDeletedPrintsShowNothing() async throws {
        for sequence in 1...2 {
            _ = try await processor.thumbnail(filmID: film.id, sequence: sequence)
            _ = try await keptThumbnail(sequence)
        }
        try await processor.discard(filmID: film.id, sequence: 1)
        await assertShowsNothing(1)
        try await processor.deleteFilm(filmID: film.id)
        await assertShowsNothing(2)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("Thumbnails").path), [])
    }

    private func assertShowsNothing(_ sequence: Int, line: UInt = #line) async {
        do { _ = try await processor.thumbnail(filmID: film.id, sequence: sequence); XCTFail("A removed print shows", line: line) }
        catch { XCTAssertTrue(error is PersistenceError, "\(error)", line: line) }
    }

    /// The kept file's own pixels, once it is there: the picture is shown before its file is written.
    private func keptThumbnail(_ sequence: Int) async throws -> CGImage {
        let file = try repository.thumbnailFile(filmID: film.id, sequence: sequence)
        try await wait { FileManager.default.fileExists(atPath: file.path) }
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(file as CFURL, nil))
        return try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    private struct NeverKept: Error {}

    private func wait(_ condition: () throws -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(60)
        while try !condition() {
            guard ContinuousClock.now < deadline else { throw NeverKept() }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    /// The picture both screens showed before thumbnails were kept: the whole print, reduced to 600 pixels.
    private func reduced(_ print: Data) throws -> CGImage {
        let source = try XCTUnwrap(CGImageSourceCreateWithData(print as CFData, nil))
        return try XCTUnwrap(CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 600
        ] as CFDictionary))
    }

    private func pixels(_ image: CGImage) throws -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(CGContext(data: buffer.baseAddress, width: image.width, height: image.height,
                bitsPerComponent: 8, bytesPerRow: image.width * 4, space: XCTUnwrap(image.colorSpace),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return bytes
    }

    /// In levels of 255, over the three colors.
    private func meanDifference(_ first: CGImage, _ second: CGImage) throws -> Double {
        let total = zip(try pixels(first), try pixels(second)).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
        return Double(total) / Double(first.width * first.height * 3)
    }
}

/// Free space as this test sets it, whatever the Mac that runs it has left.
private struct FreeSpace: FreeSpaceReading {
    let bytes: Int64
    init(availableBytes: Int64) { bytes = availableBytes }
    func availableBytes() throws -> Int64 { bytes }
}
