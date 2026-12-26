import EntitlementCore
import FilmDomain
import FilmPersistence
import NativeAdapters
import Security
import SwiftUI
import Synchronization
import UIKit
import XCTest
@testable import Immersia

/// Drives the actual `CaptureController` and `AVFoundationCaptureBackend` attached to real
/// repository, Trial owner and processor state. The simulator has no camera, so `open`
/// attaches the backend and recovers staged saves, then fails before a session starts.
/// A staged photo stands in for a capture whose save has not finished: it is exactly what
/// the backend leaves in the Film's staging directory. Receipts use in-memory Keychain calls.
@MainActor
final class CaptureControllerIntegrationTests: XCTestCase {
    func testDiscardingRevealedPrintKeepsAnotherCapturesUnfinishedSave() async throws {
        let (root, _, model) = try await makeModel()
        defer { try? FileManager.default.removeItem(at: root) }
        let film = try model.repository.createFilm(camera: CameraCatalog.instant1970s,
                                                   title: "Synthetic Instant pack", access: .subscription)
        try model.repository.savePhotoCapture(filmID: film.id, sourceData: syntheticPhoto())
        try await model.develop(film.id)
        XCTAssertEqual(model.film(film.id)?.captures.map(\.revealState), [.revealed])
        try await openWithoutSimulatorCamera(film, model)
        XCTAssertEqual(model.capture.filmID, film.id)

        let unfinished = try stageUnfinishedSave(film, model)
        model.refresh()
        XCTAssertTrue(model.hasPendingSave(film.id))
        try await model.remove(film.id, sequence: 1)
        XCTAssertEqual(model.film(film.id)?.discardedPlaceholderSequenceNumbers, [1])
        XCTAssertTrue(FileManager.default.fileExists(atPath: unfinished.path),
                      "Discarding print 1 must not delete another capture's unfinished save")
        XCTAssertTrue(model.hasPendingSave(film.id))

        try await model.recoverCapture(film.id)
        XCTAssertFalse(model.hasPendingSave(film.id))
        XCTAssertEqual(model.film(film.id)?.savedCaptureCount, 2)
        XCTAssertEqual(model.film(film.id)?.remainingExposures, 8)
        XCTAssertEqual(model.film(film.id)?.discardedPlaceholderSequenceNumbers, [1])
        XCTAssertFalse(FileManager.default.fileExists(atPath: unfinished.path))
    }

    func testResumeSaveForAttachedInstantCameraShowsNoFailure() async throws {
        let (root, _, model) = try await makeModel()
        defer { try? FileManager.default.removeItem(at: root) }
        let film = try model.repository.createFilm(camera: CameraCatalog.instant1970s,
                                                   title: "Synthetic Instant pack", access: .subscription)
        try await openWithoutSimulatorCamera(film, model)
        _ = try stageUnfinishedSave(film, model)
        model.refresh()

        try await model.recoverCapture(film.id)
        try await settle(model)
        XCTAssertNil(model.alert, model.alert?.message ?? "")
        XCTAssertEqual(model.film(film.id)?.savedCaptureCount, 1)
        XCTAssertFalse(model.hasPendingSave(film.id))
        // A print saved while Resume Save owns the Film stays sealed for Resume Development.
        if model.film(film.id)?.captures.first?.revealState == .sealed { try await model.develop(film.id) }
        XCTAssertEqual(model.film(film.id)?.captures.map(\.revealState), [.revealed])
    }

    func testInstantPauseForAPrintLeavesNoPausedMessageAndResumesOnlyWhenNothingElseStoppedTheCamera() async throws {
        let (root, _, model) = try await makeModel()
        defer { try? FileManager.default.removeItem(at: root) }
        let film = try model.repository.createFilm(camera: CameraCatalog.instant1970s,
                                                   title: "Synthetic Instant pack", access: .subscription)
        try await openWithoutSimulatorCamera(film, model)
        model.capture.presented = true

        // An exposure's print stops the camera for the sheet; its own event is not the camera's trouble.
        try await pauseForReveal(model)
        XCTAssertNil(model.capture.message, "The pause for a print must not read as an interruption")
        XCTAssertTrue(model.capture.printsClosed(allowingRestart: true), "With the prints closed the camera starts again by itself")
        XCTAssertFalse(model.capture.offersResume(for: film, showingError: false), "Resume Camera stays hidden while the camera starts")
        try await openWithoutSimulatorCamera(film, model)
        XCTAssertTrue(model.capture.offersResume(for: film, showingError: false), "The restart's open ends the wait, even when it fails")

        // A complete pack, an error or a pending save ends the wait without a restart.
        try await pauseForReveal(model)
        XCTAssertFalse(model.capture.printsClosed(allowingRestart: false))
        XCTAssertTrue(model.capture.offersResume(for: film, showingError: false))

        // A screen that is gone does not restart the camera.
        try await pauseForReveal(model)
        model.capture.presented = false
        XCTAssertFalse(model.capture.printsClosed(allowingRestart: true))
        model.capture.presented = true

        // Done, leaving the screen or the app reaching the background ends the wait, and the camera reads as paused.
        try await pauseForReveal(model)
        model.capture.suspend()
        try await waitUntil { model.capture.message == "Camera paused. Saved captures are unchanged." }
        XCTAssertFalse(model.capture.printsClosed(allowingRestart: true))
        XCTAssertTrue(model.capture.offersResume(for: film, showingError: false))

        // A complete pack offers no Resume Camera, however the camera stopped: opening it starts nothing.
        for _ in 0..<(model.film(film.id)?.remainingExposures ?? 0) {
            try model.repository.savePhotoCapture(filmID: film.id, sourceData: syntheticPhoto())
        }
        model.refresh()
        let complete = try XCTUnwrap(model.film(film.id))
        XCTAssertEqual(complete.completionState, .capacityFull)
        XCTAssertFalse(model.capture.offersResume(for: complete, showingError: true), "Pack complete")
    }

