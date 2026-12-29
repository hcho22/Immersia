import FilmDomain
import FilmPersistence
import FilmRuntime
import Foundation
import NativeAdapters
import RenderCore
import RenderFixtures
import XCTest

/// A print made ahead of the person who will likely want it next is the print `photo` makes, only where it may be seen and
/// is only read, and never beside work a person started (Evidence/NativeApp/prints-in-hand-140.md).
final class PrintAheadTests: XCTestCase {
    /// Rendering an edited print takes as long as the Darkroom's own print, which would wait behind it, so none is made ahead.
    func testAPrintIsMadeAheadAsPhotoMakesItAndOnlyWhileItHasNoEdits() async throws {
        try XCTSkipUnless(NativePhotoRenderer.readsFilmTables, "Core Image cannot run the tetrahedral reader here")
        let edits: [(CameraPackage, FilmStock?, DarkroomRecipe)] = [
            (CameraCatalog.disposable1990s, nil, DarkroomRecipe(printExposureStops: 0.5)),
            (CameraCatalog.mediumFormat6x6, .color, DarkroomRecipe(dodgeBurnMasks: [
                LocalMask(kind: .burn, points: [MaskPoint(x: 0.7, y: 0.6)], exposureStops: 0.5)])),
            (CameraCatalog.mediumFormat6x6, .blackAndWhite,
             DarkroomRecipe(chemicalToning: ChemicalToning(chemistry: .selenium, amount: 0.5))),
            (CameraCatalog.instant1970s, nil, DarkroomRecipe(rotationQuarterTurns: 1))
        ]
        for (camera, stock, edit) in edits {
            let developed = try await DevelopedPhotos(of: 1, camera: camera, stock: stock)
            defer { developed.remove() }
            let (processor, id) = (developed.processor, developed.film.id)
            let shown = try await processor.photo(filmID: id, sequence: 1)
            let unedited = try await processor.photoAhead(filmID: id, sequence: 1)
            XCTAssertEqual(unedited, shown, camera.displayName)
            _ = try await processor.saveRecipe(filmID: id, sequence: 1, recipe: edit)
            let edited = try await processor.photoAhead(filmID: id, sequence: 1)
            XCTAssertNil(edited, camera.displayName)
            _ = try await processor.saveRecipe(filmID: id, sequence: 1, recipe: .original)
            let reset = try await processor.photoAhead(filmID: id, sequence: 1)
            XCTAssertEqual(reset, shown, camera.displayName)
        }
    }

    func testAPrintIsMadeAheadOnlyWhereItMayBeSeen() async throws {
        let developed = try await DevelopedPhotos(of: 3, camera: CameraCatalog.instant1970s)
        defer { developed.remove() }
        let (processor, id) = (developed.processor, developed.film.id)
        let ready = try await processor.photoAhead(filmID: id, sequence: 3)
        XCTAssertNotNil(ready)

        try await processor.discard(filmID: id, sequence: 2)
        await assertRefused(.mediaNotRevealed, "a discarded print") { try await processor.photoAhead(filmID: id, sequence: 2) }
        try developed.expose()
        await assertRefused(.mediaNotRevealed, "a sealed exposure") { try await processor.photoAhead(filmID: id, sequence: 4) }
        try await processor.deleteFilm(filmID: id)
        await assertRefused(.filmNotFound, "a deleted Film") { try await processor.photoAhead(filmID: id, sequence: 3) }
    }

    /// A person started each of these, and a print nobody has asked for is not in its way.
    func testNoPrintIsMadeAheadWhileADevelopmentAnExportOrARemovalRuns() async throws {
        let developed = try await DevelopedPhotos(of: 1, camera: CameraCatalog.instant1970s)
        defer { developed.remove() }
        let id = developed.film.id
        try developed.expose()
        let other = try developed.exposedDisposable(), movie = try await developed.developedMovie()
        let work: [(String, @Sendable (FilmProcessor, Gate) async throws -> Void)] = [
            ("its own Film's Development", { processor, _ in try await processor.develop(filmID: id) }),
            ("another Film's Development", { processor, _ in try await processor.develop(filmID: other) }),
            ("an export", { processor, gate in
                try await processor.export(filmID: id, sequences: [1], originals: false,
                                           coordinator: PhotoExportCoordinator(authorizer: Allowed(), writer: GatedWriter(gate: gate)))
            }),
            // The Movie is made anew without the discarded clip.
            ("a removal", { processor, _ in try await processor.discard(filmID: movie, sequence: 1)?.value })
        ]
        for (name, start) in work {
            let gate = Gate()
            let processor = try FilmProcessor(root: developed.root) { _, stage in if stage == .beforeBegin { await gate.reach() } }
            let running = Task { try await start(processor, gate) }
            await gate.reached()
            let beside = try await processor.photoAhead(filmID: id, sequence: 1)
            XCTAssertNil(beside, name)
            await gate.open()
            try await running.value
            let afterwards = try await processor.photoAhead(filmID: id, sequence: 1)
            XCTAssertNotNil(afterwards, name)
        }
    }

