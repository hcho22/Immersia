import CoreGraphics
import FilmDomain
import Foundation
import ImageIO
import RenderCore
import XCTest

/// The Darkroom shows each edit without making the print: it draws the edit on the developed photo it keeps decoded.
/// The intents are those of Evidence/NativeApp/darkroom-preview-127.md. The picture on the Darkroom's screen may differ
/// from the finished print only by what cannot be seen, whatever the edit, the Camera and the Film Stock, and an edit
/// decodes nothing.
///
/// The photo is the app's own introduction photograph (CC0), developed by each Camera, so the prints have real tones and
/// each Camera's own grain.
final class DarkroomPhotoTests: XCTestCase {
    private static let shownPixels = 600
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("DarkroomPhotoTests-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
    }

    func testTheDisposablesPreviewsLookLikeItsPrints() throws {
        try assertPreviewsLookLikePrints(CameraCatalog.disposable1990s, edits: Self.colorEdits + Self.crops)
    }

    /// The Instant's edits reach its picture and leave its white card white, and a quarter turn takes the whole card. Its
    /// master is as large whatever photograph it is made from, so it is shown at the app's own size: at less, the one
    /// line of pixels where the picture meets the card outweighs all an edit changes.
    func testTheInstantsPreviewsLookLikeItsPrints() throws {
        try assertPreviewsLookLikePrints(CameraCatalog.instant1970s, edits: Self.colorEdits, shownPixels: 1_600)
    }

    func testTheColorSixBySixsPreviewsLookLikeItsPrints() throws {
        try requireTetrahedralReader()
        try assertPreviewsLookLikePrints(CameraCatalog.mediumFormat6x6, stock: .color, edits: Self.colorEdits + Self.squareCrops)
    }

    func testTheBlackAndWhiteSixBySixsPreviewsLookLikeItsPrints() throws {
        try assertPreviewsLookLikePrints(CameraCatalog.mediumFormat6x6, stock: .blackAndWhite,
                                         edits: Self.toneEdits + Self.toning + Self.squareCrops)
    }

    /// An edit reads and decodes nothing, on a straightened print either: ten of them show with the master's file gone.
    func testEditsShowWithoutReadingTheMasterAgain() throws {
        let camera = CameraCatalog.disposable1990s
        for degrees in [nil, 3.0] {
            let master = try developed(camera, stock: nil)
            var photo = try DarkroomPhoto(master: master)
            _ = try photo.preview(DarkroomRecipe(straighteningDegrees: degrees), camera: camera, process: .color,
                                  maximumPixels: Self.shownPixels)
            try FileManager.default.removeItem(at: master)
            for step in 1...10 {
                XCTAssertNoThrow(try photo.preview(DarkroomRecipe(printExposureStops: Double(step) / 10, straighteningDegrees: degrees),
                                                   camera: camera, process: .color, maximumPixels: Self.shownPixels),
                                 "Edit \(step), straightened by \(degrees ?? 0)")
            }
            XCTAssertThrowsError(try photo.preview(Self.tightCrop, camera: camera, process: .color,
                                                   maximumPixels: Self.shownPixels),
                                 "A tight crop shows more of the master than is decoded, so it has to read it")
        }
    }

    /// A preview refuses what the print refuses: a recipe outside the Darkroom's limits (DEC-11), and an Instant master
    /// that is not its card.
    func testAPreviewRefusesWhatThePrintRefuses() throws {
        let disposable = CameraCatalog.disposable1990s, instant = CameraCatalog.instant1970s
        let master = try developed(disposable, stock: nil)
        var photo = try DarkroomPhoto(master: master)
        let refused: [(DarkroomRecipe, CameraPackage, PhotoPrintProcess, NativeRenderError)] = [
            (DarkroomRecipe(printExposureStops: 3.1), disposable, .color, .invalidRecipe),
            (DarkroomRecipe(chemicalToning: ChemicalToning(chemistry: .sepia, amount: 0.5)), disposable, .color, .invalidRecipe),
            (DarkroomRecipe(straighteningDegrees: 1), instant, .color, .invalidRecipe),
            (.original, instant, .color, .instantMasterWithoutCard),
            (.original, CameraCatalog.super8HomeMovie, .color, .wrongMedium)
        ]
        for (recipe, camera, process, error) in refused {
            XCTAssertThrowsError(try photo.preview(recipe, camera: camera, process: process, maximumPixels: Self.shownPixels)) {
                XCTAssertEqual($0 as? NativeRenderError, error, "\(recipe)")
            }
        }
    }

    // MARK: Helpers