    /// The shooting screen while captures wait behind the shutter to be saved: it never offers an exposure the Film does
    /// not have, and says a save is finishing only where the person waits for one
    /// (`Evidence/NativeApp/shutter-ready-126.md`).
    func testTheShootingScreenCountsTheCapturesWaitingToBeSaved() async throws {
        let (root, _, model) = try await makeModel()
        defer { try? FileManager.default.removeItem(at: root) }
        let film = try model.repository.createFilm(camera: CameraCatalog.instant1970s, title: "Synthetic pack", access: .subscription)
        for _ in 0..<8 { try model.repository.savePhotoCapture(filmID: film.id, sourceData: syntheticPhoto()) }
        let stored = try model.repository.film(id: film.id)
        var taken = stored
        let capture = model.capture

        _ = try taken.recordSavedPhoto()
        capture.setForTesting(phase: .idle, taken: taken)
        XCTAssertEqual(capture.counted(stored).remainingExposures, 1)
        XCTAssertTrue(capture.offersShutter(for: stored))
        XCTAssertFalse(capture.isFinishingSave(of: stored, pending: true), "The shutter is free, so nothing is waited for")

        _ = try taken.recordSavedPhoto()
        capture.setForTesting(phase: .idle, taken: taken)
        XCTAssertFalse(capture.offersShutter(for: stored), "The last exposure is taken")
        XCTAssertTrue(capture.isFinishingSave(of: stored, pending: true), "Until it is saved the pack is not complete")

        capture.setForTesting(phase: .savingPhoto)
        XCTAssertFalse(capture.offersShutter(for: stored))
        XCTAssertTrue(capture.isFinishingSave(of: stored, pending: true), "The shutter waits for this save")

        let other = try model.repository.createFilm(camera: CameraCatalog.instant1970s, title: "Another pack", access: .subscription)
        capture.setForTesting(phase: .idle, taken: taken)
        XCTAssertEqual(capture.counted(other).remainingExposures, 10, "Another Film's captures")
    }

    func testInactiveSceneDuringAnInstantPrintKeepsTheRestartButPausesACameraThatIsStarting() async throws {
        let (root, calls, model) = try await makeModel()
        defer { try? FileManager.default.removeItem(at: root) }
        let film = try await model.trial.start(camera: CameraCatalog.instant1970s, title: "Synthetic Trial pack")
        try await openWithoutSimulatorCamera(film, model)
        model.capture.presented = true

        // The Photos permission prompt, Control Center or Notification Center over a print: the scene goes inactive,
        // then active again, and the camera, already stopped for the print, still starts again when the print closes.
        try await pauseForReveal(model)
        model.capture.pauseForInactiveScene()
        model.refresh()
        XCTAssertNil(model.capture.message, "Going inactive over a print must not read as an interruption")
        XCTAssertFalse(model.capture.offersResume(for: film, showingError: false), "Resume Camera stays hidden")
        XCTAssertTrue(model.capture.printsClosed(allowingRestart: true))

        // Going inactive while that restart is still starting the camera pauses it, as for any running camera.
        _ = try stageUnfinishedSave(film, model)
        calls.holdNextUpdate()
        let restarting = Task { try await model.capture.open(film: film, model: model) }
        try await waitUntil { calls.isHolding }
        model.capture.pauseForInactiveScene()
        XCTAssertTrue(model.capture.offersResume(for: film, showingError: false), "Resume Camera shows")
        try await waitUntil { model.capture.message == "Camera paused. Saved captures are unchanged." }
        calls.release()
        let result = await restarting.result
        XCTAssertNoThrow(try result.get(), "The restart must stop instead of starting the camera session")
        XCTAssertTrue(model.capture.offersResume(for: film, showingError: false))
        try await settle(model)
    }

    func testDoneDuringCameraOpenFinishesTheSaveWithoutStartingTheSession() async throws {
        let (root, calls, model) = try await makeModel()
        defer { try? FileManager.default.removeItem(at: root) }
        let film = try await model.trial.start(camera: CameraCatalog.disposable1990s, title: "Synthetic Trial roll")
        let unfinished = try stageUnfinishedSave(film, model)
        calls.holdNextUpdate()
        let opening = Task { try await model.capture.open(film: film, model: model) }
        try await waitUntil { calls.isHolding }

        model.capture.suspend()
        calls.release()
        let result = await opening.result
        XCTAssertNoThrow(try result.get(), "After Done, open must stop instead of starting the camera session")
        XCTAssertNil(model.capture.preview)
        XCTAssertEqual(model.capture.phase, .interrupted)
        model.refresh()
        XCTAssertEqual(model.film(film.id)?.savedCaptureCount, 1)
        XCTAssertEqual(model.film(film.id)?.captures.map(\.revealState), [.sealed])
        XCTAssertFalse(model.hasPendingSave(film.id))
        XCTAssertFalse(FileManager.default.fileExists(atPath: unfinished.path))
        XCTAssertTrue(model.capture.offersResume(for: try XCTUnwrap(model.film(film.id)), showingError: false))
        try model.repository.completeEarly(filmID: film.id)
        model.refresh()
        XCTAssertFalse(model.capture.offersResume(for: try XCTUnwrap(model.film(film.id)), showingError: false),
                       "A complete Film offers no Resume Camera")
        guard case .consumed = try await model.trial.state() else { return XCTFail("The saved first capture consumes the Trial") }
    }