    func testAPrintNobodyWantsAnyMoreOnceItsTurnComesIsNotMade() async throws {
        let developed = try await DevelopedPhotos(of: 1, camera: CameraCatalog.instant1970s)
        defer { developed.remove() }
        let (processor, id) = (developed.processor, developed.film.id)
        let (turnBegan, began) = AsyncStream<Void>.makeStream()
        let end = DispatchSemaphore(value: 0)
        let turn = Task { await processor.holdTurn(began: began, until: end) }
        for await _ in turnBegan { break }
        let ahead = Task { try await processor.photoAhead(filmID: id, sequence: 1) }
        // Long enough for it to be in line, so that a look only before its turn would find it still wanted.
        try await Task.sleep(for: .milliseconds(100))
        ahead.cancel()
        end.signal()
        await turn.value
        do { _ = try await ahead.value; XCTFail("A print nobody wants was made") }
        catch { XCTAssertTrue(error is CancellationError, "\(error)") }
    }

    private func assertRefused(_ expected: PersistenceError, _ what: String, line: UInt = #line,
                               _ make: () async throws -> Data?) async {
        do { _ = try await make(); XCTFail("\(what) was made", line: line) }
        catch { XCTAssertEqual(error as? PersistenceError, expected, what, line: line) }
    }
}

private struct DevelopedPhotos {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("PrintAheadTests-\(UUID())")
    let processor: FilmProcessor
    let film: Film
    private let repository: FilmRepository
    private let source: Data

    init(of count: Int, camera: CameraPackage, stock: FilmStock? = nil) async throws {
        let fixtures = root.appendingPathComponent("Fixtures")
        _ = try await RenderFixtureGenerator.writeFixtures(outputDirectory: fixtures)
        source = try Data(contentsOf: fixtures.appendingPathComponent("synthetic-developed-photo.jpg"))
        repository = try FilmRepository(rootURL: root)
        film = try repository.createFilm(camera: camera, title: "Synthetic", filmStock: stock)
        for _ in 0..<count { try repository.savePhotoCapture(filmID: film.id, sourceData: source) }
        if camera.id != .instant1970s { try repository.completeEarly(filmID: film.id, confirmedCaptureCount: count) }
        processor = try FilmProcessor(root: root)
        try await processor.develop(filmID: film.id)
    }

    func expose() throws { try repository.savePhotoCapture(filmID: film.id, sourceData: source) }

    func exposedDisposable() throws -> UUID {
        let other = try repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Synthetic other")
        try repository.savePhotoCapture(filmID: other.id, sourceData: source)
        try repository.completeEarly(filmID: other.id, confirmedCaptureCount: 1)
        return other.id
    }

    func developedMovie() async throws -> UUID {
        let movie = try repository.createFilm(camera: CameraCatalog.super8HomeMovie, title: "Synthetic Movie",
                                              movieOrientation: .landscape)
        for clip in 1...2 {
            let recorded = try await RecordedSound.clip(seconds: 0.3, in: root.appendingPathComponent("Fixtures-\(clip)"))
            try repository.saveMovieClip(filmID: movie.id, sourceData: Data(contentsOf: recorded.url),
                                         durationSeconds: recorded.seconds, orientation: .landscape)
        }
        try repository.completeEarly(filmID: movie.id)
        try await processor.develop(filmID: movie.id)
        return movie.id
    }

    func remove() { try? FileManager.default.removeItem(at: root) }
}

private extension FilmProcessor {
    func holdTurn(began: AsyncStream<Void>.Continuation, until end: DispatchSemaphore) {
        began.yield()
        end.wait()
    }
}

/// Holds whoever reaches it until the test opens it.
private actor Gate {
    private var isReached = false, isOpen = false
    private var arrival: CheckedContinuation<Void, Never>?
    private var held: CheckedContinuation<Void, Never>?

    func reach() async {
        isReached = true
        arrival?.resume()
        arrival = nil
        if !isOpen { await withCheckedContinuation { held = $0 } }
    }

    func reached() async { if !isReached { await withCheckedContinuation { arrival = $0 } } }

    func open() {
        isOpen = true
        held?.resume()
        held = nil
    }
}

private struct GatedWriter: PhotoLibraryWriting {
    let gate: Gate
    func write(_ request: PhotoExportRequest) async throws -> PhotoExportReceipt {
        await gate.reach()
        return PhotoExportReceipt(localIdentifier: "synthetic-gated")
    }
}

private struct Allowed: PhotoLibraryAuthorizing {
    func authorizationStatus(for accessLevel: PhotoLibraryAccessLevel) -> PhotoLibraryAuthorizationStatus { .authorized }
    func requestAuthorization(for accessLevel: PhotoLibraryAccessLevel) async -> PhotoLibraryAuthorizationStatus { .authorized }
}
