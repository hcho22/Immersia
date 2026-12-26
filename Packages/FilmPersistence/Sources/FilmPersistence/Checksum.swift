import CryptoKit
import Foundation

public enum Checksum {
    public static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    public static func sha256Hex(contentsOf url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = SHA256()
        // `FileHandle` autoreleases each chunk, so without a pool for each the whole file stays in memory to the end.
        while try autoreleasepool(invoking: {
            guard let chunk = try handle.read(upToCount: 1_048_576), !chunk.isEmpty else { return false }
            hash.update(data: chunk)
            return true
        }) {}
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
