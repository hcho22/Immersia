import FilmDomain
import FilmPersistence
@testable import FilmRuntime
import Foundation
import RenderCore
import RenderFixtures
import Synchronization
import XCTest

/// Captures prepared before Develop Film is tapped (ADR 0038, the captain, 2026-12-26: "Develop Film feels instant, and
/// the iPhone works while shooting", with nothing seen before the tap). A prepared Film develops to the files it always
/// did, a capture is developed once, and nothing prepared outlives its Film or stands in for a file it is not.
final class CapturePreparationTests: XCTestCase {
    private var root: URL!
    private var repository: FilmRepository!
    private var photo: Data!
    private var clip: (data: Data, seconds: TimeInterval)!

    override func setUp() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("CapturePreparationTests-\(UUID())")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        var settings = RenderFixtureSettings.defaultExperimental
        settings.photoWidth = 800; settings.photoHeight = 600
        settings.movieWidth = 160; settings.movieHeight = 96; settings.movieDurationSeconds = 0.2
        let fixtures = directory.appendingPathComponent("Fixtures")
        _ = try await RenderFixtureGenerator.writeFixtures(outputDirectory: fixtures, settings: settings)
        photo = try Data(contentsOf: fixtures.appendingPathComponent("synthetic-developed-photo.jpg"))
        let movie = fixtures.appendingPathComponent("synthetic-developed-movie.mov")
        let seconds = try await VerifiedMedia.movie(at: movie).durationSeconds
        clip = (try Data(contentsOf: movie), try XCTUnwrap(seconds))
        root = directory.appendingPathComponent("App")
        repository = try FilmRepository(rootURL: root)
    }

    func testAPreparedFilmIsAsItWasSavedUntilTheTapAndThenDevelopsToTheSameFilesWithoutDevelopingAgain() async throws {
        var films = [
            try film(CameraCatalog.disposable1990s, captures: 2),
            try film(CameraCatalog.mediumFormat6x6, stock: .blackAndWhite, captures: 2),
            try film(CameraCatalog.super8HomeMovie, captures: 2),
            try film(CameraCatalog.cinema16mm, stock: .blackAndWhite, captures: 2),
        ]
        // The color stocks of the 6×6 and the 16mm develop only through the table reader.
        if NativePhotoRenderer.readsFilmTables {
            films.append(try film(CameraCatalog.mediumFormat6x6, stock: .color, captures: 2))
            films.append(try film(CameraCatalog.cinema16mm, stock: .color, captures: 2))
        }
        let copy = try copyOfTheStore()
        let (saved, savedFiles) = (try films.map { try repository.film(id: $0.id) }, try storedFiles())

        let preparing = try FilmProcessor(root: root)
        for film in films { await assertPrepares(2, of: film, with: preparing) }
        XCTAssertEqual(try films.map { try repository.film(id: $0.id) }, saved)
        for film in films {
            XCTAssertNil(try repository.developmentRun(filmID: film.id))
            let prepared = folder(film).appendingPathComponent("Prepared")
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder(film).path), ["Prepared"])
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: prepared.path).count, 2)
            XCTAssertEqual(try prepared.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
        }
        XCTAssertEqual(try storedFiles().filter { !$0.key.hasPrefix("Work/") }, savedFiles, "The store itself has nothing new")

        for film in films {
            let prepared = try preparedFiles(film).mapValues { $0.deletingPathExtension().lastPathComponent.split(separator: "-")[2] }
            let (rendered, reads) = try await developing(film, in: root, removingOriginals: true)
            XCTAssertEqual(rendered, [], "\(film.title): Development develops no prepared capture again")
            // A photo's decodes have no interface to count, but each hashes its file twice more.
            if film.camera.medium == .photo {
                XCTAssertEqual(reads.opens, ["master-1.bin": 2, "master-2.bin": 2],
                               "\(film.title): a print is hashed as it is revealed and as its original goes, and never decoded")
            } else { XCTAssertEqual(reads.decodes, ["assembled.mov": 1], "\(film.title): nor is an original or a clip decoded") }
            for capture in film.captures {
                XCTAssertNil(try repository.mediaAsset(filmID: film.id, sequenceNumber: capture.sequenceNumber, kind: .source))
                let stored = try repository.revealedAsset(filmID: film.id, sequenceNumber: capture.sequenceNumber,
                                                          kind: film.camera.medium == .photo ? .master : .clip)
                XCTAssertEqual(try sha256Hex(Data(contentsOf: stored.url)), prepared[capture.sequenceNumber].map(String.init),
                               "\(film.title): what is stored is the file that was prepared")
            }
            _ = try await developing(film, in: copy, removingOriginals: true)
            try await assertSameDevelopedFiles(film, in: copy)
            XCTAssertEqual(try unfinishedWork(film), [], "\(film.title): nothing prepared is left")
        }
    }

    /// Damage, a stop partway through a write, a swap, and an app update between the save and the tap.
    func testAFileThatIsNotWhatThisDevelopmentWouldMakeIsLeftAndItsCaptureDevelopsAsItAlwaysDid() async throws {
        let film = try film(CameraCatalog.disposable1990s, captures: 7)
        let copy = try copyOfTheStore()
        await assertPrepares(7, of: film, with: try FilmProcessor(root: root))
        let files = try preparedFiles(film)
        try alter(files[1]) { $0[$0.count / 2] ^= 1 }
        try alter(files[2]) { $0 = $0.prefix($0.count / 2) }
        try alter(files[3]) { $0 = Data() }
        let (fourth, fifth) = (try Data(contentsOf: files[4]!), try Data(contentsOf: files[5]!))
        try fifth.write(to: files[4]!)
        try fourth.write(to: files[5]!)
        // What the app before an update prepared: whole, and decoded, but made by another renderer.
        let source = try XCTUnwrap(repository.mediaAsset(filmID: film.id, sequenceNumber: 6, kind: .source))
        let earlier = try XCTUnwrap(CapturePreparation.origin(
            of: source, treatment: DevelopmentRun.plannedAssignment(film: film, sequenceNumber: 6), run: DevelopmentRun(film: film),
            renderer: "the app before the update"))
        let parts = files[6]!.lastPathComponent.split(separator: "-")
        try FileManager.default.moveItem(at: files[6]!, to: files[6]!.deletingLastPathComponent()
            .appendingPathComponent("6-\(earlier)-\(parts[2])"))

        let (rendered, _) = try await developing(film, in: root)
        XCTAssertEqual(rendered, [1, 2, 3, 4, 5, 6], "Only the seventh is what its name says")
        _ = try await developing(film, in: copy)
        try await assertSameDevelopedFiles(film, in: copy)
        XCTAssertEqual(try unfinishedWork(film), [])
    }

    /// Everything a prepared file was made from decides whether Development may take it.
    func testAnotherOriginalSeedTreatmentVersionOrRendererIsAnotherOrigin() throws {
        let film = try film(CameraCatalog.disposable1990s, captures: 1)
        try repository.savePhotoCapture(filmID: film.id, sourceData: photo + Data([0]))
        let sources = try [1, 2].map { try XCTUnwrap(repository.mediaAsset(filmID: film.id, sequenceNumber: $0, kind: .source)) }
        let run = DevelopmentRun(film: film)
        func origin(source: Int = 0, seed: UInt64 = 1, version: String = "6", renderer: String = "this") -> String? {
            CapturePreparation.origin(of: sources[source], treatment: TreatmentAssignment(sequenceNumber: 1, seed: seed, treatmentVersion: version),
                                      run: run, renderer: renderer)
        }
        let origins = [origin(), origin(source: 1), origin(seed: 2), origin(version: "5"), origin(renderer: "another")]
        XCTAssertEqual(Set(origins).count, 5)
        XCTAssertFalse(origins.contains(nil))
        XCTAssertNotNil(CapturePreparation.renderer, "This build names its renderer, or nothing would be prepared")
    }

    func testATapWhileACaptureIsPreparedTakesItOverAndDevelopsTheRest() async throws {
        let film = try film(CameraCatalog.super8HomeMovie, captures: 3)
        let copy = try copyOfTheStore()
        let rendered = Mutex<[Int]>([])
        let (began, begins) = AsyncStream<Void>.makeStream()
        let processor = try FilmProcessor(root: root, developmentObserver: { _, stage in
            if stage == .afterAssignments { begins.yield() }
            if case .afterRendering(let sequence) = stage { rendered.withLock { $0.append(sequence) } }
        })
        await assertPrepares(1, of: film, with: processor, upTo: 1)

        // The second clip's preparation is held in its render until Development has begun.
        try repository.completeEarly(filmID: film.id)
        let (held, holds) = AsyncStream<Void>.makeStream()
        let release = DispatchSemaphore(value: 0)
        let reads = try await MediaReads.during(atDecode: { if $0 == 1 { holds.yield(); release.wait() } }) {
            async let preparation = processor.prepareNextCapture(filmID: film.id)
            for await _ in held { break }
            async let development: Void = processor.develop(filmID: film.id)
            for await _ in began { break }
            release.signal()
            let prepared = await preparation
            XCTAssertTrue(prepared)
            try await development
        }
        XCTAssertEqual(rendered.withLock { $0 }, [3], "The first was prepared, and the second as Development began")
        XCTAssertEqual(reads.decodes["source-2.mov"], 1)
        _ = try await developing(film, in: copy)
        try await assertSameDevelopedFiles(film, in: copy)
    }

    /// Leaving the app: a clip stops, in its render or in its check, and goes on when the app is back.
    func testLeavingTheAppStopsTheCaptureBeingPreparedAndKeepsTheOnesBefore() async throws {
        let film = try film(CameraCatalog.super8HomeMovie, captures: 3)
        let copy = try copyOfTheStore()
        let processor = try FilmProcessor(root: root)
        for finished in 0...2 {
            for decode in 1...2 {
                let prepared = await whileHeld(atDecode: decode, { await processor.prepareNextCapture(filmID: film.id) }) {
                    processor.appLeftTheScreen()
                    await processor.suspendProcessing()
                }
                XCTAssertFalse(prepared)
                XCTAssertEqual(try preparedFiles(film).keys.sorted(), Array(1...3).prefix(finished).map { $0 })
                XCTAssertEqual(try unfinishedWork(film).filter { !$0.hasPrefix("Prepared/") }, [])
                let away = await processor.prepareNextCapture(filmID: film.id)
                XCTAssertFalse(away, "Nothing is prepared away from the screen")
                processor.appReturnedToTheScreen()
            }
            await assertPrepares(1, of: film, with: processor, upTo: 1)
        }
        let (rendered, _) = try await developing(film, in: root)
        XCTAssertEqual(rendered, [])
        _ = try await developing(film, in: copy)
        try await assertSameDevelopedFiles(film, in: copy)
    }

    /// ADR 0038: what was rendered as the app left the screen is not kept, as Development does not keep it, since iOS
    /// refuses graphics work there; also where the app is back before the render ends. A photo any other stop finds
    /// rendered is kept.
    func testNothingRenderedAcrossALeaveIsKeptAndAPhotoAnotherStopFindsFinishedIs() async throws {
        let clips = try film(CameraCatalog.super8HomeMovie, captures: 1)
        let processor = try FilmProcessor(root: root)
        _ = await MediaReads.during(atDecode: { number in
            guard number == 1 else { return }
            processor.appLeftTheScreen()
            processor.appReturnedToTheScreen()
        }) { await assertPrepares(0, of: clips, with: processor) }
        XCTAssertEqual(try unfinishedWork(clips), [])
        await assertPrepares(1, of: clips, with: processor)

        let photos = try film(CameraCatalog.disposable1990s, captures: 1)
        let root = try XCTUnwrap(root)
        do { _ = try await CapturePreparation.prepareNext(root: root, filmID: photos.id, hasLeft: { true }); XCTFail("Kept") }
        catch is CancellationError {}
        XCTAssertEqual(try unfinishedWork(photos), [])
        // The stop comes with the photo rendered.
        let stopped = Task {
            try await CapturePreparation.prepareNext(root: root, filmID: photos.id, hasLeft: {
                withUnsafeCurrentTask { $0?.cancel() }
                return false
            })
        }
        let kept = try await stopped.value
        XCTAssertTrue(kept)
        XCTAssertEqual(try preparedFiles(photos).keys.sorted(), [1])
    }

    /// The captain's condition, 2026-12-26: preparing gives way to the camera, so it runs at low priority. The render and
    /// the check of a clip run on the task that starts their decodes.
    func testPreparingRunsAtLowPriorityForACallerOfLowPriority() async throws {
        let film = try film(CameraCatalog.super8HomeMovie, captures: 1)
        let processor = try FilmProcessor(root: root)
        let priorities = Mutex<[TaskPriority]>([])
        let (ended, end) = AsyncStream<Bool>.makeStream()
        _ = await MediaReads.during(atDecode: { _ in priorities.withLock { $0.append(Task.currentPriority) } }) {
            // Waiting for the task itself would lift it to this test's priority.
            Task(priority: .utility) { end.yield(await processor.prepareNextCapture(filmID: film.id)) }
            for await prepared in ended { XCTAssertTrue(prepared); break }
        }
        let seen = priorities.withLock { $0 }
        XCTAssertFalse(seen.isEmpty)
        XCTAssertEqual(seen, seen.map { _ in .utility })
    }

    /// Prepared captures never cost the person the space a new capture needs (ADR 0038): given back, nothing of any Film is
    /// left, and Development, also one already running, makes the files it always did.
    func testGivingTheirSpaceBackLeavesNothingPreparedAndDevelopmentMakesTheSameFiles() async throws {
        let photos = try film(CameraCatalog.disposable1990s, captures: 3)
        let clips = try film(CameraCatalog.super8HomeMovie, captures: 2)
        let copy = try copyOfTheStore()
        let rendered = Mutex<[Int]>([])
        let again = Mutex<FilmProcessor?>(nil)
        let processor = try FilmProcessor(root: root, developmentObserver: { _, stage in
            if case .afterRendering(let sequence) = stage { rendered.withLock { $0.append(sequence) } }
            if case .afterPersistence(1) = stage { await again.withLock { $0 }?.removePreparedCaptures() }
        })
        await assertPrepares(3, of: photos, with: processor)
        await assertPrepares(1, of: clips, with: processor, upTo: 1)
        let prepared = await whileHeld(atDecode: 1, { await processor.prepareNextCapture(filmID: clips.id) }) {
            await processor.removePreparedCaptures()
        }
        XCTAssertFalse(prepared)
        XCTAssertEqual(try storedFiles().keys.filter { $0.hasPrefix("Work/") }, [])

        await assertPrepares(3, of: photos, with: processor)
        try repository.completeEarly(filmID: photos.id)
        again.withLock { $0 = processor }
        try await processor.develop(filmID: photos.id)
        XCTAssertEqual(rendered.withLock { $0 }, [2, 3], "The first was taken before the rest was given back")
        _ = try await developing(clips, in: root)
        for film in [photos, clips] {
            _ = try await developing(film, in: copy)
            try await assertSameDevelopedFiles(film, in: copy)
        }
    }

    /// The person who tapped Develop Film comes first: another Film's capture gives way, and none starts beside a
    /// Development, whose memory it would add to.
    func testAnotherFilmsCaptureGivesWayToTheTapAndNoneStartsBesideADevelopment() async throws {
        let clips = try film(CameraCatalog.super8HomeMovie, captures: 1)
        let (first, second) = (try film(CameraCatalog.disposable1990s, captures: 1), try film(CameraCatalog.disposable1990s, captures: 1))
        for film in [first, second] { try repository.completeEarly(filmID: film.id) }
        let again = Mutex<FilmProcessor?>(nil)
        let beside = Mutex<Bool?>(nil)
        let processor = try FilmProcessor(root: root, developmentObserver: { filmID, stage in
            guard filmID == second.id, stage == .afterAssignments, let processor = again.withLock({ $0 }) else { return }
            let started = await processor.prepareNextCapture(filmID: clips.id)
            beside.withLock { $0 = started }
        })
        again.withLock { $0 = processor }
        let prepared = await whileHeld(atDecode: 1, { await processor.prepareNextCapture(filmID: clips.id) }) {
            do { try await processor.develop(filmID: first.id) } catch { XCTFail("\(error)") }
        }
        XCTAssertFalse(prepared)
        try await processor.develop(filmID: second.id)
        XCTAssertEqual(beside.withLock { $0 }, false)
        await assertPrepares(1, of: clips, with: processor)
    }

    /// Nothing may record a developed file's hash and reveal it before a whole decode of it, and a prepared file's name is
    /// that record.
    func testAFileThatDoesNotDecodeWholeIsNotKept() async throws {
        for (camera, file, whole) in [(CameraCatalog.disposable1990s, "cut.jpg", photo!), (CameraCatalog.super8HomeMovie, "cut.mov", clip.data)] {
            let film = try film(camera, captures: 1)
            let cut = root.appendingPathComponent(file)
            try whole.prefix(whole.count / 2).write(to: cut)
            do {
                try await PreparedCaptures(rootURL: root, filmID: film.id).keep(cut, sequenceNumber: 1, origin: "origin", camera: camera)
                XCTFail("\(film.title) was kept")
            } catch {}
            XCTAssertEqual(try preparedFiles(film), [:], film.title)
        }
    }

    /// PRD 2.1 FR-08: Delete Film leaves no private file, whatever is being made as it is tapped.
    func testDeleteFilmLeavesNothingPreparedNorBeingPrepared() async throws {
        for decode in 1...2 {
            let film = try film(CameraCatalog.super8HomeMovie, captures: 2)
            let processor = try FilmProcessor(root: root)
            await assertPrepares(1, of: film, with: processor, upTo: 1)
            let prepared = await whileHeld(atDecode: decode, { await processor.prepareNextCapture(filmID: film.id) }) {
                do { try await processor.deleteFilm(filmID: film.id) } catch { XCTFail("\(error)") }
            }
            XCTAssertFalse(prepared)
            XCTAssertEqual(try storedFiles(), [:])
            XCTAssertFalse(FileManager.default.fileExists(atPath: folder(film).path))
        }
    }

    /// The Instant and Group Films keep their own ways, and a Film whose Development began is Development's.
    func testNothingIsPreparedForAnInstantAGroupFilmsRollOrAFilmThatIsDeveloping() async throws {
        let begun = try film(CameraCatalog.disposable1990s, captures: 1)
        try repository.completeEarly(filmID: begun.id)
        _ = try repository.beginDevelopment(filmID: begun.id)
        let roll = try repository.createFilm(camera: CameraCatalog.disposable1990s, title: "Roll", access: .groupRoll(eventID: "event"))
        let pack = try film(CameraCatalog.instant1970s, captures: 1)
        try repository.savePhotoCapture(filmID: roll.id, sourceData: photo)
        let processor = try FilmProcessor(root: root)
        for film in [begun, roll, pack] { await assertPrepares(0, of: film, with: processor) }
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("Work").path))
    }

    /// As where the iPhone is full: nothing is said, and Development does it.
    func testACaptureThatCannotBeKeptIsLeftToDevelopment() async throws {
        let film = try film(CameraCatalog.disposable1990s, captures: 2)
        let processor = try FilmProcessor(root: root)
        await assertPrepares(1, of: film, with: processor, upTo: 1)
        let prepared = folder(film).appendingPathComponent("Prepared")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: prepared.path)
        await assertPrepares(0, of: film, with: processor)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder(film).path), ["Prepared"])
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: prepared.path)
        let (rendered, _) = try await developing(film, in: root)
        XCTAssertEqual(rendered, [2])
    }

    // MARK: Films and their files

    private func film(_ camera: CameraPackage, stock: FilmStock? = nil, captures: Int) throws -> Film {
        let film = try repository.createFilm(camera: camera, title: "\(camera.id.rawValue) \(stock?.rawValue ?? "")",
                                             movieOrientation: camera.medium == .movie ? .landscape : nil, filmStock: stock)
        for _ in 0..<captures {
            if camera.medium == .photo { try repository.savePhotoCapture(filmID: film.id, sourceData: photo) }
            else { _ = try repository.saveMovieClip(filmID: film.id, sourceData: clip.data, durationSeconds: clip.seconds, orientation: .landscape) }
        }
        return try repository.film(id: film.id)
    }

    /// The store as it is now, elsewhere, whose Films are never prepared.
    private func copyOfTheStore() throws -> URL {
        let copy = root.deletingLastPathComponent().appendingPathComponent("Copy")
        try FileManager.default.copyItem(at: root, to: copy)
        return copy
    }

    private func folder(_ film: Film) -> URL { root.appendingPathComponent("Work/\(film.id)") }

    private func preparedFiles(_ film: Film) throws -> [Int: URL] {
        try FileManager.default.contentsOfDirectoryIfPresent(at: folder(film).appendingPathComponent("Prepared"))
            .reduce(into: [:]) { files, url in files[try XCTUnwrap(Int(url.lastPathComponent.prefix { $0 != "-" }))] = url }
    }

    private func alter(_ file: URL?, _ change: (inout Data) -> Void) throws {
        let file = try XCTUnwrap(file)
        var data = try Data(contentsOf: file)
        change(&data)
        try data.write(to: file)
    }

    /// Every file of the store by its path and content, but for the database's own.
    private func storedFiles() throws -> [String: String] {
        let paths = try XCTUnwrap(FileManager.default.subpathsOfDirectory(atPath: root.path))
        return try paths.filter { !$0.hasPrefix("film-store.sqlite") }.reduce(into: [:]) { files, path in
            let url = root.appendingPathComponent(path)
            if try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true { files[path] = sha256Hex(try Data(contentsOf: url)) }
        }
    }

    private func unfinishedWork(_ film: Film) throws -> [String] {
        try storedFiles().keys.filter { $0.hasPrefix("Work/\(film.id)/") }.map { String($0.dropFirst("Work/\(film.id)/".count)) }.sorted()
    }

    // MARK: Preparing and developing

    private func assertPrepares(_ expected: Int, of film: Film, with processor: FilmProcessor, upTo limit: Int = .max) async {
        var prepared = 0
        while prepared < limit, await processor.prepareNextCapture(filmID: film.id) { prepared += 1 }
        XCTAssertEqual(prepared, expected, film.title)
    }

    /// Runs `operation`, holding its decode number `decode` until `stop` has reached it.
    private func whileHeld(atDecode decode: Int, _ operation: () async -> Bool, _ stop: @escaping @Sendable () async -> Void) async -> Bool {
        let stopped = Mutex<Task<Void, Never>?>(nil)
        var result = false
        _ = await MediaReads.during(atDecode: { number in
            guard number == decode else { return }
            stopped.withLock { $0 = Task.detached { await stop() } }
            let deadline = ContinuousClock.now + .seconds(20)
            while !Task.isCancelled, ContinuousClock.now < deadline { usleep(1000) }
            XCTAssertTrue(Task.isCancelled, "The stop reached the capture being prepared")
        }) { result = await operation() }
        await stopped.withLock { $0 }?.value
        return result
    }

    /// Develops the Film in the store at `root` and returns the captures Development developed itself, and its reads.
    private func developing(_ film: Film, in root: URL, removingOriginals: Bool = false) async throws
        -> (rendered: [Int], reads: MediaReads.Counts) {
        let repository = try FilmRepository(rootURL: root)
        if try repository.film(id: film.id).completionState == .open { try repository.completeEarly(filmID: film.id) }
        if removingOriginals {
            for capture in film.captures {
                try repository.chooseOriginalExport(filmID: film.id, sequenceNumber: capture.sequenceNumber, export: false)
            }
        }
        let rendered = Mutex<[Int]>([])
        let processor = try FilmProcessor(root: root, developmentObserver: { _, stage in
            if case .afterRendering(let sequence) = stage { rendered.withLock { $0.append(sequence) } }
        })
        let reads = try await MediaReads.during { try await processor.develop(filmID: film.id) }
        return (rendered.withLock { $0 }, reads)
    }

    /// Photos byte for byte; clips and the Movie frame for frame, since two encodes of the same frames may differ as files.
    /// On a busy Mac they may differ in the frames read back too, from the sixth on, which these clips are too short for
    /// (`Evidence/NativeApp/clip-encoder-variance-102.md`).
    private func assertSameDevelopedFiles(_ film: Film, in copy: URL) async throws {
        let unprepared = try FilmRepository(rootURL: copy)
        XCTAssertEqual(try repository.film(id: film.id).developmentState, .developed, film.title)
        XCTAssertEqual(try repository.developmentRun(filmID: film.id), try unprepared.developmentRun(filmID: film.id), film.title)
        for capture in film.captures {
            let label = "\(film.title) \(capture.sequenceNumber)"
            let kind: StoredAsset.Kind = film.camera.medium == .photo ? .master : .clip
            let file = try repository.revealedAsset(filmID: film.id, sequenceNumber: capture.sequenceNumber, kind: kind).url
            let expected = try unprepared.revealedAsset(filmID: film.id, sequenceNumber: capture.sequenceNumber, kind: kind).url
            if kind == .master { XCTAssertEqual(try Data(contentsOf: file), try Data(contentsOf: expected), label) }
            else {
                let (frames, expectedFrames) = (try await frameDigests(file), try await frameDigests(expected))
                XCTAssertEqual(frames, expectedFrames, label)
            }
        }
        guard film.camera.medium == .movie else { return }
        let movie = try await frameDigests(repository.revealedAsset(filmID: film.id, sequenceNumber: 0, kind: .movie).url)
        let expected = try await frameDigests(unprepared.revealedAsset(filmID: film.id, sequenceNumber: 0, kind: .movie).url)
        XCTAssertEqual(movie, expected, film.title)
    }
}
