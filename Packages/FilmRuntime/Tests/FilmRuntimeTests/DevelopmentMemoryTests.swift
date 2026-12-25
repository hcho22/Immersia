import FilmDomain
import FilmPersistence
import FilmRuntime
import Foundation
import RenderFixtures
import XCTest

/// Developing a full Disposable Roll once held about 55 MB more after every photo, 1.2 GB at the last one, because
/// nothing released what Core Image and ImageIO had set aside to release later. An iPhone closes an app that holds too
/// much. The bug and the figures are in Evidence/NativeApp/development-memory-113.md.
final class DevelopmentMemoryTests: XCTestCase {
    func testDevelopingARollKeepsNoPhotoInMemoryAfterItIsSaved() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("DevelopmentMemoryTests-\(UUID())")
        let fixtures = root.deletingLastPathComponent().appendingPathComponent("\(root.lastPathComponent)-Fixtures")
        defer { for url in [root, fixtures] { try? FileManager.default.removeItem(at: url) } }
        // The size an iPhone's 12-megapixel camera saves.
        var settings = RenderFixtureSettings.defaultExperimental
        settings.photoWidth = 4032; settings.photoHeight = 3024
        settings.movieWidth = 160; settings.movieHeight = 96; settings.movieDurationSeconds = 0.2
        let made = try await RenderFixtureGenerator.writeFixtures(outputDirectory: fixtures, settings: settings)
        let photo = try Data(contentsOf: fixtures.appendingPathComponent(made.photo.relativePath))

        let repository = try FilmRepository(rootURL: root)
        let film = try repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Eighteen photos")
        for _ in 1...18 { try repository.savePhotoCapture(filmID: film.id, sourceData: photo) }
        try repository.completeEarly(filmID: film.id)

        let readings = Readings()
        // The observer never suspends: a suspension would release what the photos left behind and hide the bug.
        let processor = try FilmProcessor(root: root, developmentObserver: { _, stage in
            if case .afterPersistence(let sequence) = stage { readings.record(sequence, try Self.memoryInUse()) }
        })
        try await processor.develop(filmID: film.id)

        // One reading varies by some 100 MB, since Core Image keeps a few pictures at a time to use again, so five are
        // averaged at each end. The first photo also loads what every photo uses and is left out. The limit is about
        // 210 MB, halfway between the most left with the fix (107 MB) and the least without it (315 MB).
        let growth = try readings.mean(14...18) - readings.mean(2...6)
        let twelveDecodedPhotos = 12 * 4032 * 3024 * 4
        XCTAssertLessThan(growth, twelveDecodedPhotos * 3 / 8, "Twelve more photos left \(growth / 1_048_576) MB behind: \(readings)")
    }

    /// The memory the system counts against this process, the figure an iPhone's limit is held to.
    private static func memoryInUse() throws -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { throw NSError(domain: NSMachErrorDomain, code: Int(result)) }
        return Int(info.phys_footprint)
    }
}

private final class Readings: @unchecked Sendable, CustomStringConvertible {
    private let lock = NSLock()
    private var bytes: [Int: Int] = [:]

    func record(_ sequence: Int, _ value: Int) { lock.withLock { bytes[sequence] = value } }
    func mean(_ sequences: ClosedRange<Int>) throws -> Int {
        let values = lock.withLock { sequences.compactMap { bytes[$0] } }
        return try XCTUnwrap(values.count == sequences.count ? values.reduce(0, +) / values.count : nil, "Every photo was read")
    }
    var description: String {
        lock.withLock { bytes.sorted { $0.key < $1.key }.map { "\($0.value / 1_048_576)" }.joined(separator: ", ") + " MB" }
    }
}
