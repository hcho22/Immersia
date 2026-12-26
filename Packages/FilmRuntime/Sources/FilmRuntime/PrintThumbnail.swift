import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A print's thumbnail and the file it is kept in. A change here needs a new `FilmRepository.thumbnailEdition`.
enum PrintThumbnail {
    /// The longest side in pixels.
    static let maximumPixels = 600

    static func make(of picture: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(picture as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumPixels
        ] as CFDictionary)
    }

    /// JPEG at quality 1, the only quality at which ImageIO keeps colors at the picture's own resolution: halved, they
    /// change the grain enough to see. HEIC halves them too.
    static func encode(_ thumbnail: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, thumbnail, [kCGImageDestinationLossyCompressionQuality: 1] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    /// The kept thumbnail, or nil where there is none or its file is not whole: a JPEG file ends in its end marker, and
    /// ImageIO makes a thumbnail of one cut short without saying so. Read as a thumbnail because ImageIO decodes those side
    /// by side, and whole pictures one after another.
    static func read(_ file: URL) -> CGImage? {
        guard let data = try? Data(contentsOf: file), data.suffix(2).elementsEqual([0xFF, 0xD9]) else { return nil }
        return make(of: data)
    }
}
