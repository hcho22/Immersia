import FilmDomain
import Foundation
@testable import NativeAdapters
import XCTest

final class CaptureOperationTests: XCTestCase {
    func testFailedPersistenceRetainsCaptureAndPreventsRecaptureOrLensSwitchUntilRetryCommits() throws {
        var coordinator = CaptureOperationCoordinator()
        let film = try Film(camera: CameraCatalog.disposable1990s, title: "Synthetic")
        coordinator.load(film)
        let capture = PendingCaptureRecord(id: try coordinator.begin(.photo), mediaKind: .photo)
        try coordinator.take(capture, seconds: nil)
        XCTAssertEqual(coordinator.waiting, [capture])
        coordinator.saveFailed()

        XCTAssertThrowsError(try coordinator.requireIdle())
        XCTAssertThrowsError(try coordinator.begin(.photo))
        XCTAssertEqual(coordinator.phase, .savingPhoto)
        XCTAssertEqual(coordinator.film?.savedCaptureCount, 1, "Its place on the Film stays taken")

        coordinator.recovered()
        coordinator.load(film)
        XCTAssertNoThrow(try coordinator.requireIdle())
        XCTAssertEqual(coordinator.phase, .idle)
    }

    func testInterruptionDuringRecordingSalvagesPendingSaveButNeverRestartsRecording() throws {
        var coordinator = CaptureOperationCoordinator()
        coordinator.load(try Film(camera: CameraCatalog.super8HomeMovie, title: "Synthetic", movieOrientation: .landscape))
        let clip = PendingCaptureRecord(id: try coordinator.begin(.movie), mediaKind: .movie, orientation: .portrait)
        coordinator.interrupt()
        XCTAssertEqual(coordinator.phase, .savingMovieClip)
        try coordinator.take(clip, seconds: 0.375)
        XCTAssertEqual(coordinator.waiting, [clip])
        coordinator.saved(id: clip.id)
        XCTAssertEqual(coordinator.phase, .interrupted)
        XCTAssertThrowsError(try coordinator.begin(.movie))
        coordinator.resumeSession()
        XCTAssertEqual(coordinator.phase, .idle)
        XCTAssertNil(coordinator.operationID)
    }

    func testLateAndDuplicateCallbacksCannotReplaceAnotherCaptureOrCommitTwice() throws {
        var coordinator = CaptureOperationCoordinator()
        coordinator.load(try Film(camera: CameraCatalog.disposable1990s, title: "Synthetic"))
        let first = PendingCaptureRecord(id: try coordinator.begin(.photo), mediaKind: .photo)
        try coordinator.take(first, seconds: nil)
        try coordinator.take(first, seconds: nil)
        let second = try coordinator.begin(.photo)
        try coordinator.take(first, seconds: nil)
        coordinator.captureFailed(id: first.id)
        coordinator.finish(id: first.id)
        XCTAssertEqual(coordinator.waiting, [first])
        XCTAssertEqual(coordinator.film?.savedCaptureCount, 1)
        XCTAssertEqual(coordinator.operationID, second)
        XCTAssertEqual(coordinator.phase, .savingPhoto)
    }
}
