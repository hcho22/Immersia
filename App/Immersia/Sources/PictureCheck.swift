import CoreGraphics
import CoreML
import CoreVideo
import Foundation
import ImageIO
import RenderCore

/// Scores one picture from 0 to 1: the higher, the more likely it shows nudity or sex.
protocol PictureScoring {
    func score(_ picture: CGImage) throws -> Double
}

/// The check every Group Film picture passes on the iPhone that took it, after it develops and before it can wait to be
/// sent (v2 PRD section 11.4, ADR 0041). It looks for nudity and sex alone. Its score never leaves this file: nothing
/// stores, logs or sends it, and only whether a picture is held back is kept, on this iPhone.
enum PictureCheck {
    /// Kept with each picture that passed, in the upload queue. Any change to the model, the cutoff or what is scored has
    /// to change it: pictures still waiting are then checked again before they are sent.
    static let version = "open_nsfw 8-bit, 0.5"

    /// The captain's choice of 2026-12-31, out of 0.7, 0.5 and 0.2: a picture is held where the model leans to nudity.
    static let cutoff = 0.5

    enum Failure: Error { case noModel, unreadablePicture, noScore }

    /// Whether a picture is held back: the average of its original's score and its developed picture's reaches the cutoff.
    /// Each can hide from the model what the other shows, the original by being dim and the developed one by its look.
    /// - Parameter onCard: the developed picture is an Instant print, whose white card is left out.
    static func holds(original: URL, developed: Data, onCard: Bool, by scorer: any PictureScoring) throws -> Bool {
        guard let original = CGImageSourceCreateWithURL(original as CFURL, nil).flatMap(small),
              var print = CGImageSourceCreateWithData(developed as CFData, nil).flatMap(small) else { throw Failure.unreadablePicture }
        if onCard {
            let card = InstantPrintCard.pictureFractions, width = Double(print.width), height = Double(print.height)
            guard let picture = print.cropping(to: CGRect(x: card.minX * width, y: card.minY * height,
                                                          width: card.width * width, height: card.height * height))
            else { throw Failure.unreadablePicture }
            print = picture
        }
        let scores = [try scorer.score(original), try scorer.score(print)]
        // A score that is no number is below every cutoff, and would let the picture through.
        guard scores.allSatisfy((0...1).contains) else { throw Failure.noScore }
        return scores.reduce(0, +) / 2 >= cutoff
    }

    /// The picture upright at twice the model's own size, so a 48-megapixel original is never held whole in memory.
    static func small(_ source: CGImageSource) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: OpenNSFW.side * 2,
        ] as CFDictionary)
    }

    /// Yahoo's notice, which the app and the App Clip have to carry with the model (BSD 2-Clause).
    static let license: String = Bundle.main.url(forResource: "LICENSE-open_nsfw", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
}

/// The check for one pass of Development. The model takes about 14 MB, so it is loaded with the pass's first picture and
/// goes with the pass. An actor, so that loading and scoring stay off the main thread and go one picture at a time.
actor PictureChecker {
    private let makeScorer: @Sendable () throws -> any PictureScoring
    private var scorer: (any PictureScoring)?

    init(_ makeScorer: @escaping @Sendable () throws -> any PictureScoring) { self.makeScorer = makeScorer }

    func holds(original: URL, developed: Data, onCard: Bool) throws -> Bool {
        let scorer = try self.scorer ?? makeScorer()
        self.scorer = scorer
        return try autoreleasepool { try PictureCheck.holds(original: original, developed: developed, onCard: onCard, by: scorer) }
    }
}

/// Yahoo's OpenNSFW model as Core ML (`Probes/PictureCheck/README.md` says how it was made and what it scores).
struct OpenNSFW: PictureScoring {
    static let side = 256
    private let model: MLModel

    init() throws {
        guard let url = Bundle.main.url(forResource: "PictureCheck", withExtension: "mlmodelc") else { throw PictureCheck.Failure.noModel }
        let configuration = MLModelConfiguration()
        // Its scores were measured on the processor alone, and the graphics processor is busy developing.
        configuration.computeUnits = .cpuOnly
        model = try MLModel(contentsOf: url, configuration: configuration)
    }

    /// The whole picture is squashed into the model's square, never cropped: nothing at its edges may go unseen.
    func score(_ picture: CGImage) throws -> Double {
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, Self.side, Self.side, kCVPixelFormatType_32BGRA,
                            [kCVPixelBufferCGBitmapContextCompatibilityKey: true] as CFDictionary, &buffer)
        guard let buffer, let sRGB = CGColorSpace(name: CGColorSpace.sRGB) else { throw PictureCheck.Failure.unreadablePicture }
        CVPixelBufferLockBaseAddress(buffer, [])
        let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: Self.side, height: Self.side, bitsPerComponent: 8,
                                bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: sRGB,
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        context?.interpolationQuality = .high
        context?.draw(picture, in: CGRect(x: 0, y: 0, width: Self.side, height: Self.side))
        CVPixelBufferUnlockBaseAddress(buffer, [])
        guard context != nil else { throw PictureCheck.Failure.unreadablePicture }
        let output = try model.prediction(from: MLDictionaryFeatureProvider(dictionary: ["image": buffer]))
        guard let score = output.featureValue(for: "score")?.multiArrayValue, score.count == 1 else { throw PictureCheck.Failure.noScore }
        return score[0].doubleValue
    }
}
