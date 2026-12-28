@preconcurrency import AVFoundation
import DevelopmentExitEvidence
import FilmDomain
import FilmPersistence
import FilmRuntime
import Foundation
import RenderCore
import RenderFixtures
import XCTest

@MainActor final class DevelopmentProcessExitTests: XCTestCase {
    func testEveryCameraAtEveryExistingDevelopmentBoundary() async throws {
        try XCTSkipUnless(NativePhotoRenderer.readsFilmTables, "Core Image cannot run the tetrahedral reader here")
        for camera in CameraID.allCases {
            for boundary in ExitBoundary.allCases {
                let fixture = try await Fixture(camera: camera, label: boundary.rawValue)
                let original = try await fixture.snapshot("prepared")
                let stopped = try exit(fixture, boundary: boundary)
                XCTAssertEqual(stopped.film.savedCaptureCount, 1)
                XCTAssertNotNil(stopped.assets["source-1"])
                if boundary == .beforeBegin { XCTAssertNil(stopped.run) }
                else { XCTAssertNotNil(stopped.run?.assignments[1]) }
                let persisted = [.afterPersistence, .beforeReveal, .beforeCleanup].contains(boundary)
                XCTAssertEqual(stopped.assets[fixture.developedKey] != nil, persisted)
                XCTAssertEqual(stopped.film.captures.first?.revealState, boundary == .beforeCleanup ? .revealed : .sealed)
                try fixture.repository.recover()
                let recovered = try await fixture.snapshot("recovered-before-resume")
                XCTAssertFalse(recovered.privateFiles.contains { $0.hasPrefix("Work/") })
                XCTAssertEqual(recovered.film, stopped.film)
                XCTAssertEqual(recovered.assets, stopped.assets)
                try await FilmProcessor(root: fixture.root).develop(filmID: fixture.film.id)
                let resumed = try await fixture.snapshot("resumed")
                assertPreserved(stopped, resumed)
                XCTAssertEqual(resumed.film.captures.map(\.id), original.film.captures.map(\.id))
                XCTAssertEqual(resumed.film.captures.map(\.savedAt), original.film.captures.map(\.savedAt))
                XCTAssertEqual(resumed.film.completionState, original.film.completionState)
                XCTAssertTrue(resumed.film.captures.allSatisfy { $0.revealState == .revealed })
                XCTAssertNil(resumed.assets["source-1"])
                XCTAssertNotNil(resumed.assets[fixture.developedKey])
                if camera == .instant1970s { XCTAssertEqual(resumed.film.completionState, .open) }
                if fixture.film.camera.medium == .movie { XCTAssertNotNil(resumed.assets["movie-0"]) }
                XCTAssertFalse(resumed.privateFiles.contains { $0.hasPrefix("Work/") })
                try await FilmProcessor(root: fixture.root).develop(filmID: fixture.film.id)
                let repeated = try await fixture.snapshot("repeated")
                XCTAssertEqual(repeated.film, resumed.film)
                XCTAssertEqual(repeated.run, resumed.run)
                XCTAssertEqual(repeated.assets.filter { !$0.key.hasPrefix("movie-") },
                               resumed.assets.filter { !$0.key.hasPrefix("movie-") })
                print("DEVELOPMENT_EXIT camera=\(camera) boundary=\(boundary) exit=81 recovered=1 evidence=\(fixture.directory.path)")
            }
        }
    }

    func testInstantSecondPrintExitPreservesFirstPrintAndOpenCapacity() async throws {
        let fixture = try await Fixture(camera: .instant1970s, label: "second-print")
        try await FilmProcessor(root: fixture.root).develop(filmID: fixture.film.id)
        let first = try await fixture.snapshot("first-revealed")
        try fixture.repository.savePhotoCapture(filmID: fixture.film.id, sourceData: fixture.photo)
        try fixture.repository.chooseOriginalExport(filmID: fixture.film.id, sequenceNumber: 2, export: false)
        let stopped = try exit(fixture, boundary: .beforeReveal, sequence: 2)
        XCTAssertEqual(stopped.film.captures.map(\.revealState), [.revealed, .sealed])
        XCTAssertEqual(stopped.assets["master-1"], first.assets["master-1"])
        try fixture.repository.recover()
        try await FilmProcessor(root: fixture.root).develop(filmID: fixture.film.id)
        let resumed = try await fixture.snapshot("resumed")
        assertPreserved(stopped, resumed)
        XCTAssertEqual(resumed.film.captures.map(\.revealState), [.revealed, .revealed])
        XCTAssertEqual(resumed.film.remainingExposures, 8)
        XCTAssertEqual(resumed.film.completionState, .open)
        XCTAssertFalse(resumed.assets.keys.contains { $0.hasPrefix("source-") })
        print("DEVELOPMENT_EXIT instant-second exit=81 evidence=\(fixture.directory.path)")
    }

