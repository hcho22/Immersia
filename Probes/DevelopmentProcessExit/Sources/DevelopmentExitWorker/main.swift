@preconcurrency import AVFoundation
import Darwin
import DevelopmentExitEvidence
import FilmDomain
import FilmPersistence
import FilmRuntime
import Foundation
import ObjectiveC

@main struct DevelopmentExitWorker {
    static func main() async throws {
        let args = CommandLine.arguments
        guard args.count == 6, let id = UUID(uuidString: args[2]), let sequence = Int(args[4]) else { _exit(64) }
        let directory = URL(fileURLWithPath: args[1], isDirectory: true)
        let root = directory.appendingPathComponent("App")
        if args[5] == "discard" {
            guard let exit = DiscardExit(rawValue: args[3]) else { _exit(64) }
            try await discard(root: root, filmID: id, sequence: sequence, exit: exit)
            _exit(82)
        }
        guard let boundary = ExitBoundary(rawValue: args[3]), ["develop", "discardFirst"].contains(args[5]) else { _exit(64) }
        let film = try FilmRepository(rootURL: root).film(id: id)
        let target = boundary.stage(camera: film.camera.id, sequence: sequence)
        let processor = try FilmProcessor(root: root, developmentObserver: { observedID, stage in
            guard observedID == id, stage == target else { return }
            let snapshot = try await DevelopmentExitSnapshot.read(root: root, filmID: id)
            try snapshot.persist(to: directory.appendingPathComponent("at-exit.json"))
            _exit(81)
        })
        if args[5] == "discardFirst" { try await processor.discard(filmID: id, sequence: 1)?.value }
        else { try await processor.develop(filmID: id) }
        // A missed observer boundary is a failed experiment, not successful recovery.
        _exit(82)
    }

    /// Discards `sequence`, then the clip after it where `exit` lies in the second discard, and ends the process there.
    private static func discard(root: URL, filmID: UUID, sequence: Int, exit: DiscardExit) async throws {
        let movie = root.appendingPathComponent("Work").path
        switch exit {
        case .beforeItsFilesGo: exitAtTheFirstRemoval(under: root.appendingPathComponent("Media").path)
        case .asTheMovieIsWritten:
            Thread.detachNewThread {
                while true {
                    let files = (try? FileManager.default.subpathsOfDirectory(atPath: movie)) ?? []
                    if files.contains(where: { $0.hasSuffix(".mov") }) { _exit(81) }
                }
            }
        case .beforeTheMovieIsRecorded: exitAtTheFirstRead(of: "assembled.mov")
        case .asTheNextStopsTheRebuild, .beforeTheNextsFilesGo: break
        }
        let next = [.asTheNextStopsTheRebuild, .beforeTheNextsFilesGo].contains(exit)
        let (begun, rebuildBegan) = AsyncStream.makeStream(of: Void.self)
        let processor = try FilmProcessor(root: root, developmentObserver: { _, stage in
            guard next, stage == .afterAssignments else { return }
            rebuildBegan.yield()
            do { try await Task.sleep(for: .seconds(60)) }
            catch { if exit == .asTheNextStopsTheRebuild { _exit(81) } }
        })
        let rebuild = try await processor.discard(filmID: filmID, sequence: sequence)
        if next {
            for await _ in begun { break }
            if exit == .beforeTheNextsFilesGo { exitAtTheFirstRemoval(under: root.appendingPathComponent("Media").path) }
            try await processor.discard(filmID: filmID, sequence: sequence + 1)?.value
        } else { try await rebuild?.value }
    }

    /// Foundation's removal of a file and AVFoundation's first read of one have no interface to stop at, so their
    /// Objective-C methods are wrapped for the life of this process.
    private static func exitAtTheFirstRemoval(under folder: String) {
        let selector = #selector(FileManager.removeItem(at:))
        let method = class_getInstanceMethod(FileManager.self, selector)!
        typealias Original = @convention(c) (FileManager, Selector, NSURL, AutoreleasingUnsafeMutablePointer<NSError?>?) -> Bool
        let original = unsafeBitCast(method_getImplementation(method), to: Original.self)
        let wrapped: @convention(block) (FileManager, NSURL, AutoreleasingUnsafeMutablePointer<NSError?>?) -> Bool = { manager, url, error in
            if url.path?.hasPrefix(folder) == true { _exit(81) }
            return original(manager, selector, url, error)
        }
        method_setImplementation(method, imp_implementationWithBlock(wrapped))
    }

    private static func exitAtTheFirstRead(of name: String) {
        let selector = #selector(AVAssetReader.startReading)
        let method = class_getInstanceMethod(AVAssetReader.self, selector)!
        typealias Original = @convention(c) (AVAssetReader, Selector) -> Bool
        let original = unsafeBitCast(method_getImplementation(method), to: Original.self)
        let wrapped: @convention(block) (AVAssetReader) -> Bool = { reader in
            if (reader.asset as? AVURLAsset)?.url.lastPathComponent == name { _exit(81) }
            return original(reader, selector)
        }
        method_setImplementation(method, imp_implementationWithBlock(wrapped))
    }
}
