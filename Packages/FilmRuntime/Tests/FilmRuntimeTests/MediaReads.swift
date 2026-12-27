import AVFoundation
import Foundation
import ObjectiveC
import Synchronization

/// Counts, by file name, the reads AVFoundation starts to decode a file and the times a file is opened to be hashed. A
/// read of a file's frames as they are stored decodes nothing and is not counted; `atStoredRead` runs for it.
/// Neither has an interface of its own, so the two Objective-C methods every such read goes through are wrapped, for the
/// life of the test process.
enum MediaReads {
    struct Counts: Equatable {
        var decodes: [String: Int] = [:]
        var opens: [String: Int] = [:]
    }

    private struct State {
        var counts = Counts()
        var atDecode: (@Sendable (Int) -> Void)?
        var storedReads = 0
        var atStoredRead: (@Sendable (Int) -> Void)?
    }

    private static let state = Mutex(State())

    /// The reads `operation` made. `atDecode` runs on the reading task as each decode starts, with its number from 1.
    static func during(atDecode: (@Sendable (Int) -> Void)? = nil, _ operation: () async throws -> Void) async rethrows -> Counts {
        reset(atDecode: atDecode)
        try await operation()
        return counts
    }

    static func reset(atDecode: (@Sendable (Int) -> Void)? = nil, atStoredRead: (@Sendable (Int) -> Void)? = nil) {
        installed
        state.withLock { $0 = State(atDecode: atDecode, atStoredRead: atStoredRead) }
    }

    static var counts: Counts { state.withLock { $0.counts } }

    private static let installed: Void = {
        wrapStartReading()
        wrapOpenForReading()
    }()

    private static func wrapStartReading() {
        let selector = #selector(AVAssetReader.startReading)
        let method = class_getInstanceMethod(AVAssetReader.self, selector)!
        typealias Original = @convention(c) (AVAssetReader, Selector) -> Bool
        let original = unsafeBitCast(method_getImplementation(method), to: Original.self)
        let counted: @convention(block) (AVAssetReader) -> Bool = { reader in
            if let file = (reader.asset as? AVURLAsset)?.url.lastPathComponent {
                let isStoredRead = reader.outputs.allSatisfy { ($0 as? AVAssetReaderTrackOutput)?.outputSettings == nil }
                let (atRead, number) = state.withLock {
                    guard !isStoredRead else {
                        $0.storedReads += 1
                        return ($0.atStoredRead, $0.storedReads)
                    }
                    $0.counts.decodes[file, default: 0] += 1
                    return ($0.atDecode, $0.counts.decodes.values.reduce(0, +))
                }
                atRead?(number)
            }
            return original(reader, selector)
        }
        method_setImplementation(method, imp_implementationWithBlock(counted))
    }

    private static func wrapOpenForReading() {
        let selector = NSSelectorFromString("fileHandleForReadingFromURL:error:")
        let method = class_getClassMethod(FileHandle.self, selector)!
        typealias Original = @convention(c) (AnyClass, Selector, NSURL, UnsafeMutableRawPointer?) -> FileHandle?
        let original = unsafeBitCast(method_getImplementation(method), to: Original.self)
        let counted: @convention(block) (AnyClass, NSURL, UnsafeMutableRawPointer?) -> FileHandle? = { type, url, error in
            if let file = url.lastPathComponent { state.withLock { $0.counts.opens[file, default: 0] += 1 } }
            return original(type, selector, url, error)
        }
        method_setImplementation(method, imp_implementationWithBlock(counted))
    }
}