    func testDeletingFilmWhileItsSaveIsHeldIgnoresTheLateSaveEvent() async throws {
        let (root, calls, model) = try await makeModel()
        defer { try? FileManager.default.removeItem(at: root) }
        let film = try await model.trial.start(camera: CameraCatalog.instant1970s, title: "Synthetic Trial pack")
        _ = try stageUnfinishedSave(film, model)
        calls.holdNextUpdate()
        let opening = Task { try await model.capture.open(film: film, model: model) }
        try await waitUntil { calls.isHolding }

        model.capture.suspend()
        let removal = Task { try await model.remove(film.id) }
        try await waitUntil { model.hiddenFilms.contains(film.id) }
        calls.release()
        try await removal.value
        _ = await opening.result
        try await settle(model)
        XCTAssertNil(model.film(film.id))
        XCTAssertNil(model.alert, model.alert?.message ?? "")
        XCTAssertNil(model.capture.filmID)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("Staging/\(film.id)").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("Media/\(film.id)").path))
        guard case .consumed = try await model.trial.state() else { return XCTFail("Deleting a saved Trial Film cannot refund") }
    }

    func testOpeningAnotherFilmFinishesThePreviousFilmsSaveFirst() async throws {
        let (root, calls, model) = try await makeModel()
        defer { try? FileManager.default.removeItem(at: root) }
        let first = try await model.trial.start(camera: CameraCatalog.disposable1990s, title: "Synthetic Trial roll")
        let second = try model.repository.createFilm(camera: CameraCatalog.mediumFormat6x6,
                                                     title: "Synthetic paid roll", filmStock: .color, access: .subscription)
        try await openWithoutSimulatorCamera(first, model)
        let unfinished = try stageUnfinishedSave(first, model)

        calls.rejectUpdates = true
        do {
            try await model.capture.open(film: second, model: model)
            XCTFail("An unfinished save on the previous Film must finish before another Film attaches")
        } catch { }
        XCTAssertEqual(model.capture.filmID, first.id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: unfinished.path))
        model.refresh()
        XCTAssertTrue(model.hasPendingSave(first.id))
        XCTAssertEqual(model.film(first.id)?.savedCaptureCount, 0)

        calls.rejectUpdates = false
        try await openWithoutSimulatorCamera(second, model)
        XCTAssertEqual(model.capture.filmID, second.id)
        model.refresh()
        XCTAssertFalse(model.hasPendingSave(first.id))
        XCTAssertEqual(model.film(first.id)?.savedCaptureCount, 1)
        XCTAssertEqual(model.film(second.id)?.savedCaptureCount, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: unfinished.path))
    }

    func testFailedSwitchToAnotherFilmKeepsTheAttachedFilmListening() async throws {
        let (root, _, model) = try await makeModel()
        defer { try? FileManager.default.removeItem(at: root) }
        let attached = try model.repository.createFilm(camera: CameraCatalog.disposable1990s,
                                                       title: "Synthetic attached roll", access: .subscription)
        let removed = try model.repository.createFilm(camera: CameraCatalog.mediumFormat6x6,
                                                      title: "Synthetic removed roll", filmStock: .color, access: .subscription)
        try await openWithoutSimulatorCamera(attached, model)
        try model.repository.deleteFilm(filmID: removed.id)
        do { try await model.capture.open(film: removed, model: model); XCTFail("A deleted Film cannot attach") }
        catch PersistenceError.filmNotFound { }
        XCTAssertEqual(model.capture.filmID, attached.id)

        _ = try stageUnfinishedSave(attached, model)
        try await openWithoutSimulatorCamera(attached, model)
        try await waitUntil { model.capture.message == "Saved" }
        XCTAssertEqual(model.film(attached.id)?.savedCaptureCount, 1)
    }

    func testFailedInstantPrintDevelopmentShowsOnTheCameraWhenOpenAndInTheJournalOtherwise() async throws {
        let (root, _, model) = try await makeModel()
        defer { try? FileManager.default.removeItem(at: root) }
        let film = try model.repository.createFilm(camera: CameraCatalog.instant1970s,
                                                   title: "Synthetic Instant pack", access: .subscription)
        try await openWithoutSimulatorCamera(film, model)
        // Development cannot create its private work folder, so each print's Development fails.
        try Data("not a folder".utf8).write(to: root.appendingPathComponent("Work"))

        _ = try stageUnfinishedSave(film, model)
        try await openWithoutSimulatorCamera(film, model)
        try await waitUntil { model.alert != nil }
        XCTAssertEqual(model.capture.message, "Saved", "With the camera closed, the Journal alert reports the failure")

        model.alert = nil
        model.capture.presented = true
        _ = try stageUnfinishedSave(film, model)
        try await openWithoutSimulatorCamera(film, model)
        try await waitUntil { model.capture.message?.hasPrefix("Development stopped before it finished.") == true }
        XCTAssertTrue(model.capture.message?.contains("Open the Film and tap Resume Development to try again.") == true,
                      "The camera has no Resume Development: \(model.capture.message ?? "")")
        XCTAssertNil(model.alert, "Over the camera the failure shows once, on the camera")
    }

    /// A saved capture follows how the iPhone is held; the viewfinder stays upright in the portrait interface the shooting
    /// screen holds.
    func testCaptureFollowsHowTheIPhoneIsHeld() {
        XCTAssertEqual(CaptureFrameOrientation(device: .landscapeLeft)?.rotationAngle, 0, "Home side right")
        XCTAssertEqual(CaptureFrameOrientation(device: .landscapeRight)?.rotationAngle, 180)
        XCTAssertNil(CaptureFrameOrientation(device: .faceUp))
    }

    func testMicrophoneIsAskedOnlyForNewMoviePackagesAndDecliningDoesNotBlockTheScreen() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("CaptureMicrophone-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let calls = HeldReceiptCalls()
        let microphoneCalls = MicrophonePromptCounter()
        let authorizer = SyntheticCamera(granted: true, microphoneStatus: .notDetermined,
                                         microphoneResult: false, microphoneCalls: microphoneCalls)
        let model = try JournalModel(root: root, trialStore: KeychainDeviceTrialStore(calls: calls),
                                     cameraAuthorizer: authorizer)
        await model.recoverAtLaunch()
        // Whether an open went on to start the camera, which the simulator has none of, rather than stopping before it.
        func reachesTheCamera(_ film: Film) async -> Bool {
            do { try await model.capture.open(film: film, model: model); return false }
            catch let error as NativeCaptureError { return error == .notRunning || error == .configurationFailed }
            catch { return false }
        }

        let photo = try model.repository.createFilm(camera: CameraCatalog.disposable1990s,
                                                    title: "Synthetic photo", access: .subscription)
        let photoReached = await reachesTheCamera(photo)
        XCTAssertTrue(photoReached)
        XCTAssertEqual(microphoneCalls.value, 0, "Photo Cameras never ask for microphone access")

        let oldPackage = CameraPackage(id: .cinema16mm, displayName: "16mm Cinema", medium: .movie,
                                       capacity: .seconds(165), revealRule: .movieDevelopment,
                                       supportsBuiltInSoundtrack: true)
        let oldFilm = try model.repository.createFilm(camera: oldPackage, title: "Earlier Movie",
                                                      movieOrientation: .portrait, filmStock: .color, access: .subscription)
        let oldReached = await reachesTheCamera(oldFilm)
        XCTAssertTrue(oldReached)
        XCTAssertEqual(microphoneCalls.value, 0, "A package stored before live sound stays silent and never asks")
        XCTAssertFalse(model.capture.microphoneUnavailable)

        let newFilm = try model.repository.createFilm(camera: CameraCatalog.super8HomeMovie, title: "New Movie",
                                                      movieOrientation: .portrait, access: .subscription)
        let newReached = await reachesTheCamera(newFilm)
        XCTAssertTrue(newReached, "Declining the microphone does not stop the camera starting")
        XCTAssertEqual(microphoneCalls.value, 1, "The new movie package asks on its first shooting-screen open")
        XCTAssertTrue(model.capture.microphoneUnavailable, "Declining access leaves an independent silent-recording note")
    }

    /// P2: the shooting screen's session starts once and ends once, however often the screen appears again behind a print:
    /// its two starts and its one end leave nothing held, the hold's orientation notifications included.
    func testTheShootingSessionStartsAndEndsExactlyOnce() {
        // From no request for orientation notifications, so a start left unbalanced shows; others' are put back after.
        var others = 0
        while UIDevice.current.isGeneratingDeviceOrientationNotifications, others < 100 {
            UIDevice.current.endGeneratingDeviceOrientationNotifications()
            others += 1
        }
        defer { for _ in 0..<others { UIDevice.current.beginGeneratingDeviceOrientationNotifications() } }
        XCTAssertFalse(UIDevice.current.isGeneratingDeviceOrientationNotifications)
        let capture = CaptureController(authorizer: SyntheticCamera(granted: true))
        let filmID = UUID()
        capture.beginShootingSession(filmID: filmID)
        capture.beginShootingSession(filmID: filmID)
        XCTAssertTrue(capture.presented)
        XCTAssertTrue(capture.shootingSessionActive)
        XCTAssertTrue(UIDevice.current.isGeneratingDeviceOrientationNotifications)
        XCTAssertEqual(ImmersiaAppDelegate.supportedOrientations, .portrait)
        capture.endShootingSession()
        XCTAssertFalse(capture.presented)
        XCTAssertFalse(capture.shootingSessionActive)
        XCTAssertFalse(UIDevice.current.isGeneratingDeviceOrientationNotifications,
                       "The session's one end ends the notifications its starts asked for")
        XCTAssertEqual(ImmersiaAppDelegate.supportedOrientations, .allButUpsideDown, "The hold ends with the session")
    }

    /// S1: iOS makes the app inactive while it asks for the microphone, which pauses the camera. The question is asked
    /// before the open takes its session, so answering it leads on to starting the camera (which throws on the
    /// simulator, which has none) instead of ending the open quietly on a paused camera.
    func testTheMicrophoneQuestionDoesNotStopTheOpenThatAskedIt() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("CaptureMicrophoneOpen-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let scene = InactiveDuringQuestion()
        let authorizer = SyntheticCamera(granted: true, microphoneStatus: .notDetermined, microphoneResult: true,
                                         whileAskingForTheMicrophone: { await scene.goInactive() })
        let model = try JournalModel(root: root, trialStore: KeychainDeviceTrialStore(calls: HeldReceiptCalls()),
                                     cameraAuthorizer: authorizer)
        scene.model = model
        await model.recoverAtLaunch()
        let film = try model.repository.createFilm(camera: CameraCatalog.super8HomeMovie, title: "New Movie",
                                                   movieOrientation: .portrait, access: .subscription)
        var reachedTheCamera = false
        do { try await model.capture.open(film: film, model: model) } catch { reachedTheCamera = error is NativeCaptureError }
        XCTAssertTrue(scene.wentInactive, "The question made the app inactive, as iOS does")
        XCTAssertTrue(reachedTheCamera, "After the answer the open starts the camera instead of ending on a paused one")
        XCTAssertFalse(model.capture.microphoneUnavailable)
    }

    /// The actual capture screen while a 16mm clip records, retained as a screenshot. The simulator has no camera,
    /// so a recording start stands in for a clip: the line counts down in red in the resting line's minutes and
    /// seconds, while the shutter and the missing-camera message still show the simulator's idle camera.
    func testCaptureScreenWhileRecordingCountsDownInMinutesAndSeconds() async throws {
        let (root, _, model) = try await makeModel()
        defer { try? FileManager.default.removeItem(at: root) }
        let film = try model.repository.createFilm(camera: CameraCatalog.cinema16mm, title: "Synthetic reel",
                                                   movieOrientation: .landscape, filmStock: .color, access: .subscription)
        model.refresh()
        XCTAssertEqual(film.remainingLabel(recordedFor: 12.5), "2:35 left")
        let scene = try await hostWindowScene()
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: CaptureView(filmID: film.id).environment(model))
        let start = Date(timeIntervalSinceNow: -12.5)
        model.capture.recordingStarted = start
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        try await Task.sleep(for: .seconds(1))
        let shown = film.remainingLabel(recordedFor: Date().timeIntervalSince(start))
        let screenshot = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: screenshot)
        attachment.name = "Capture-recording-\(shown)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testDeniedCameraOnReopenAttachesNothingAndLoadsNoFilm() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("CaptureDenied-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let calls = HeldReceiptCalls()
        let model = try JournalModel(root: root, trialStore: KeychainDeviceTrialStore(calls: calls),
                                     cameraAuthorizer: SyntheticCamera(granted: false))
        await model.recoverAtLaunch()
        let film = try model.repository.createFilm(camera: CameraCatalog.disposable1990s,
                                                   title: "Synthetic existing roll", access: .subscription)
        do { try await model.capture.open(film: film, model: model); XCTFail("Denied camera cannot open") }
        catch JournalError.cameraDenied { }
        XCTAssertNil(model.capture.filmID)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("Staging/\(film.id)").path))
        do {
            _ = try await model.load(camera: CameraCatalog.instant1970s, title: "Not loaded", orientation: .portrait)
            XCTFail("Denied camera cannot load a Film")
        } catch JournalError.cameraDenied { }
        XCTAssertEqual(try model.repository.allFilms().map(\.id), [film.id])
        XCTAssertFalse(calls.wasWritten, "No Trial activation is written before Camera access")
    }

    /// Load Film records the Film Stock it confirmed (ADR 0014), and the Darkroom follows it. A 6×6 Load without one
    /// loads no Film and leaves the Trial unused.
    func testLoadFilmRecordsTheChosenFilmStockAndNeverLoadsWithoutOne() async throws {
        let (root, _, model) = try await makeModel()
        defer { try? FileManager.default.removeItem(at: root) }
        do {
            _ = try await model.load(camera: CameraCatalog.mediumFormat6x6, title: "No Film Stock", orientation: .portrait)
            XCTFail("A 6×6 Film is loaded with a Film Stock")
        } catch FilmDomainError.filmStockRequired { }
        XCTAssertTrue(try model.repository.allFilms().isEmpty)
        let unused = try await model.trial.state()
        XCTAssertEqual(unused, .unused)
        let film = try await model.load(camera: CameraCatalog.mediumFormat6x6, title: "Harbour", orientation: .portrait,
                                        filmStock: .blackAndWhite)
        XCTAssertEqual(film.filmStock, .blackAndWhite)
        XCTAssertEqual(model.film(film.id)?.filmStock, .blackAndWhite)
        XCTAssertEqual(try model.repository.film(id: film.id).filmStock, .blackAndWhite)
        XCTAssertEqual(try model.repository.photoPrintProcess(filmID: film.id), .silverGelatin)
    }

    func testSessionPlanCarriesEachCamerasCaptureBehavior() async throws {
        let (root, _, model) = try await makeModel()
        defer { try? FileManager.default.removeItem(at: root) }
        let capabilities = CaptureCapabilities(availablePositions: [.rear, .front], supportsLensSwitchDuringSession: true)
        for camera in CameraCatalog.all {
            let film = try model.repository.createFilm(
                camera: camera, title: "Synthetic \(camera.id.rawValue)",
                movieOrientation: camera.medium == .movie ? .portrait : nil, filmStock: camera.defaultFilmStock, access: .subscription)
            let plan = CaptureController.sessionPlan(for: film, position: .front, focus: 0.25, capabilities: capabilities)
            XCTAssertEqual(plan.behavior, CaptureBehavior.for(camera.id), camera.id.rawValue)
            XCTAssertEqual(plan.manualLensPosition, 0.25, "The Focus control's position reaches the lens")
            XCTAssertEqual(plan.mediaKind, camera.medium == .photo ? .photo : .movie)
            XCTAssertEqual(plan.activePosition, .front)
            XCTAssertEqual(plan.lockedMovieOrientation, camera.medium == .movie ? .portrait : nil)
        }
        let super8 = CaptureBehavior.for(.super8HomeMovie)
        XCTAssertEqual(super8.focus, .deviceDefault)
        XCTAssertEqual(CaptureBehavior.for(.super8HomeMovie, focusSetting: .fixed).focus, .fixed)
        XCTAssertEqual(super8.exposure, .automatic)
        let disposable = CaptureBehavior.for(.disposable1990s)
        XCTAssertEqual(disposable.focus, .deviceDefault)
        XCTAssertEqual(CaptureBehavior.for(.disposable1990s, focusSetting: .fixed).focus, .fixed)
        XCTAssertEqual(disposable.exposure, .fixed)
    }

    func testLowLightCueAdvisesFlashOnlyWhenTheSceneIsDimAndFlashIsAvailableAndOff() {
        let capture = CaptureController(authorizer: SyntheticCamera(granted: true))
        var withFlash = NativeCameraControls()
        withFlash.flash = true
        capture.setForTesting(controls: withFlash, sceneEV100: FixedExposure.referenceEV100)
        XCTAssertFalse(capture.showsLowLightCue, "A scene at the fixed exposure needs no cue")
        capture.setForTesting(controls: withFlash, sceneEV100: FixedExposure.referenceEV100 - 4)
        XCTAssertTrue(capture.showsLowLightCue)
        capture.flash = true
        XCTAssertFalse(capture.showsLowLightCue, "Flash is already on")
        capture.flash = false
        capture.setForTesting(controls: NativeCameraControls(), sceneEV100: FixedExposure.referenceEV100 - 4)
        XCTAssertFalse(capture.showsLowLightCue, "A lens without flash gets no advice to use it")
        capture.setForTesting(controls: withFlash, sceneEV100: FixedExposure.referenceEV100 - 1)
        XCTAssertFalse(capture.showsLowLightCue, "The scene is bright again")
    }

    /// The captain, 2026-10-30: the Instant offers flash as the Disposable does. An exposure fires it only where the person
    /// turned it on and the running lens has it; the choice lasts across the camera's stop and restart around a print and
    /// ends with a lens switch or another Film.
    func testInstantFlashFiresOnlyWhenOnAndAvailableAndLastsAcrossAPrint() async throws {
        let (root, _, model) = try await makeModel()
        defer { try? FileManager.default.removeItem(at: root) }
        let instant = try model.repository.createFilm(camera: CameraCatalog.instant1970s,
                                                      title: "Synthetic Instant pack", access: .subscription)
        let disposable = try model.repository.createFilm(camera: CameraCatalog.disposable1990s,
                                                         title: "Synthetic roll", access: .subscription)
        let super8 = try model.repository.createFilm(camera: CameraCatalog.super8HomeMovie, title: "Synthetic reel",
                                                     movieOrientation: .portrait, access: .subscription)
        let capture = model.capture
        var withFlash = NativeCameraControls()
        withFlash.flash = true
        try await openWithoutSimulatorCamera(instant, model)
        capture.presented = true
        capture.setForTesting(controls: withFlash)
        XCTAssertFalse(capture.firesFlash(for: instant), "Flash starts off")
        capture.flash = true
        XCTAssertTrue(capture.firesFlash(for: instant))
        capture.setForTesting(controls: NativeCameraControls())
        XCTAssertFalse(capture.firesFlash(for: instant), "A lens without flash cannot fire it")
        capture.setForTesting(controls: withFlash)
        XCTAssertFalse(capture.firesFlash(for: super8), "A Movie Camera never fires the flash")

        // The camera stops for a print and starts again by itself; the person's choice is still theirs.
        try await pauseForReveal(model)
        XCTAssertTrue(capture.printsClosed(allowingRestart: true))
        try await openWithoutSimulatorCamera(instant, model)
        XCTAssertTrue(capture.flash, "The print's stop and restart keep the flash as set")
        XCTAssertTrue(capture.firesFlash(for: instant))

        // The Instant keeps the phone's automatic exposure, so a dim scene shows no cue.
        let (sceneLight, lens) = AsyncStream.makeStream(of: Double.self, bufferingPolicy: .bufferingNewest(1))
        capture.attachForTesting(sceneLight: sceneLight)
        capture.flash = false
        capture.startForTesting(behavior: .for(.instant1970s))
        lens.yield(FixedExposure.referenceEV100 - 8)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertFalse(capture.showsLowLightCue, "Only the Disposable shows the cue")

        // Another lens or another Film starts with the flash off.
        capture.flash = true
        capture.setForTesting(position: .front)
        XCTAssertFalse(capture.flash, "A lens switch turns the flash off")
        capture.setForTesting(position: .rear)
        capture.flash = true
        try await openWithoutSimulatorCamera(disposable, model)
        XCTAssertFalse(capture.flash, "Another Film starts with the flash off")
    }

    /// The controller outlives each shooting screen, so another Film's screen turns the flash off as it starts, before its
    /// camera opens (or is denied), and never shows the last Film's choice; the same Film's screen, opened again, keeps it.
    func testAnotherFilmsShootingScreenStartsWithTheFlashOffBeforeItsCameraOpens() async throws {
        let (root, _, model) = try await makeModel()
        defer { try? FileManager.default.removeItem(at: root) }
        let disposable = try model.repository.createFilm(camera: CameraCatalog.disposable1990s,
                                                         title: "Synthetic roll", access: .subscription)
        let instant = try model.repository.createFilm(camera: CameraCatalog.instant1970s,
                                                      title: "Synthetic Instant pack", access: .subscription)
        let capture = model.capture
        try await openWithoutSimulatorCamera(disposable, model)
        capture.flash = true

        capture.beginShootingSession(filmID: disposable.id)
        XCTAssertTrue(capture.flash, "The same Film's screen keeps the flash as set")
        capture.endShootingSession()

        capture.beginShootingSession(filmID: instant.id)
        XCTAssertFalse(capture.flash, "Another Film's screen starts with the flash off before its camera opens")
        XCTAssertEqual(capture.filmID, disposable.id, "Nothing opened the Instant's camera")
        capture.endShootingSession()
    }

    /// Right of the shutter: the flash switch on the Disposable and the Instant where the lens has flash; elsewhere on a
    /// photo Camera the greyed-out crossed bolt, which on those two Cameras comes with the lens note, as on the front camera.
    func testTheShutterBarOffersTheFlashSwitchWhereTheCameraAndTheLensHaveFlash() {
        var withFlash = NativeCameraControls()
        withFlash.flash = true
        withFlash.supportsFocusPoint = true
        var noFlash = withFlash
        noFlash.flash = false
        for camera in CameraCatalog.all {
            let behavior = CaptureBehavior.for(camera.id)
            let flashCamera = [CameraID.disposable1990s, .instant1970s].contains(camera.id)
            let elsewhere: CaptureView.FlashPlace = camera.medium == .photo ? .noFlash : .empty
            XCTAssertEqual(CaptureView.flashPlace(behavior: behavior, controls: withFlash, medium: camera.medium),
                           flashCamera ? .flashSwitch : elsewhere, camera.id.rawValue)
            XCTAssertEqual(CaptureView.flashPlace(behavior: behavior, controls: noFlash, medium: camera.medium),
                           elsewhere, camera.id.rawValue)
            let notes = CaptureView.lensNotes(behavior: behavior, lensIsLive: true, controls: noFlash)
            XCTAssertEqual(notes.contains("Flash unavailable on this lens"), flashCamera, camera.id.rawValue)
            XCTAssertFalse(CaptureView.lensNotes(behavior: behavior, lensIsLive: true, controls: withFlash)
                .contains("Flash unavailable on this lens"), camera.id.rawValue)
        }
    }

    /// A backend's scene light is one stream for its whole life, so closing the viewfinder must not end it. The
    /// simulator has no lens, so the test feeds that stream and stands in for each session start.
    func testLowLightCueKeepsReadingTheSceneAfterTheViewfinderClosesAndOpensAgain() async throws {
        let capture = CaptureController(authorizer: SyntheticCamera(granted: true))
        var withFlash = NativeCameraControls()
        withFlash.flash = true
        capture.setForTesting(controls: withFlash)
        let (sceneLight, lens) = AsyncStream.makeStream(of: Double.self, bufferingPolicy: .bufferingNewest(1))
        capture.attachForTesting(sceneLight: sceneLight)
        capture.startForTesting(behavior: .for(.disposable1990s))
        lens.yield(FixedExposure.referenceEV100 - 8)
        try await waitUntil { capture.showsLowLightCue }

        capture.suspend()
        XCTAssertFalse(capture.showsLowLightCue, "A closed viewfinder shows no cue")
        lens.yield(FixedExposure.referenceEV100 - 8)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertFalse(capture.showsLowLightCue, "A closed viewfinder reads no scene")

        capture.startForTesting(behavior: .for(.disposable1990s))
        lens.yield(FixedExposure.referenceEV100 - 8)
        try await waitUntil { capture.showsLowLightCue }
        lens.yield(FixedExposure.referenceEV100)
        try await waitUntil { !capture.showsLowLightCue }

        capture.startForTesting(behavior: .for(.mediumFormat6x6))
        lens.yield(FixedExposure.referenceEV100 - 8)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertFalse(capture.showsLowLightCue, "Only the Disposable shows the cue")
    }

    /// The actual capture screens, retained as screenshots at the default and the largest text size. The simulator has
    /// no camera, so the viewfinder shows its empty frame in each Camera's shape, and the Disposable's cue is
    /// raised from a synthetic dim reading.
    func testCaptureScreensShowEachCamerasViewfinderShapeAndTheLowLightCue() async throws {
        let (root, _, model) = try await makeModel()
        defer { try? FileManager.default.removeItem(at: root) }
        var withFlash = NativeCameraControls()
        withFlash.flash = true
        withFlash.fixedExposure = true
        for (camera, cue) in [(CameraCatalog.disposable1990s, true), (CameraCatalog.instant1970s, false),
                              (CameraCatalog.mediumFormat6x6, false), (CameraCatalog.super8HomeMovie, false)] {
            let film = try model.repository.createFilm(
                camera: camera, title: "Synthetic \(camera.id.rawValue)",
                movieOrientation: camera.medium == .movie ? .portrait : nil, filmStock: camera.defaultFilmStock, access: .subscription)
            model.refresh()
            for (size, sizeName) in [(DynamicTypeSize.large, "default"), (.accessibility5, "largest")] {
                for (style, styleName) in [(UIUserInterfaceStyle.light, "light"), (.dark, "dark")] {
                    let scene = try await hostWindowScene()
                    let window = UIWindow(windowScene: scene)
                    // Taller than the screen, so the whole viewfinder shows instead of scrolling under the shutter bar.
                    window.frame = CGRect(x: 0, y: 0, width: scene.screen.bounds.width, height: scene.screen.bounds.height * 2.2)
                    window.overrideUserInterfaceStyle = style
                    window.rootViewController = UIHostingController(
                        rootView: CaptureView(filmID: film.id).environment(model).dynamicTypeSize(size))
                    window.makeKeyAndVisible()
                    // Closing the last screen pauses its camera and clears the reading, and that can land after
                    // this screen shows, so set the reading once the screen has settled.
                    try await Task.sleep(for: .seconds(1))
                    model.capture.setForTesting(controls: withFlash, sceneEV100: cue ? 4 : FixedExposure.referenceEV100)
                    try await Task.sleep(for: .milliseconds(300))
                    let screenshot = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                        _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                    }
                    window.isHidden = true
                    window.rootViewController = nil
                    let attachment = XCTAttachment(image: screenshot)
                    attachment.name = "Capture-\(camera.id.rawValue)-\(sizeName)-\(styleName)"
                    attachment.lifetime = .keepAlways
                    add(attachment)
                }
            }
        }
    }

    private func makeModel() async throws -> (URL, HeldReceiptCalls, JournalModel) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("CaptureController-\(UUID())")
        let calls = HeldReceiptCalls()
        let model = try JournalModel(root: root, trialStore: KeychainDeviceTrialStore(calls: calls),
                                     cameraAuthorizer: SyntheticCamera(granted: true))
        await model.recoverAtLaunch()
        return (root, calls, model)
    }

    /// Opening attaches this Film's backend; only the missing simulator camera stops it.
    private func openWithoutSimulatorCamera(_ film: Film, _ model: JournalModel) async throws {
        do { try await model.capture.open(film: film, model: model); XCTFail("The simulator has no camera to start") }
        catch let error as NativeCaptureError where error == .notRunning || error == .configurationFailed { }
    }

    /// Stops the camera for a print and waits until the stop's own `.interrupted` event has reached the controller,
    /// which ends a clip's recording time on every pause.
    private func pauseForReveal(_ model: JournalModel) async throws {
        model.capture.recordingStarted = Date()
        model.capture.pauseForReveal()
        try await waitUntil { model.capture.recordingStarted == nil }
    }

    private func stageUnfinishedSave(_ film: Film, _ model: JournalModel) throws -> URL {
        let files = try CapturedMediaFiles(directory: model.repository.captureStagingDirectory(filmID: film.id))
        return try files.savePhoto(syntheticPhoto(), id: UUID())
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(30)
        while !condition() {
            guard ContinuousClock.now < deadline else {
                XCTFail("Timed out waiting for the capture state")
                throw CancellationError()
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    /// Lets late capture events and any work they start reach the model before asserting.
    private func settle(_ model: JournalModel) async throws {
        try await Task.sleep(for: .milliseconds(500))
        try await waitUntil { model.busyFilms.isEmpty }
    }
}

extension XCTestCase {
    func syntheticPhoto() throws -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 128, height: 96), format: format).image { context in
            UIColor.systemRed.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 64, height: 96))
            UIColor.systemGreen.setFill()
            context.fill(CGRect(x: 64, y: 0, width: 64, height: 96))
        }
        return try XCTUnwrap(image.jpegData(compressionQuality: 0.9))
    }
}