    func testMovieDiscardExitRetiresOldAssemblyAndOnlySurvivingClipReturns() async throws {
        try XCTSkipUnless(NativePhotoRenderer.readsFilmTables, "Core Image cannot run the tetrahedral reader here")
        for camera in [CameraID.super8HomeMovie, .cinema16mm] {
            let fixture = try await Fixture(camera: camera, label: "discard-reassembly", count: 2)
            let owner = try FilmProcessor(root: fixture.root)
            try await owner.develop(filmID: fixture.film.id)
            let original = try await fixture.snapshot("original")
            let oldMovie = try fixture.repository.revealedAsset(filmID: fixture.film.id, sequenceNumber: 0, kind: .movie).url
            let stopped = try exit(fixture, boundary: .afterAssignments, operation: "discardFirst")
            XCTAssertFalse(FileManager.default.fileExists(atPath: oldMovie.path))
            XCTAssertEqual(stopped.film.discardedPlaceholderSequenceNumbers, [1])
            XCTAssertNil(stopped.assets["movie-0"])
            XCTAssertNil(stopped.assets["clip-1"])
            XCTAssertEqual(stopped.assets["clip-2"], original.assets["clip-2"])
            try fixture.repository.recover()
            try await FilmProcessor(root: fixture.root).develop(filmID: fixture.film.id)
            let resumed = try await fixture.snapshot("resumed")
            assertPreserved(stopped, resumed)
            XCTAssertEqual(resumed.film.discardedPlaceholderSequenceNumbers, [1])
            XCTAssertNil(resumed.assets["clip-1"])
            XCTAssertEqual(resumed.assets["clip-2"], original.assets["clip-2"])
            XCTAssertNotNil(resumed.assets["movie-0"])
            let output = try fixture.repository.revealedAsset(filmID: fixture.film.id, sequenceNumber: 0, kind: .movie)
            let verification = try await VerifiedMedia.movie(at: output.url)
            XCTAssertEqual(try XCTUnwrap(verification.durationSeconds), fixture.duration, accuracy: 0.01)
            XCTAssertEqual(resumed.film.consumedMovieSeconds, original.film.consumedMovieSeconds)
            print("DEVELOPMENT_EXIT discard camera=\(camera) exit=81 evidence=\(fixture.directory.path)")
        }
    }

    /// A clip's discard answers before its Movie is made again, so a kill can come between any two of its steps, and
    /// between two discards. PRD 2.1 FR-16: the next launch finds every clip left as it was, the discarded ones nowhere on
    /// the iPhone, and no half-made Movie, and Rebuild Movie makes the Movie of exactly the clips left.
    func testADiscardKilledAtEachStepKeepsTheOtherClipsAndLeavesNothingOfItsOwn() async throws {
        let boundaries: [ExitBoundary] = [.beforeBegin, .afterAssignments, .beforeReveal, .beforeCleanup]
        for point in DiscardExit.allCases.map(\.rawValue) + boundaries.map(\.rawValue) {
            let fixture = try await Fixture(camera: .super8HomeMovie, label: "discard-\(point)", count: 3, removesOriginals: false)
            let id = fixture.film.id
            try await FilmProcessor(root: fixture.root).develop(filmID: id)
            try fixture.repository.selectMovieSoundChoice(filmID: id, choice: .silent, asset: nil, verification: nil)
            try await FilmProcessor(root: fixture.root).develop(filmID: id)
            let original = try await fixture.snapshot("original")
            var bytes: [Int: [Data]] = [:]
            for sequence in 1...3 { bytes[sequence] = try fixture.bytes(ofClip: sequence) }
            XCTAssertEqual(try fixture.files(holding: bytes[1]![1]).count, 2, "The clip and the Movie hold its frames")

            let status = DiscardExit(rawValue: point) == nil ? try run(fixture, point, sequence: 1, operation: "discardFirst")
                : try run(fixture, point, sequence: 1, operation: "discard")
            XCTAssertEqual(status, 81, point)
            try fixture.repository.recover()

            let recovered = try await fixture.snapshot("recovered")
            // The second discard is recorded only from its own removal on.
            let gone = point == DiscardExit.beforeTheNextsFilesGo.rawValue ? [1, 2] : [1]
            let kept = [1, 2, 3].filter { !gone.contains($0) }
            XCTAssertEqual(recovered.film.discardedPlaceholderSequenceNumbers, gone, point)
            for sequence in gone {
                for piece in bytes[sequence]! { XCTAssertEqual(try fixture.files(holding: piece), [], "\(point), clip \(sequence)") }
            }
            for sequence in kept {
                for key in ["source-\(sequence)", "clip-\(sequence)"] {
                    XCTAssertEqual(recovered.assets[key], original.assets[key], "\(point), \(key)")
                }
            }
            XCTAssertEqual(recovered.film.captures.map(\.id), original.film.captures.map(\.id), point)
            XCTAssertEqual(recovered.film.title, original.film.title, point)
            XCTAssertEqual(recovered.film.movieOrientation, original.film.movieOrientation, point)
            XCTAssertEqual(try fixture.repository.movieSoundChoice(filmID: id), .silent, point)
            XCTAssertEqual(recovered.privateFiles.filter { $0.hasPrefix("Work/") || $0.hasPrefix("Temp/") || $0.hasPrefix("Staging/") }, [], point)
            // A Movie recorded by then is whole; otherwise the Film screen offers Rebuild Movie.
            let isRecorded = [ExitBoundary.beforeReveal, .beforeCleanup].map(\.rawValue).contains(point)
            XCTAssertEqual(recovered.assets["movie-0"] != nil, isRecorded, point)
            if isRecorded { try await assertMovie(fixture, holds: kept, point) }

            try await FilmProcessor(root: fixture.root).develop(filmID: id)
            try await assertMovie(fixture, holds: kept, point)
            print("DEVELOPMENT_EXIT discard point=\(point) exit=81 discarded=\(gone) movie=\(isRecorded ? "recorded" : "rebuilt") evidence=\(fixture.directory.path)")
        }
    }

