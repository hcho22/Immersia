import FilmDomain
import FilmPersistence
import FilmRuntime
import Foundation
import NativeAdapters
import RenderCore
import RenderFixtures
import Synchronization
import XCTest

/// A print made ahead of the person who will likely want it next is the print `photo` makes, only where it may be seen,
/// and nothing waits behind it (Evidence/NativeApp/prints-in-hand-140.md).
final class PrintAheadTests: XCTestCase {
    func testAPrintMadeAheadIsByteForByteTheOnePhotoMakes() async throws {
        try XCTSkipUnless(NativePhotoRenderer.readsFilmTables, "Core Image cannot run the tetrahedral reader here")
        let masks = [LocalMask(kind: .dodge, points: [MaskPoint(x: 0.2, y: 0.3), MaskPoint(x: 0.4, y: 0.5)],
                               exposureStops: 0.5),
                     LocalMask(kind: .burn, points: [MaskPoint(x: 0.7, y: 0.6)], exposureStops: 0.5)]
        let edits: [(CameraPackage, FilmStock?, DarkroomRecipe)] = [
            (CameraCatalog.disposable1990s, nil, DarkroomRecipe(printExposureStops: 0.5, vignetteStops: 1, dodgeBurnMasks: masks)),
            (CameraCatalog.mediumFormat6x6, .color, DarkroomRecipe(crop: Crop(x: 0.1, y: 0.1, width: 0.5, height: 0.5),
                                                                   straighteningDegrees: 2.5, dodgeBurnMasks: masks)),
            (CameraCatalog.mediumFormat6x6, .blackAndWhite, DarkroomRecipe(contrastGrade: 4, dodgeBurnMasks: masks,
                                                                           chemicalToning: ChemicalToning(chemistry: .selenium, amount: 0.5))),
            (CameraCatalog.instant1970s, nil, DarkroomRecipe(printExposureStops: -0.5, rotationQuarterTurns: 1))
        ]
        for (camera, stock, edit) in edits {
            let developed = try await DevelopedPhotos(of: 2, camera: camera, stock: stock)
            defer { developed.remove() }
            let (processor, id) = (developed.processor, developed.film.id)
            let saved = try await processor.saveRecipe(filmID: id, sequence: 2, recipe: edit)
            let unedited = try await processor.photoAhead(filmID: id, sequence: 1)
            let edited = try await processor.photoAhead(filmID: id, sequence: 2)
            let shown = try await processor.photo(filmID: id, sequence: 1)
            XCTAssertEqual(unedited, shown, camera.displayName)
            XCTAssertEqual(edited, saved, camera.displayName)
            XCTAssertNotEqual(edited, unedited, camera.displayName)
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

    func testNoPrintIsMadeAheadWhileADevelopmentOrAnExportRuns() async throws {
        let development = Gate()
        let developed = try await DevelopedPhotos(of: 1, camera: CameraCatalog.instant1970s) { _, stage in
            if stage == .afterRendering(sequence: 2) { await development.reach() }
        }
        defer { developed.remove() }
        let (processor, id) = (developed.processor, developed.film.id)
        try developed.expose()
        let developing = Task { try await processor.develop(filmID: id) }
        await development.reached()
        let besideDevelopment = try await processor.photoAhead(filmID: id, sequence: 1)
        XCTAssertNil(besideDevelopment)
        await development.open()
        try await developing.value

        let export = Gate()
        let exporting = Task {
            try await processor.export(filmID: id, sequences: [1], originals: false,
                                       coordinator: PhotoExportCoordinator(authorizer: Allowed(), writer: GatedWriter(gate: export)))
        }
        await export.reached()
        let besideExport = try await processor.photoAhead(filmID: id, sequence: 1)
        XCTAssertNil(besideExport)
        await export.open()
        try await exporting.value
        let afterwards = try await processor.photoAhead(filmID: id, sequence: 1)
        XCTAssertNotNil(afterwards)
    }

    /// The Darkroom, an export, a Development and the print a person swipes to each take their turn on the processor.
    func testAPersonsPrintsDoNotWaitForAPrintMadeAhead() async throws {
        let developed = try await DevelopedPhotos(of: 2, camera: CameraCatalog.disposable1990s)
        defer { developed.remove() }
        let (processor, id) = (developed.processor, developed.film.id)
        let stroke = (0..<200).map { MaskPoint(x: 0.2 + Double($0 % 20) * 0.03, y: 0.2 + Double($0 / 20) * 0.05) }
        _ = try await processor.saveRecipe(filmID: id, sequence: 2, recipe: DarkroomRecipe(
            printExposureStops: 0.5, dodgeBurnMasks: [LocalMask(kind: .dodge, points: stroke, exposureStops: 0.5)]))
        let isMade = Mutex(false)
        let ahead = Task {
            let print = try await processor.photoAhead(filmID: id, sequence: 2)
            isMade.withLock { $0 = true }
            return print
        }
        var shown = 0
        while !isMade.withLock({ $0 }) {
            _ = try await processor.photo(filmID: id, sequence: 1)
            shown += 1
        }
        let print = try await ahead.value
        XCTAssertNotNil(print)
        XCTAssertGreaterThan(shown, 5, "Prints asked for while one is made ahead wait for it")
    }

    func testAPrintNobodyWantsAheadAnyMoreIsNotMade() async throws {
        let developed = try await DevelopedPhotos(of: 1, camera: CameraCatalog.instant1970s)
        defer { developed.remove() }
        let (processor, id) = (developed.processor, developed.film.id)
        let left = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await processor.photoAhead(filmID: id, sequence: 1)
        }
        do { _ = try await left.value; XCTFail("A print nobody wants was made") }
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

    init(of count: Int, camera: CameraPackage, stock: FilmStock? = nil, observer: DevelopmentObserver? = nil) async throws {
        let fixtures = root.appendingPathComponent("Fixtures")
        _ = try await RenderFixtureGenerator.writeFixtures(outputDirectory: fixtures)
        source = try Data(contentsOf: fixtures.appendingPathComponent("synthetic-developed-photo.jpg"))
        repository = try FilmRepository(rootURL: root)
        film = try repository.createFilm(camera: camera, title: "Synthetic", filmStock: stock)
        for _ in 0..<count { try repository.savePhotoCapture(filmID: film.id, sourceData: source) }
        if camera.id != .instant1970s { try repository.completeEarly(filmID: film.id, confirmedCaptureCount: count) }
        processor = try FilmProcessor(root: root, developmentObserver: observer)
        try await processor.develop(filmID: film.id)
    }

    func expose() throws { try repository.savePhotoCapture(filmID: film.id, sourceData: source) }

    func remove() { try? FileManager.default.removeItem(at: root) }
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