final class MicrophonePromptCounter: Sendable {
    private let count = Mutex(0)
    var value: Int { count.withLock { $0 } }
    func increment() { count.withLock { $0 += 1 } }
}

/// Stands in for the scene going inactive while iOS shows a permission question.
@MainActor final class InactiveDuringQuestion: Sendable {
    weak var model: JournalModel?
    private(set) var wentInactive = false
    func goInactive() {
        wentInactive = true
        model?.capture.pauseForInactiveScene()
    }
}

struct SyntheticCamera: CapturePermissionAuthorizing {
    let granted: Bool
    var microphoneStatus: CaptureAuthorizationStatus = .authorized
    var microphoneResult = true
    var microphoneCalls: MicrophonePromptCounter?
    /// What happens while the microphone question shows, as the app going inactive.
    var whileAskingForTheMicrophone: (@Sendable () async -> Void)?
    func authorizationStatus() -> CaptureAuthorizationStatus { granted ? .authorized : .denied }
    func requestAccess() async -> Bool { granted }
    func microphoneAuthorizationStatus() -> CaptureAuthorizationStatus {
        microphoneStatus
    }
    func requestMicrophoneAccess() async -> Bool {
        microphoneCalls?.increment()
        await whileAskingForTheMicrophone?()
        return microphoneResult
    }
}