    /// The Movie plays these clips' frames, one after another, and no other's.
    private func assertMovie(_ fixture: Fixture, holds sequences: [Int], _ message: String) async throws {
        var frames: [Data] = []
        for sequence in sequences {
            frames += try await fixture.frames(fixture.repository.revealedAsset(filmID: fixture.film.id, sequenceNumber: sequence, kind: .clip).url)
        }
        let movie = try fixture.repository.revealedAsset(filmID: fixture.film.id, sequenceNumber: 0, kind: .movie).url
        let shown = try await fixture.frames(movie)
        XCTAssertFalse(frames.isEmpty)
        XCTAssertTrue(shown == frames, "\(message): \(shown.count) frames are not the \(frames.count) of clips \(sequences)")
    }

    private func exit(_ fixture: Fixture, boundary: ExitBoundary, sequence: Int = 1,
                      operation: String = "develop") throws -> DevelopmentExitSnapshot {
        XCTAssertEqual(try run(fixture, boundary.rawValue, sequence: sequence, operation: operation), 81)
        let snapshot = try JSONDecoder().decode(DevelopmentExitSnapshot.self,
            from: Data(contentsOf: fixture.directory.appendingPathComponent("at-exit.json")))
        XCTAssertNotEqual(snapshot.process, ProcessInfo.processInfo.processIdentifier)
        return snapshot
    }

