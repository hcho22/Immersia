import EntitlementCore
import FilmDomain
import FilmPersistence
import FilmRuntime
import NativeAdapters
import XCTest
@testable import Immersia

/// When the app prepares saved captures before Develop Film (ADR 0038, the captain, 2026-12-26): after each save and as a
/// Film's screen opens, behind every camera of the app and at low priority, never while the iPhone is hot, saving power,
/// short of space or away from Immersia, and with nothing of it on any screen. What is prepared, and that Development
/// takes it, is `CapturePreparationTests`'.
@MainActor
final class DevelopmentPreparationTests: XCTestCase {
    private var root: URL!
    private var strained = false
    /// The priorities `strained` was read at.
    private var priorities: [TaskPriority] = []
    private let space = SetFreeSpace(bytes: 50_000_000_000)

    override func setUp() async throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("DevelopmentPreparation-\(UUID())")
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
    }

    /// As on an ordinary day: a Film from before the update is opened, one more photo is taken, and the roll is developed.
    func testAFilmsCapturesArePreparedAsItOpensAndAfterEachSaveWithNothingShown() async throws {
        let model = try await makeModel()
        let film = try roll(model, photos: 2)
        let other = try roll(model, photos: 1)
        model.preparation.filmOpened(film.id)
        try await waitUntil { try self.prepared(film) == [1, 2] }
        XCTAssertTrue(priorities.contains(.utility), "The pass, and so the work it waits for, runs at low priority")
        XCTAssertEqual(model.film(film.id), film, "The Film reads as it did")

        // The camera finishes the save of a photo it took, as a capture's does.
        let files = try CapturedMediaFiles(directory: model.repository.captureStagingDirectory(filmID: film.id))
        _ = try files.savePhoto(syntheticPhoto(), id: UUID())
        do { try await model.capture.open(film: film, model: model); XCTFail("The simulator has no camera to start") }
        catch let error as NativeCaptureError where error == .notRunning || error == .configurationFailed { }
        try await waitUntil { try self.prepared(film) == [1, 2, 3] }
        let saved = try XCTUnwrap(model.film(film.id))
        XCTAssertEqual(saved.captures.map(\.revealState), [.sealed, .sealed, .sealed])
        XCTAssertEqual(saved.developmentState, .notStarted)
        XCTAssertTrue(model.busyFilms.isEmpty)
        XCTAssertNil(model.alert)
        XCTAssertEqual(try prepared(other), [], "Only the Film that was opened is prepared, not the whole Journal")

        _ = try model.repository.completeEarly(filmID: film.id, confirmedCaptureCount: 3)
        try await model.develop(film.id)
        XCTAssertEqual(model.film(film.id)?.developmentState, .developed)
        XCTAssertEqual(try prepared(film), [])
    }

    func testPreparingStopsWhileTheCameraWorksAndGoesOnAfterIt() async throws {
        let model = try await makeModel()
        let film = try roll(model, photos: 12)
        for phase in [CapturePhase.recordingMovie, .savingMovieClip, .savingPhoto] {
            model.capture.setForTesting(phase: phase)
            model.preparation.filmOpened(film.id)
            try await settle(film)
            let before = try prepared(film)
            XCTAssertLessThan(before.count, 12)
            try await settle(film)
            XCTAssertEqual(try prepared(film), before, "Nothing is prepared in \(phase)")
            // The next phase of the camera comes as soon as one more is prepared.
            model.capture.setForTesting(phase: .idle)
            try await waitUntil { try self.prepared(film).count > before.count }
        }
        model.capture.setForTesting(phase: .interrupted)
        try await waitUntil { try self.prepared(film) == Array(1...12) }
    }

    func testNothingIsPreparedWhileTheIPhoneIsHotOrSavingPowerOrLowOnSpace() async throws {
        let model = try await makeModel()
        let film = try roll(model, photos: 2)
        strained = true
        model.preparation.filmOpened(film.id)
        try await settle(film)
        XCTAssertEqual(try prepared(film), [])

        for reading: Int64? in [2_499_999_999, nil] {
            space.bytes = reading
            strained = false
            NotificationCenter.default.post(name: .NSProcessInfoPowerStateDidChange, object: nil)
            try await settle(film)
            XCTAssertEqual(try prepared(film), [], "Within half a gigabyte of the low-storage warning's line, and unread")
        }

        space.bytes = 50_000_000_000
        strained = true
        model.refresh()
        try await settle(film)
        XCTAssertEqual(try prepared(film), [])
        strained = false
        NotificationCenter.default.post(name: ProcessInfo.thermalStateDidChangeNotification, object: nil)
        try await waitUntil { try self.prepared(film) == [1, 2] }
    }

    /// The captain keeps saves first: a prepared capture must not hold the space a new one needs. Once the low-storage
    /// reading is under its line, what is prepared for every Film goes, also while the camera works and the iPhone is hot,
    /// and none comes back until there is room again.
    func testWhatIsPreparedForEveryFilmIsGivenBackOnceTheIPhoneIsLowOnSpace() async throws {
        let model = try await makeModel()
        let (film, other) = (try roll(model, photos: 2), try roll(model, photos: 1))
        model.preparation.filmOpened(other.id)
        try await waitUntil { try self.prepared(other) == [1] }
        model.preparation.filmOpened(film.id)
        try await waitUntil { try self.prepared(film) == [1, 2] }
        space.bytes = 2_000_000_000
        await model.storage.refresh()
        XCTAssertEqual(try [film, other].map(prepared), [[1, 2], [1]], "At the line nothing goes")

        model.capture.setForTesting(phase: .savingPhoto)
        strained = true
        space.bytes = 1_999_999_999
        model.refresh()
        try await waitUntil { try [film, other].map(self.prepared) == [[], []] }
        strained = false
        model.capture.setForTesting(phase: .idle)
        space.bytes = 2_499_999_999
        model.refresh()
        try await settle(film)
        XCTAssertEqual(try prepared(film), [])
        space.bytes = 2_500_000_000
        model.refresh()
        try await waitUntil { try self.prepared(film) == [1, 2] }
    }

    /// Group Films have a Journal and a camera of their own, on the same iPhone.
    func testPreparingGivesWayToTheGroupFilmsCameraAndItsReadingOfSpace() async throws {
        let groupSpace = SetFreeSpace(bytes: 50_000_000_000)
        let rolls = try JournalModel(root: root.appendingPathComponent("Rolls"), trialStore: NoTrialStore(), subscriptions: nil,
                                     freeSpace: groupSpace)
        let personal = try await makeModel()
        let launcher = JournalLauncher { personal }
        await launcher.open(beside: rolls)
        let film = try roll(personal, photos: 2)
        rolls.capture.setForTesting(phase: .recordingMovie)
        personal.preparation.filmOpened(film.id)
        try await settle(film)
        XCTAssertEqual(try prepared(film), [])
        rolls.capture.setForTesting(phase: .interrupted)
        try await waitUntil { try self.prepared(film) == [1, 2] }
        groupSpace.bytes = 1_999_999_999
        rolls.refresh()
        try await waitUntil { try self.prepared(film) == [] }
    }

    func testNothingIsPreparedAwayFromTheScreenAndComingBackGoesOn() async throws {
        let model = try await makeModel()
        let film = try roll(model, photos: 12)
        model.preparation.filmOpened(film.id)
        try await waitUntil { try !self.prepared(film).isEmpty }
        model.sceneChanged(to: .inactive)
        model.sceneChanged(to: .background)
        try await settle(film)
        let before = try prepared(film)
        XCTAssertLessThan(before.count, 12)
        model.preparation.filmOpened(film.id)
        try await settle(film)
        XCTAssertEqual(try prepared(film), before)
        XCTAssertNil(model.alert)
        model.sceneChanged(to: .active)
        try await waitUntil { try self.prepared(film) == Array(1...12) }
    }

    #if DEBUG
    /// Develop at once (Debug builds) develops the same captures, so one runs at a time.
    func testPreparingWaitsForDevelopAtOnce() async throws {
        let model = try await makeModel()
        let film = try roll(model, photos: 1)
        model.developedPreviews.enabled = true
        model.developedPreviews.suspend()
        model.developedPreviews.cameraAttached(to: film)
        try model.repository.savePhotoCapture(filmID: film.id, sourceData: syntheticPhoto())
        model.refresh()
        model.developedPreviews.captureSaved(try XCTUnwrap(model.film(film.id)))
        XCTAssertEqual(model.developedPreviews.waiting.count, 1)
        model.preparation.filmOpened(film.id)
        try await settle(film)
        XCTAssertEqual(try prepared(film), [])
        model.developedPreviews.resume()
        try await waitUntil { try self.prepared(film) == [1, 2] }
    }
    #endif

    // MARK: The Journal, its Films and what is prepared

    private func makeModel() async throws -> JournalModel {
        let model = try JournalModel(root: root, trialStore: KeychainDeviceTrialStore(calls: HeldReceiptCalls()),
                                     cameraAuthorizer: SyntheticCamera(granted: true), freeSpace: space,
                                     preparation: DevelopmentPreparation(isStrained: { [unowned self] in
                                         priorities.append(Task.currentPriority)
                                         return strained
                                     }))
        await model.recoverAtLaunch()
        return model
    }

    private func roll(_ model: JournalModel, photos: Int) throws -> Film {
        let film = try model.repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Roll", access: .subscription)
        for _ in 0..<photos { try model.repository.savePhotoCapture(filmID: film.id, sourceData: syntheticPhoto()) }
        model.refresh()
        return try XCTUnwrap(model.film(film.id))
    }

    /// The numbers of the Film's prepared captures.
    private func prepared(_ film: Film) throws -> [Int] {
        try FileManager.default.contentsOfDirectoryIfPresent(at: root.appendingPathComponent("Work/\(film.id)/Prepared"))
            .compactMap { Int($0.lastPathComponent.prefix { $0 != "-" }) }.sorted()
    }

    /// Waits for a photo that was being prepared to finish, and then as long as several of these small ones take.
    private func settle(_ film: Film) async throws {
        try await waitUntil {
            try FileManager.default.contentsOfDirectoryIfPresent(at: root.appendingPathComponent("Work/\(film.id)"))
                .allSatisfy { $0.lastPathComponent == "Prepared" }
        }
        try await Task.sleep(for: .milliseconds(700))
    }

    private func waitUntil(_ condition: () throws -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(30)
        while try !condition() {
            guard ContinuousClock.now < deadline else {
                XCTFail("Timed out waiting for the prepared captures")
                throw CancellationError()
            }
            try await Task.sleep(for: .milliseconds(5))
        }
    }
}