/// In-memory receipt calls. A held update blocks its caller, which is always the Trial owner
/// off the main actor, until the test releases it.
final class HeldReceiptCalls: TrialKeychainCalling, Sendable {
    private struct State {
        var data: Data?
        var holdNext = false
        var holding = false
        var rejectUpdates = false
        var written = false
    }
    private let state = Mutex(State())
    private let gate = DispatchSemaphore(value: 0)

    var isHolding: Bool { state.withLock { $0.holding } }
    var wasWritten: Bool { state.withLock { $0.written } }
    var rejectUpdates: Bool {
        get { state.withLock { $0.rejectUpdates } }
        set { state.withLock { $0.rejectUpdates = newValue } }
    }
    func holdNextUpdate() { state.withLock { $0.holdNext = true } }
    func release() { gate.signal() }

    func read(service: String) -> TrialKeychainRead {
        state.withLock { TrialKeychainRead(status: $0.data == nil ? errSecItemNotFound : errSecSuccess, data: $0.data) }
    }
    func add(service: String, data: Data) -> OSStatus {
        state.withLock {
            guard $0.data == nil else { return errSecDuplicateItem }
            $0.data = data
            $0.written = true
            return errSecSuccess
        }
    }
    func update(service: String, data: Data) -> OSStatus {
        let hold = state.withLock {
            let hold = $0.holdNext
            $0.holdNext = false
            $0.holding = hold
            return hold
        }
        if hold { gate.wait() }
        return state.withLock {
            $0.holding = false
            guard !$0.rejectUpdates else { return errSecNotAvailable }
            $0.data = data
            $0.written = true
            return errSecSuccess
        }
    }
}