    private static let toneEdits: [(String, DarkroomRecipe)] = [
        ("the original", .original),
        ("exposure up", DarkroomRecipe(printExposureStops: 1.5)),
        ("exposure down", DarkroomRecipe(printExposureStops: -3)),
        ("contrast", DarkroomRecipe(contrastGrade: 5)),
        ("vignette", DarkroomRecipe(vignetteStops: 2)),
        ("a quarter turn", DarkroomRecipe(rotationQuarterTurns: 1)),
        ("three quarter turns", DarkroomRecipe(printExposureStops: 0.5, rotationQuarterTurns: 3, vignetteStops: -1)),
        ("strokes saved by an earlier build", DarkroomRecipe(dodgeBurnMasks: [
            LocalMask(kind: .dodge, points: [MaskPoint(x: 0.2, y: 0.3), MaskPoint(x: 0.25, y: 0.35)], exposureStops: 2),
            LocalMask(kind: .dodge, points: [MaskPoint(x: 0.22, y: 0.32)], exposureStops: 2),
            LocalMask(kind: .burn, points: [MaskPoint(x: 0.7, y: 0.6)], exposureStops: 3)
        ]))
    ]
    private static let colorEdits = toneEdits + [
        ("filtration", DarkroomRecipe(colorFiltration: ColorFiltration(cyan: 30, magenta: -30, yellow: 30))),
        ("saturation", DarkroomRecipe(saturation: 50))
    ]
    private static let toning: [(String, DarkroomRecipe)] = ChemicalToning.Chemistry.allCases.map {
        ("\($0)", DarkroomRecipe(vignetteStops: 1, chemicalToning: ChemicalToning(chemistry: $0, amount: 1)))
    }
    private static let crops: [(String, DarkroomRecipe)] = [
        ("a crop", DarkroomRecipe(crop: Crop(x: 0.13, y: 0.21, width: 0.71, height: 0.52))),
        ("a tight crop", tightCrop),
        ("straightening", DarkroomRecipe(straighteningDegrees: 3)),
        ("straightening to the end", DarkroomRecipe(straighteningDegrees: -45)),
        ("every edit", DarkroomRecipe(printExposureStops: 0.4, contrastGrade: 3,
                                      crop: Crop(x: 0.1, y: 0.15, width: 0.8, height: 0.7), rotationQuarterTurns: 1,
                                      straighteningDegrees: 2.4, vignetteStops: -0.5))
    ]
    private static let squareCrops: [(String, DarkroomRecipe)] = [
        ("a crop", DarkroomRecipe(crop: Crop(x: 0.13, y: 0.21, width: 0.61, height: 0.61))),
        ("a tight crop", tightCrop),
        ("straightening", DarkroomRecipe(rotationQuarterTurns: 1, straighteningDegrees: 7.3, vignetteStops: 1))
    ]

    private static let tightCrop = DarkroomRecipe(crop: Crop(x: 0.3, y: 0.3, width: 0.25, height: 0.25))

    private func assertPreviewsLookLikePrints(_ camera: CameraPackage, stock: FilmStock? = nil,
                                              edits: [(String, DarkroomRecipe)], shownPixels: Int = shownPixels) throws {
        let url = try developed(camera, stock: stock)
        let master = try Data(contentsOf: url)
        let process = PhotoPrintProcess(filmStock: stock)
        var photo = try DarkroomPhoto(master: url)
        for (name, recipe) in edits {
            let print = try NativePhotoRenderer.print(master: master, recipe: recipe, camera: camera, process: process)
            let preview = try photo.preview(recipe, camera: camera, process: process, maximumPixels: shownPixels)
            let size = try DecodedPixels(print)
            XCTAssertEqual(preview.printSize, CGSize(width: size.width, height: size.height), "\(name): the print's size")
            let expected = try screenPicture(print, shownPixels: shownPixels), shown = try DecodedPixels(preview.image)
            XCTAssertEqual([shown.width, shown.height], [expected.width, expected.height], name)
            guard shown.width == expected.width, shown.height == expected.height else { continue }
            let farthest = zip(shown.blockMeans(grid: Self.grid), expected.blockMeans(grid: Self.grid)).map { abs($0 - $1) }.max()
            XCTAssertLessThanOrEqual(try XCTUnwrap(farthest), Self.levels, "\(name): the tone and color of its farthest part")
        }
    }

    /// How far apart the preview and the print may be in any of 10 by 10 parts, of 255 levels. The parts are large enough
    /// that the grain, and the color noise the print's own JPEG adds, average out, and tone, color and place do not.
    private static let grid = 10
    private static let levels = 5

    /// The print as the photo view shows it: decoded no larger than the screen needs.
    private func screenPicture(_ print: Data, shownPixels: Int) throws -> DecodedPixels {
        let source = try XCTUnwrap(CGImageSourceCreateWithData(print as CFData, nil))
        return try DecodedPixels(XCTUnwrap(CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: shownPixels
        ] as CFDictionary)))
    }

    private func developed(_ camera: CameraPackage, stock: FilmStock?) throws -> URL {
        let photograph = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../../../App/Immersia/Sources/Resources/Introduction/introduction-scene.jpg")
        let master = folder.appendingPathComponent("\(UUID()).jpg")
        try NativePhotoRenderer.develop(source: photograph, camera: camera, seed: 7, filmStock: stock).write(to: master)
        return master
    }
}
