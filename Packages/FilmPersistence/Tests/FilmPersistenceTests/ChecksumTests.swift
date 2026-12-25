@testable import FilmPersistence
import Foundation
import XCTest

final class ChecksumTests: XCTestCase {
    /// `Evidence/NativeApp/movie-cleanup-120.md`: hashing a Movie Film's files kept every byte read in memory until the
    /// last file was done, about 400 MB for a full Movie.
    func testHashingAFileKeepsNoneOfItInMemory() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ChecksumTests-\(UUID())")
        defer { try? FileManager.default.removeItem(at: url) }
        FileManager.default.createFile(atPath: url.path, contents: nil)
        let file = try FileHandle(forWritingTo: url)
        try file.truncate(atOffset: 128 * 1_048_576)
        try file.close()

        try autoreleasepool {
            let before = try memoryFootprint()
            // The SHA-256 of 128 MiB of zeros, from `shasum -a 256`.
            XCTAssertEqual(try Checksum.sha256Hex(contentsOf: url), "254bcc3fc4f27172636df4bf32de9f107f620d559b20d760197e452b97453917")
            XCTAssertLessThan(try memoryFootprint() - before, 32 * 1_048_576)
        }
    }

    /// What the system charges the process for, compressed memory included, so a busy machine does not hide any of it.
    private func memoryFootprint() throws -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { throw CocoaError(.featureUnsupported) }
        return Int(info.phys_footprint)
    }
}
