import CryptoKit
import Darwin
import FilmDomain
@testable import FilmPersistence
import XCTest

/// A capture is checked once, where the camera hands it over, and the Film's own copy is proved by the hash of the bytes
/// that passed (`Evidence/NativeApp/capture-save-once-125.md`).
final class CheckedCaptureSaveTests: XCTestCase {
    func testAFileThatIsNotTheCheckedOneNeverBecomesACapture() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("CheckedCaptureSave-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = try FilmRepository(rootURL: root)
        let photos = try repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Synthetic roll")
        let clips = try repository.createFilm(camera: CameraCatalog.super8HomeMovie, title: "Synthetic reel",
                                              movieOrientation: .landscape)
        let checked = Data("the capture that passed its check".utf8)
        let sha256 = SHA256.hash(data: checked).map { String(format: "%02x", $0) }.joined()
        let file = root.appendingPathComponent("capture")
        try Data("another file in its place".utf8).write(to: file)

        XCTAssertThrowsError(try repository.savePhotoCapture(filmID: photos.id, sourceFile: file, sha256: sha256)) {
            XCTAssertEqual($0 as? PersistenceError, .mediaChangedDuringVerification)
        }
        XCTAssertThrowsError(try repository.saveMovieClip(filmID: clips.id, sourceFile: file, sha256: sha256,
                                                          durationSeconds: 1, orientation: .landscape)) {
            XCTAssertEqual($0 as? PersistenceError, .mediaChangedDuringVerification)
        }
        for film in [photos, clips] {
            XCTAssertEqual(try repository.film(id: film.id).savedCaptureCount, 0)
            XCTAssertFalse(try repository.assetExists(filmID: film.id, sequenceNumber: 1, kind: .source))
        }
        XCTAssertEqual(try Self.files(under: root.appendingPathComponent("Media")), [])
        XCTAssertEqual(try Self.files(under: root.appendingPathComponent("Temporary")), [])

        try checked.write(to: file)
        try repository.savePhotoCapture(filmID: photos.id, sourceFile: file, sha256: sha256)
        try repository.saveMovieClip(filmID: clips.id, sourceFile: file, sha256: sha256, durationSeconds: 1,
                                     orientation: .landscape)
        for film in [photos, clips] {
            let source = try XCTUnwrap(repository.mediaAsset(filmID: film.id, sequenceNumber: 1, kind: .source))
            XCTAssertEqual(try Data(contentsOf: source.url), checked)
        }
        XCTAssertEqual(try Data(contentsOf: file), checked, "The capture stays where it was until its save is acknowledged")
        XCTAssertEqual(try Self.files(under: root.appendingPathComponent("Temporary")), [])
    }

    /// A clip of 200 s is about 180 MB, and all of it stayed in memory while it was hashed.
    func testHashingALongClipDoesNotKeepItInMemory() throws {
        let clip = FileManager.default.temporaryDirectory.appendingPathComponent("CheckedCaptureSave-\(UUID())")
        XCTAssertTrue(FileManager.default.createFile(atPath: clip.path, contents: nil))
        defer { try? FileManager.default.removeItem(at: clip) }
        let handle = try FileHandle(forWritingTo: clip)
        try handle.truncate(atOffset: 64 << 20)
        try handle.close()
        try autoreleasepool {
            let before = Self.memoryInUse()
            _ = try Checksum.sha256Hex(contentsOf: clip)
            XCTAssertLessThan(Self.memoryInUse() - before, 16 << 20, "Bytes still held from a file of 64 MB")
        }
    }

    private static func files(under directory: URL) throws -> [String] {
        guard let items = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: [.isRegularFileKey])
        else { return [] }
        return try items.compactMap { $0 as? URL }
            .filter { try $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true }
            .map(\.lastPathComponent)
    }

    private static func memoryInUse() -> Int64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        XCTAssertEqual(result, KERN_SUCCESS)
        return Int64(info.phys_footprint)
    }
}
