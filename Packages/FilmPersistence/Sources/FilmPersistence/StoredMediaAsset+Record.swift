import Foundation

extension StoredMediaAsset {
    /// Whether `file`, the stored file or a copy of it, holds the very bytes this asset's record names.
    ///
    /// For a revealed master or a Developed Movie that also proves the file decodes whole: nothing is revealed, and no
    /// Movie recorded, before a whole decode of bytes with the recorded hash (`finishVerifiedDevelopment`,
    /// `writeAssembledMovie`). It proves no such thing for an original.
    public func matchesRecord(_ file: URL) throws -> Bool {
        try Checksum.sha256Hex(contentsOf: file) == record.sha256
    }
}