    /// The worker's exit status. Its temporary folder is the fixture's, so a file it leaves there is found too.
    private func run(_ fixture: Fixture, _ point: String, sequence: Int, operation: String) throws -> Int32 {
        let executable = Bundle(for: Self.self).bundleURL.deletingLastPathComponent().appendingPathComponent("DevelopmentExitWorker")
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: executable.path))
        let child = Process(); child.executableURL = executable
        child.arguments = [fixture.directory.path, fixture.film.id.uuidString, point, String(sequence), operation]
        let temporary = fixture.directory.appendingPathComponent("Temporary", isDirectory: true)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
        child.environment = ProcessInfo.processInfo.environment.merging(["TMPDIR": temporary.path + "/"]) { $1 }
        try child.run(); child.waitUntilExit()
        XCTAssertEqual(child.terminationReason, .exit)
        return child.terminationStatus
    }

    private func assertPreserved(_ before: DevelopmentExitSnapshot, _ after: DevelopmentExitSnapshot,
                                 file: StaticString = #filePath, line: UInt = #line) {
        if let run = before.run {
            XCTAssertEqual(after.run?.assignments, run.assignments, file: file, line: line)
            XCTAssertEqual(after.run?.treatmentVersion, run.treatmentVersion, file: file, line: line)
        }
        for (key, hash) in before.assets where key.hasPrefix("master-") || key.hasPrefix("clip-") {
            XCTAssertEqual(after.assets[key], hash, file: file, line: line)
        }
        XCTAssertEqual(after.film.captures.map(\.id), before.film.captures.map(\.id), file: file, line: line)
        XCTAssertEqual(after.film.consumedMovieSeconds, before.film.consumedMovieSeconds, file: file, line: line)
        XCTAssertEqual(after.film.movieOrientation, before.film.movieOrientation, file: file, line: line)
    }

    @MainActor private struct Fixture {
        let directory: URL
        let root: URL
        let repository: FilmRepository
        let film: Film
        let photo: Data
        let duration: Double
        var developedKey: String { film.camera.medium == .photo ? "master-1" : "clip-1" }

        /// - Parameter removesOriginals: whether the originals go after Development. Otherwise no choice is recorded, and
        ///   each clip is generated at a size of its own, so its original's bytes are no other's.
        init(camera: CameraID, label: String, count: Int = 1, removesOriginals: Bool = true) async throws {
            directory = FileManager.default.temporaryDirectory.appendingPathComponent("DevelopmentProcessExit/\(camera)-\(label)-\(UUID())")
            root = directory.appendingPathComponent("App")
            let fixtures = directory.appendingPathComponent("Fixtures")
            var settings = RenderFixtureSettings.defaultExperimental
            settings.photoWidth = 160; settings.photoHeight = 120
            settings.movieWidth = 160; settings.movieHeight = 120; settings.movieDurationSeconds = 0.16
            let generated = try await RenderFixtureGenerator.writeFixtures(outputDirectory: fixtures, settings: settings)
            photo = try Data(contentsOf: fixtures.appendingPathComponent("synthetic-developed-photo.jpg"))
            duration = generated.movie.durationSeconds
            repository = try FilmRepository(rootURL: root)
            let camera = CameraCatalog.package(for: camera)
            film = try repository.createFilm(camera: camera, title: "Synthetic process exit", movieOrientation: camera.medium == .movie ? .portrait : nil, filmStock: camera.defaultFilmStock, access: .subscription)
            for sequence in 1...count {
                let date = Date(timeIntervalSince1970: 1_790_880_000 + Double(sequence))
                if camera.medium == .photo { try repository.savePhotoCapture(filmID: film.id, sourceData: photo, savedAt: date) }
                else {
                    if !removesOriginals {
                        settings.movieWidth = 160 + 16 * sequence
                        _ = try await RenderFixtureGenerator.writeFixtures(outputDirectory: fixtures, settings: settings)
                    }
                    try repository.saveMovieClip(filmID: film.id, sourceData: Data(contentsOf: fixtures.appendingPathComponent("synthetic-developed-movie.mov")),
                        durationSeconds: duration, orientation: .landscape, savedAt: date)
                }
            }
            if camera.revealRule != .instantPerExposure { try repository.completeEarly(filmID: film.id) }
            for sequence in 1...count where removesOriginals {
                try repository.chooseOriginalExport(filmID: film.id, sequenceNumber: sequence, export: false)
            }
            print("DEVELOPMENT_EXIT_PREPARED \(directory.path)")
        }

        /// A piece of the middle of a clip's original, and one of its Developed Clip's frames, which its Movie holds too.
        func bytes(ofClip sequence: Int) throws -> [Data] {
            try [StoredAsset.Kind.source, .clip].map { kind in
                let data = try Data(contentsOf: repository.revealedAsset(filmID: film.id, sequenceNumber: sequence, kind: kind).url)
                return data.subdata(in: data.count / 2 ..< data.count / 2 + 64)
            }
        }

        /// The files of the app and of the worker's temporary folder that hold these bytes.
        func files(holding bytes: Data) throws -> [String] {
            try [root, directory.appendingPathComponent("Temporary")].flatMap { folder -> [String] in
                guard let found = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey]) else { return [] }
                return try found.compactMap { $0 as? URL }
                    .filter { try $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true }
                    .filter { try Data(contentsOf: $0).range(of: bytes) != nil }
                    .map(\.lastPathComponent)
            }
        }

        /// A movie's picture as its samples are stored, undecoded.
        func frames(_ url: URL) async throws -> [Data] {
            let asset = AVURLAsset(url: url)
            let track = try await asset.loadTracks(withMediaType: .video).first
            let reader = try AVAssetReader(asset: asset)
            let output = AVAssetReaderTrackOutput(track: try XCTUnwrap(track), outputSettings: nil)
            reader.add(output)
            XCTAssertTrue(reader.startReading())
            var frames: [Data] = []
            while let sample = output.copyNextSampleBuffer() {
                guard let block = sample.dataBuffer, block.dataLength > 0 else { continue }
                frames.append(try block.dataBytes())
            }
            XCTAssertEqual(reader.status, .completed)
            return frames
        }

        func snapshot(_ name: String) async throws -> DevelopmentExitSnapshot {
            let value = try await DevelopmentExitSnapshot.read(root: root, filmID: film.id)
            try value.persist(to: directory.appendingPathComponent("\(name).json"))
            return value
        }
    }
}
