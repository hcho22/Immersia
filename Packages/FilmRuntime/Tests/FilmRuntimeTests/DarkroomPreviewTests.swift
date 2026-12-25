import CoreGraphics
import FilmDomain
import FilmPersistence
import FilmRuntime
import Foundation
import RenderCore
import XCTest

/// The open Darkroom through the production repository and processor. The intents are those of
/// Evidence/NativeApp/darkroom-preview-127.md: a change shows without a print, a Save and the photo view after it make
/// one print between them and its bytes are what they always were, the photo and the print the Darkroom keeps are private
/// copies that go with it, and a preview passes the same sealed check as a print.
///
/// The master's file is moved away where a test has to show that nothing reads it: a print cannot be made without it.
final class DarkroomPreviewTests: XCTestCase {
    private static let shownPixels = 600
    private static let recipe = DarkroomRecipe(printExposureStops: 0.7, straighteningDegrees: 3)
    private var root: URL!
    private var repository: FilmRepository!
    private var processor: FilmProcessor!
    private var film: Film!

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("DarkroomPreviewTests-\(UUID())")
        repository = try FilmRepository(rootURL: root)
        film = try repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Roll")
        for _ in 0..<2 { try repository.savePhotoCapture(filmID: film.id, sourceData: try Self.photograph()) }
        try repository.completeEarly(filmID: film.id)
        processor = try FilmProcessor(root: root)
        try await processor.develop(filmID: film.id)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
    }

    /// Zoomed in on, saved and shown again in the photo view, an edit is printed once, and the saved print has the bytes
    /// the renderer gives it without a Darkroom.
    func testACloserLookASaveAndThePhotoViewAfterItMakeOnePrint() async throws {
        let master = try masterURL()
        let expected = try NativePhotoRenderer.print(master: Data(contentsOf: master), recipe: Self.recipe, camera: film.camera)
        _ = try await preview(Self.recipe)
        let looked = try await processor.darkroomPrint(filmID: film.id, sequence: 1, recipe: Self.recipe)
        try FileManager.default.removeItem(at: master)

        let saved = try await processor.saveRecipe(filmID: film.id, sequence: 1, recipe: Self.recipe)
        let shown = try await processor.photo(filmID: film.id, sequence: 1)
        XCTAssertEqual(looked, expected)
        XCTAssertEqual(saved, expected)
        XCTAssertEqual(shown, expected)
        XCTAssertEqual(try repository.darkroomRecipe(filmID: film.id, sequence: 1), Self.recipe)
    }

    /// A Save without a closer look prints the edit as it is at the Save, whatever was previewed or printed before it.
    func testASavePrintsTheEditItSaves() async throws {
        let master = try Data(contentsOf: masterURL())
        _ = try await preview(Self.recipe)
        _ = try await processor.darkroomPrint(filmID: film.id, sequence: 1, recipe: Self.recipe)
        let last = DarkroomRecipe(contrastGrade: 4)
        let saved = try await processor.saveRecipe(filmID: film.id, sequence: 1, recipe: last)
        XCTAssertEqual(saved, try NativePhotoRenderer.print(master: master, recipe: last, camera: film.camera))
        let other = try await processor.photo(filmID: film.id, sequence: 2)
        XCTAssertEqual(other, try Data(contentsOf: masterURL(2)), "The other print of the Film is its own")
    }

    /// Closing lets go of the photo and the print, as Cancel, Save and a memory warning do.
    func testClosingTheDarkroomLetsGoOfItsPhotoAndPrint() async throws {
        var kept = try await keptPhoto()
        XCTAssertNotNil(kept.image, "The open Darkroom keeps its photo")
        _ = try await processor.saveRecipe(filmID: film.id, sequence: 1, recipe: Self.recipe)
        XCTAssertNil(kept.image, "A Save lets the photo go before it prints")

        kept = try await keptPhoto()
        await processor.closeDarkroom()
        XCTAssertNil(kept.image)
        try FileManager.default.removeItem(at: masterURL())
        await assertThrows("The saved print is made again, not kept") {
            _ = try await self.processor.photo(filmID: self.film.id, sequence: 1)
        }
    }

    func testDiscardingThePhotoLetsGoOfIt() async throws {
        let kept = try await keptPhoto()
        try await processor.discard(filmID: film.id, sequence: 2)
        XCTAssertNotNil(kept.image, "Another photo's discard leaves the open Darkroom its photo")
        try await processor.discard(filmID: film.id, sequence: 1)
        XCTAssertNil(kept.image)
        await assertThrows("A discarded photo shows no preview") { _ = try await self.preview(.original) }
    }

    /// Deleted from another screen, the Film leaves nothing in memory and a change made after it shows nothing.
    func testDeletingTheFilmLetsGoOfItsPhoto() async throws {
        let kept = try await keptPhoto()
        XCTAssertNotNil(kept.image)
        try await processor.deleteFilm(filmID: film.id)
        XCTAssertNil(kept.image)
        await assertThrows("A deleted Film shows no preview") { _ = try await self.preview(.original) }
    }

    /// A change made since, or Cancel, cancels the preview that waits: it draws nothing and opens no Darkroom again.
    func testACancelledPreviewDrawsNothingAndKeepsNothing() async throws {
        let processor = processor!, filmID = film.id
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            _ = try await processor.preview(filmID: filmID, sequence: 1, recipe: Self.recipe, maximumPixels: Self.shownPixels)
        }
        do {
            try await cancelled.value
            XCTFail("A cancelled preview must not be drawn")
        } catch { XCTAssertTrue(error is CancellationError, "\(error)") }

        // No Darkroom is open, so a Save keeps no print: with the master gone there is none to show.
        _ = try await processor.saveRecipe(filmID: filmID, sequence: 1, recipe: Self.recipe)
        try FileManager.default.removeItem(at: masterURL())
        await assertThrows("Nothing was kept") { _ = try await processor.photo(filmID: filmID, sequence: 1) }
    }

    /// An Instant print still sealed is not previewed, as it is not printed.
    func testASealedPhotoIsNotPreviewed() async throws {
        let pack = try repository.createFilm(camera: CameraCatalog.instant1970s, title: "Pack")
        try repository.savePhotoCapture(filmID: pack.id, sourceData: try Self.photograph())
        do {
            _ = try await processor.preview(filmID: pack.id, sequence: 1, recipe: .original, maximumPixels: Self.shownPixels)
            XCTFail("A sealed photo must not be shown")
        } catch { XCTAssertEqual(error as? PersistenceError, .mediaNotRevealed) }
    }

    // MARK: Helpers

    private struct KeptPhoto { weak var image: CGImage? }

    /// The photo the Darkroom keeps, which an unedited preview at the photo's own size shows as it is.
    private func keptPhoto() async throws -> KeptPhoto { KeptPhoto(image: try await preview(.original).image) }

    private func preview(_ recipe: DarkroomRecipe) async throws -> PrintPreview {
        try await processor.preview(filmID: film.id, sequence: 1, recipe: recipe, maximumPixels: Self.shownPixels)
    }

    private func masterURL(_ sequence: Int = 1) throws -> URL {
        try repository.revealedAsset(filmID: film.id, sequenceNumber: sequence, kind: .master).url
    }

    private func assertThrows(_ message: String, _ body: () async throws -> Void) async {
        do {
            try await body()
            XCTFail(message)
        } catch {}
    }

    /// The app's own introduction photograph (CC0).
    private static func photograph() throws -> Data {
        try Data(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../../../App/Immersia/Sources/Resources/Introduction/introduction-scene.jpg"))
    }
}
