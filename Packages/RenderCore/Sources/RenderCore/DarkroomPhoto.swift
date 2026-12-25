import CoreImage
import FilmDomain
import Foundation
import ImageIO

/// A print's picture for the screen, made without the print.
public struct PrintPreview: Sendable {
    public let image: CGImage
    /// The size in pixels of the print the same recipe makes.
    public let printSize: CGSize
}

/// A developed photo as an open Darkroom keeps it: decoded once, and drawn on again for each edit. Its previews are for
/// the screen alone; every print that is kept, saved to Photos or looked at closely is `NativePhotoRenderer.print`'s.
public struct DarkroomPhoto: Sendable {
    private let master: URL
    /// The master's size in pixels, which a recipe's crop and strokes are laid out on whatever size it is decoded to.
    private let size: CGSize
    private var decoded: CGImage?

    public init(master: URL) throws {
        guard let size = CIImage(contentsOf: master, options: [.applyOrientationProperty: true])?.extent.size else {
            throw NativeRenderError.unreadableSource
        }
        self.master = master
        self.size = size
    }

    /// The print `recipe` makes, at most `maximumPixels` on its longer side.
    ///
    /// The photo is decoded to the size the picture shows it at, and again only once a crop or a straightening changes
    /// that size: kept larger it would take several times the memory at every edit, and its grain would come out coarser
    /// than the print's own screen picture shows it.
    public mutating func preview(_ recipe: DarkroomRecipe, camera: CameraPackage, process: PhotoPrintProcess,
                                 maximumPixels: Int) throws -> PrintPreview {
        guard camera.medium == .photo else { throw NativeRenderError.wrongMedium }
        try NativePhotoRenderer.validate(recipe, camera: camera, process: process)
        if camera.id == .instant1970s, size != CGSize(width: InstantPrintCard.width, height: InstantPrintCard.height) {
            throw NativeRenderError.instantMasterWithoutCard
        }
        let whole = CGRect(origin: .zero, size: size)
        let printSize = try NativePhotoRenderer.preview(CIImage(color: .clear).cropped(to: whole), recipe: recipe,
                                                        camera: camera).extent.size
        let fit = min(1, Double(maximumPixels) / max(printSize.width, printSize.height))
        let photo = try decode(maximumPixels: Int((max(size.width, size.height) * fit).rounded()))
        if recipe == .original { return PrintPreview(image: photo, printSize: printSize) }

        let laidOut = CIImage(cgImage: photo)
            .transformed(by: CGAffineTransform(scaleX: size.width / Double(photo.width), y: size.height / Double(photo.height)))
            .clampedToExtent().cropped(to: whole)
        let shown = CGRect(x: 0, y: 0, width: max(1, (printSize.width * fit).rounded()),
                           height: max(1, (printSize.height * fit).rounded()))
        let print = try NativePhotoRenderer.preview(laidOut, recipe: recipe, camera: camera)
            .transformed(by: CGAffineTransform(scaleX: shown.width / printSize.width, y: shown.height / printSize.height))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let image = NativePhotoRenderer.sharedContext.createCGImage(print, from: shown, format: .RGBA8, colorSpace: space)
        else { throw NativeRenderError.renderFailed }
        return PrintPreview(image: image, printSize: printSize)
    }

    /// Lets go of the decoded photo, which the next preview decodes again.
    public mutating func letGo() { decoded = nil }

    private mutating func decode(maximumPixels: Int) throws -> CGImage {
        if let decoded, max(decoded.width, decoded.height) == maximumPixels { return decoded }
        // Let go first: two sizes of it are never in memory at once.
        decoded = nil
        guard let source = CGImageSourceCreateWithURL(master as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maximumPixels
              ] as CFDictionary) else { throw NativeRenderError.unreadableSource }
        decoded = image
        return image
    }
}

extension NativePhotoRenderer {
    /// The recipe's edits on a photo laid out at its master's size, as `print` makes them but for the straightening,
    /// which a preview leaves in the one Core Image graph it is drawn with.
    fileprivate static func preview(_ master: CIImage, recipe: DarkroomRecipe, camera: CameraPackage) throws -> CIImage {
        guard camera.id == .instant1970s else {
            return try adjust(master, recipe: recipe, camera: camera, straighten: turn)
        }
        let print = InstantPrintCard.mount(
            try adjust(InstantPrintCard.picture(of: master), recipe: recipe, camera: camera))
        return rotateQuarterTurns(print, turns: recipe.rotationQuarterTurns ?? 0)
    }

    private static func turn(_ image: CIImage, degrees: Double) -> CIImage {
        let size = StraighteningGeometry.croppedSize(width: image.extent.width, height: image.extent.height,
                                                     degrees: degrees)
        return image.transformed(by: CGAffineTransform(translationX: CGFloat(size.width) / 2, y: CGFloat(size.height) / 2)
            .rotated(by: degrees * .pi / 180)
            .translatedBy(x: -image.extent.width / 2, y: -image.extent.height / 2))
            .cropped(to: CGRect(x: 0, y: 0, width: size.width, height: size.height))
    }
}
