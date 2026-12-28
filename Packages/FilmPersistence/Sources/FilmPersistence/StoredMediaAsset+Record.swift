import Foundation

extension StoredMediaAsset {
    /// Whether `file`, the stored file or a copy of it, holds the very bytes this asset's record names.
    ///
    /// For a revealed master or Developed Clip and for a Developed Movie that also proves the file decodes whole: nothing is
    /// revealed before a whole decode of bytes with the recorded hash (`finishVerifiedDevelopment`), and no Movie recorded
    /// before such a decode or the proof that it holds the frames of clips decoded so (`writeAssembledMovie`,
    /// `VerifiedMedia.assembledMovie`). It proves no such thing for an original.
    public func matchesRecord(_ file: URL) throws -> Bool {
        try Checksum.sha256Hex(contentsOf: file) == record.sha256
    }

    /// The same of bytes already read, for a caller that hands on what it read and not the file.
    public func matchesRecord(_ bytes: Data) -> Bool {
        Checksum.sha256Hex(bytes) == record.sha256
    }
}
