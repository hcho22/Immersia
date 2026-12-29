@preconcurrency import AVFoundation
import FilmDomain
@testable import FilmPersistence
import FilmRuntime
import Foundation
import NativeAdapters
import RenderCore
import XCTest

/// Changing a developed Movie, by its sound or by a discarded clip, makes it again from the same Developed Clips. It used
/// to decode every clip and then the whole new Movie, 11 to 16 s for a full Super 8 Film
/// (`Evidence/NativeApp/movie-change-137.md`). Now the clips' recorded hashes and the Movie's own frames prove it, and a
/// decode of the whole Movie, as before, wherever they do not.
final class MovieChangeTests: XCTestCase {
    func testAMovieChangeDecodesOnlyTheNewMoviesSound() async throws {
        let made = try await DevelopedMovie()
        defer { made.remove() }
        let onlyItsSound = ["assembled.mov": 1]

        var decodes = try await MediaReads.during { try await made.choose(.silent) }.decodes
        XCTAssertEqual(decodes, [:], "To Silent")
        try await made.assertMovieIs(clips: [1, 2, 3, 4], sound: false)

        decodes = try await MediaReads.during { try await made.choose(.recordedSound) }.decodes
        XCTAssertEqual(decodes, onlyItsSound, "Back to the recorded sound")
        try await made.assertMovieIs(clips: [1, 2, 3, 4], sound: true)

        for (discarded, kept) in [(2, [1, 3, 4]), (1, [3, 4]), (4, [3])] {
            decodes = try await MediaReads.during { try await made.processor.discard(filmID: made.film.id, sequence: discarded)?.value }.decodes
            XCTAssertEqual(decodes, onlyItsSound, "Discarding clip \(discarded)")
            try await made.assertMovieIs(clips: kept, sound: true)
        }
    }

    /// A Film's first Development decodes all it reveals (`AGENTS.md`: a Developed Clip is revealed only after a whole
    /// decode), and its Movie too, since originals may go on that proof (PRD 2.1 FR-08).
    func testAFirstDevelopmentDecodesEveryClipAndTheMovie() async throws {
        MediaReads.reset()
        let made = try await DevelopedMovie()
        defer { made.remove() }
        let decodes = MediaReads.counts.decodes
        for file in try made.clips([1, 2, 3, 4]).map(\.url.lastPathComponent) + ["assembled.mov"] {
            XCTAssertEqual(decodes[file], 2, "The picture and the sound of \(file)")
        }
        try await made.assertMovieIs(clips: [1, 2, 3, 4], sound: true)
    }

    /// The Movie's proof stopped at each file it reads, as when the app leaves the screen: no Movie is recorded, the
    /// discarded clip stays gone (PRD 2.1 FR-16), and the next Development makes the Movie.
    func testADiscardStoppedWhileItsMovieIsProvenRecordsNothingAndFinishesLater() async throws {
        let made = try await DevelopedMovie()
        defer { made.remove() }
        let id = made.film.id, processor = made.processor
        let discarded = try made.clips([2])[0].url
        // The new Movie and the three clips it is compared with.
        for stop in 1...4 {
            MediaReads.reset(atStoredRead: { if $0 == stop { withUnsafeCurrentTask { $0?.cancel() } } })
            let change = Task {
                if stop == 1 { try await processor.discard(filmID: id, sequence: 2)?.value } else { try await processor.develop(filmID: id) }
            }
            let result = await change.result
            XCTAssertThrowsError(try result.get()) { XCTAssertTrue($0 is CancellationError, "\($0)") }
            XCTAssertEqual(MediaReads.counts.decodes, [:], "It stopped where it was reached, before a decode")
            XCTAssertNil(try made.repository.mediaAsset(filmID: id, sequenceNumber: 0, kind: .movie))
            XCTAssertFalse(try FileManager.default.itemExists(at: discarded))
        }
        MediaReads.reset()
        // The app's next launch.
        try made.repository.recover()
        try await FilmProcessor(root: made.root).develop(filmID: id)
        try await made.assertMovieIs(clips: [1, 3, 4], sound: true)
    }

    /// A clip whose file is no longer the one its record names is decoded, as before, and then refused for its bytes.
    func testAMovieIsNotMadeOfAClipChangedOnDisk() async throws {
        let made = try await DevelopedMovie()
        defer { made.remove() }
        let clip = try made.clips([2])[0].url
        let whole = try Data(contentsOf: clip)
        var changed = whole
        // The name of the empty box ahead of the frames, which no player reads: the clip still decodes.
        XCTAssertEqual(String(decoding: whole[24..<28], as: UTF8.self), "wide")
        changed[27] ^= 0xff
        try changed.write(to: clip)
        MediaReads.reset()
        do { try await made.choose(.silent); XCTFail("A changed clip made a Movie") }
        catch { XCTAssertEqual(error as? PersistenceError, .clipChecksumMismatch(2)) }
        XCTAssertEqual(MediaReads.counts.decodes, ["clip-2.mov": 2, "assembled.mov": 1])
        XCTAssertNil(try made.repository.mediaAsset(filmID: made.film.id, sequenceNumber: 0, kind: .movie))

        try whole.write(to: clip)
        try await made.processor.develop(filmID: made.film.id)
        try await made.assertMovieIs(clips: [1, 2, 3, 4], sound: false)
    }

    // MARK: The rebuild after a discard

    /// A discard once held the Film until its Movie was made again, 1.4 s for a full Super 8 Film of 200 clips. The person
    /// waits for the removal alone (PRD 2.1 FR-16), so it answers with the rebuild still running, and by then the clip
    /// and the Movie that held it are gone from the iPhone. The Film refuses what would touch that Movie until it is back.
    func testADiscardAnswersWithItsClipGoneAndItsMovieStillToMake() async throws {
        let made = try await DevelopedMovie()
        defer { made.remove() }
        let id = made.film.id, hold = Hold(id, at: .beforeBegin)
        let processor = try FilmProcessor(root: made.root, developmentObserver: { try await hold.observe($0, $1) })
        let gone = try [(2, StoredAsset.Kind.source), (2, .clip), (0, .movie)].map {
            try made.repository.revealedAsset(filmID: id, sequenceNumber: $0, kind: $1).url.lastPathComponent
        }
        let kept = try made.files(under: "Media").filter { !gone.contains($0) }
        XCTAssertEqual(kept.count, 6, "The original and the Developed Clip of each clip left")

        let started = try await whileHeld(hold) { try await processor.discard(filmID: id, sequence: 2) }
        let rebuild = try XCTUnwrap(started, "The clips left make a Movie")
        let visits = await hold.visits
        XCTAssertFalse(visits.contains(.beforeRevealOrCleanup(.filmReveal)), "The Movie is still to make")
        XCTAssertEqual(try made.repository.film(id: id).discardedPlaceholderSequenceNumbers, [2])
        XCTAssertEqual(try made.files(under: "Media"), kept)
        XCTAssertEqual(try made.files(under: "Staging") + made.files(under: "Work"), [])

        do {
            try await whileHeld(hold) { try await processor.selectMovieSound(filmID: id, choice: .silent, assetID: nil, catalog: nil) }
            XCTFail("A sound change ran beside the rebuild")
        } catch { XCTAssertEqual(error as? PersistenceError, .operationInProgress) }
        let coordinator = PhotoExportCoordinator(authorizer: UnreachedPhotos(), writer: UnreachedPhotos())
        do {
            try await processor.export(filmID: id, sequences: [1, 3, 4], originals: false, coordinator: coordinator)
            XCTFail("An export ran beside the rebuild")
        } catch { XCTAssertEqual(error as? PersistenceError, .operationInProgress) }

        await hold.letGo()
        try await rebuild.value
        try await made.assertMovieIs(clips: [1, 3, 4], sound: true)
    }

    /// Each discard stops the rebuild before it, so ten in a row make one Movie, not ten, of exactly the clips left. The
    /// last clip leaves none to make.
    func testTenDiscardsInARowMakeOneMovieOfTheClipsLeft() async throws {
        let made = try await DevelopedMovie(clipSeconds: Array(repeating: 0.1, count: 12))
        defer { made.remove() }
        let id = made.film.id, hold = Hold(id, at: .afterAssignments)
        let processor = try FilmProcessor(root: made.root, developmentObserver: { try await hold.observe($0, $1) })
        var rebuilds: [Task<Void, Error>] = []
        for sequence in [5, 1, 12, 7, 2, 9, 3, 10, 6, 11] {
            let started = try await whileHeld(hold) { try await processor.discard(filmID: id, sequence: sequence) }
            rebuilds.append(try XCTUnwrap(started))
        }
        await hold.letGo()
        for rebuild in rebuilds.dropLast() {
            let result = await rebuild.result
            XCTAssertThrowsError(try result.get()) { XCTAssertTrue($0 is CancellationError, "\($0)") }
        }
        try await rebuilds.last?.value
        let visits = await hold.visits
        XCTAssertEqual(visits.filter { $0 == .beforeRevealOrCleanup(.filmReveal) }.count, 1, "One Movie is recorded")
        try await made.assertMovieIs(clips: [4, 8], sound: true)

        try await processor.discard(filmID: id, sequence: 4)
        let none = try await processor.discard(filmID: id, sequence: 8)
        XCTAssertNil(none, "No clip is left to make a Movie of")
        XCTAssertEqual(try made.files(under: "Media"), [])
    }

    /// A stopped rebuild ends in its own time, since AVFoundation goes on with a Movie it is writing. The next discard waits
    /// for that end before it takes the Film's unfinished work, so the rebuild ends as stopped (PRD 2.1 FR-16) and never
    /// fails for a file that went from under it.
    func testTheNextDiscardWaitsForTheEndOfTheRebuildItStops() async throws {
        let made = try await DevelopedMovie()
        defer { made.remove() }
        let id = made.film.id, slow = SlowToStop(filesIn: made.root.appendingPathComponent("Work/\(id)"))
        let processor = try FilmProcessor(root: made.root, developmentObserver: { try await slow.observe($1) })
        let first = try await processor.discard(filmID: id, sequence: 1)
        try await slow.waitForItsMovie()
        let next = try await processor.discard(filmID: id, sequence: 2)
        let end = await slow.end
        XCTAssertEqual(end, .withItsMovieStillThere, "The discard answers after the rebuild it stopped has ended")
        let result = await first?.result
        XCTAssertThrowsError(try result?.get()) { XCTAssertTrue($0 is CancellationError, "\($0)") }
        try await next?.value
        try await made.assertMovieIs(clips: [3, 4], sound: true)
    }

    /// The rebuild a discard stops ends in its own time, after the next one holds the Film. Its end must not free the Film,
    /// or a sound change could run beside the rebuild that is still making the Movie.
    func testAStoppedRebuildDoesNotFreeTheFilmTheNextOneHolds() async throws {
        let made = try await DevelopedMovie()
        defer { made.remove() }
        let id = made.film.id, hold = Hold(id, at: .afterAssignments)
        let processor = try FilmProcessor(root: made.root, developmentObserver: { try await hold.observe($0, $1) })
        // Its follower takes its turn on the processor behind the next discard's.
        let first = try await Task(priority: .background) { try await processor.discard(filmID: id, sequence: 1) }.value
        let next = try await Task(priority: .high) { try await processor.discard(filmID: id, sequence: 2) }.value
        _ = await first?.result
        do {
            try await whileHeld(hold) { try await processor.selectMovieSound(filmID: id, choice: .silent, assetID: nil, catalog: nil) }
            XCTFail("The stopped rebuild freed the Film")
        } catch { XCTAssertEqual(error as? PersistenceError, .operationInProgress) }
        await hold.letGo()
        try await next?.value
        try await made.assertMovieIs(clips: [3, 4], sound: true)
    }

    /// Leaving the screen stops the rebuild as it stops Rebuild Movie (`suspendProcessing`), also one whose discard ends
    /// once the app has left. No Movie is recorded and the next Development makes it.
    func testARebuildStopsWhenTheAppLeavesTheScreen() async throws {
        let made = try await DevelopedMovie()
        defer { made.remove() }
        let id = made.film.id, hold = Hold(id, at: .afterAssignments)
        let processor = try FilmProcessor(root: made.root, developmentObserver: { try await hold.observe($0, $1) })
        func assertStopped(_ rebuild: Task<Void, Error>?, line: UInt = #line) async throws {
            let result = try await whileHeld(hold) { await rebuild?.result }
            XCTAssertThrowsError(try result?.get(), line: line) { XCTAssertTrue($0 is DevelopmentSuspended, "\($0)", line: line) }
            XCTAssertFalse(try made.repository.assembledMovieExists(filmID: id), line: line)
            XCTAssertEqual(try made.files(under: "Work"), [], line: line)
        }
        let rebuild = try await processor.discard(filmID: id, sequence: 1)
        processor.appLeftTheScreen()
        await processor.suspendProcessing()
        try await assertStopped(rebuild)

        try await assertStopped(try await processor.discard(filmID: id, sequence: 2))

        processor.appReturnedToTheScreen()
        await hold.letGo()
        try await processor.develop(filmID: id)
        try await made.assertMovieIs(clips: [3, 4], sound: true)
    }

    /// Delete Film stops the rebuild and leaves nothing of the Film (PRD 2.1 FR-16).
    func testDeleteFilmStopsTheRebuildAndLeavesNothing() async throws {
        let made = try await DevelopedMovie()
        defer { made.remove() }
        let id = made.film.id, hold = Hold(id, at: .afterAssignments)
        let processor = try FilmProcessor(root: made.root, developmentObserver: { try await hold.observe($0, $1) })
        let rebuild = try await processor.discard(filmID: id, sequence: 1)
        try await whileHeld(hold) { try await processor.deleteFilm(filmID: id) }
        let result = await rebuild?.result
        XCTAssertThrowsError(try result?.get()) { XCTAssertTrue($0 is CancellationError, "\($0)") }
        XCTAssertEqual(try ["Media", "Staging", "Work", "Temp"].flatMap(made.files(under:)), [])
        XCTAssertTrue(try made.repository.allFilms().isEmpty)
    }

    /// A file that cannot be removed fails the discard, as before, and starts no rebuild. The clip never comes back: its
    /// file goes at the next launch and the Movie is made of the others (PRD 2.1 FR-16).
    func testADiscardThatCannotRemoveItsFileFailsAndMakesNoMovie() async throws {
        let made = try await DevelopedMovie()
        defer { made.remove() }
        let id = made.film.id, hold = Hold(id, at: .afterAssignments)
        let processor = try FilmProcessor(root: made.root, developmentObserver: { try await hold.observe($0, $1) })
        let clip = try made.clips([2])[0].url
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: clip.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: clip.path) }
        do { try await processor.discard(filmID: id, sequence: 2); XCTFail("The discard succeeded with its file still there") }
        catch let error as CocoaError { XCTAssertEqual(error.code, .fileWriteNoPermission) }
        let visits = await hold.visits
        XCTAssertEqual(visits, [], "No rebuild starts")
        XCTAssertEqual(try made.repository.film(id: id).discardedPlaceholderSequenceNumbers, [2])
        XCTAssertThrowsError(try made.repository.revealedAsset(filmID: id, sequenceNumber: 2, kind: .clip))
        XCTAssertFalse(try made.repository.assembledMovieExists(filmID: id))

        try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: clip.path)
        try made.repository.recover()
        XCTAssertFalse(try FileManager.default.itemExists(at: clip))
        await hold.letGo()
        try await processor.develop(filmID: id)
        try await made.assertMovieIs(clips: [1, 3, 4], sound: true)
    }

    /// The rebuild is its own Film's alone: another Film develops beside it, and captures are prepared only once it ends,
    /// as beside any Development.
    func testARebuildHoldsNoOtherFilm() async throws {
        let made = try await DevelopedMovie()
        defer { made.remove() }
        let id = made.film.id, hold = Hold(id, at: .afterAssignments)
        let processor = try FilmProcessor(root: made.root, developmentObserver: { try await hold.observe($0, $1) })
        let clip = try Data(contentsOf: made.clips([4])[0].url)
        func film(_ title: String) throws -> UUID {
            let film = try made.repository.createFilm(camera: CameraCatalog.super8HomeMovie, title: title, movieOrientation: .landscape)
            try made.repository.saveMovieClip(filmID: film.id, sourceData: clip, durationSeconds: 0.3, orientation: .landscape)
            return film.id
        }
        let other = try film("Other"), shooting = try film("Shooting")
        try made.repository.completeEarly(filmID: other)

        let rebuild = try await processor.discard(filmID: id, sequence: 1)
        try await processor.develop(filmID: other)
        XCTAssertTrue(try made.repository.assembledMovieExists(filmID: other))
        let beside = await processor.prepareNextCapture(filmID: shooting)
        XCTAssertFalse(beside, "A capture is not prepared beside the rebuild")
        await hold.letGo()
        try await rebuild?.value
        let after = await processor.prepareNextCapture(filmID: shooting)
        XCTAssertTrue(after)
    }

    /// What `work` gives while `hold` keeps a rebuild from ending. Work that waits for a Movie would never end, so after 20
    /// seconds the rebuild is let go and the test fails.
    private func whileHeld<Value>(_ hold: Hold, _ work: () async throws -> Value) async throws -> Value {
        let overdue = Task {
            try await Task.sleep(for: .seconds(20))
            XCTFail("It waits for a Movie")
            await hold.letGo()
        }
        defer { overdue.cancel() }
        return try await work()
    }

    /// A Movie the comparison does not prove gets the answer of a whole decode, as before: it is not damaged for being
    /// other than its clips, and damage is refused where the decoder meets it.
    func testAMovieThatIsNotItsClipsIsDecodedWhole() async throws {
        let made = try await DevelopedMovie()
        defer { made.remove() }
        let clips = try made.clips([1, 2, 3])
        var proofs: [VerifiedMedia] = []
        for clip in clips { proofs.append(try await VerifiedMedia.movie(at: clip.url, allowsAudio: true)) }
        let lengths = proofs.map(\.decodedFrameCount), all = lengths.reduce(0, +)
        func assembled(_ order: [Int], sound: Bool = true) async throws -> URL {
            let url = made.root.appendingPathComponent("\(UUID()).mov")
            try await NativeMovieRenderer.assemble(clips: order.map { clips[$0 - 1].url }, destination: url, includeRecordedSound: sound)
            return url
        }
        func framesDecoded(_ movie: URL, proofs: [VerifiedMedia]) async throws -> Int {
            try await VerifiedMedia.assembledMovie(at: movie, from: clips, proofs: proofs, allowsAudio: true).decodedFrameCount
        }
        let movie = try await assembled([1, 2, 3]), silent = try await assembled([1, 2, 3], sound: false)
        let tone = made.root.appendingPathComponent("tone.wav"), scored = made.root.appendingPathComponent("scored.mov")
        try RecordedSound.wave(seconds: 0.31).write(to: tone)
        try await NativeMovieRenderer.assemble(clips: clips.map(\.url), destination: scored, soundtrack: tone)
        for whole in [movie, silent, scored, try await copy(of: silent) { $0 }] {
            let decoded = try await framesDecoded(whole, proofs: proofs)
            XCTAssertEqual(decoded, 0, "The clips prove the Movie made of them")
        }

        // The first clip's sound is longer than its picture, and a decoder fills the gap it leaves with one picture more.
        let gap = 1
        let withoutAProof = try await framesDecoded(movie, proofs: [proofs[0], proofs[2]])
        XCTAssertEqual(withoutAProof, all + gap, "A clip that is not proven")
        let step = CMTime(value: 1, timescale: 600)
        for (name, other, frames) in [
            ("two clips swapped", try await assembled([2, 1, 3]), all + gap),
            ("a clip missing", try await assembled([1, 2]), lengths[0] + lengths[1] + gap),
            ("a clip twice", try await assembled([1, 2, 3, 3]), all + lengths[2] + gap),
            ("a frame missing", try await copy(of: silent) { $0.enumerated().filter { $0.offset != 4 }.map(\.element) }, all - 1),
            ("a frame twice", try await copy(of: silent) {
                try $0.prefix(5) + [$0[4].moved(by: step)] + $0.dropFirst(5)
            }, all + 1),
            ("a frame late", try await copy(of: silent) {
                try $0.prefix(4) + [$0[4].moved(by: step)] + $0.dropFirst(5)
            }, all)
        ] {
            let decoded = try await framesDecoded(other, proofs: proofs)
            XCTAssertEqual(decoded, frames, name)
        }

        let copied = try Data(contentsOf: try await copy(of: silent) { $0 }), recorded = try Data(contentsOf: movie)
        let frame = try await compressedSamples(of: clips[1].url)[3].bytes
        let packets = try await compressedSamples(of: movie, .audio)[1].bytes
        var flipped = copied, noise = recorded
        flipped[try XCTUnwrap(copied.range(of: frame)).lowerBound + 4] ^= 0xff
        noise.replaceSubrange(try XCTUnwrap(recorded.range(of: packets)), with: Data(count: packets.count))
        let damaged = made.root.appendingPathComponent("damaged.mov")
        try flipped.write(to: damaged)
        // Not every decoder refuses such a byte: the iOS simulator's draws over it.
        let asked = await MediaReads.during { _ = try? await framesDecoded(damaged, proofs: proofs) }.decodes
        XCTAssertEqual(asked, ["damaged.mov": 1], "A byte of a frame changed")
        for (name, bytes, stage) in [("a file that ends early", copied.prefix(copied.count * 3 / 4), .picture),
                                     ("sound overwritten", noise, .sound)] as [(String, Data, MediaReadFailure.Stage)] {
            try bytes.write(to: damaged)
            do { _ = try await framesDecoded(damaged, proofs: proofs); XCTFail("\(name) was taken for whole") }
            catch let PersistenceError.unreadableMedia(failure) { XCTAssertEqual(failure.stage, stage, name) }
        }
    }

    /// The comparison has several parts, and each of these Movies is one that a single part alone turns away: without that
    /// part it would be recorded as proven, though not every one of them plays as its clips do. A whole decode answers for
    /// each instead (`AGENTS.md`: a developed file is recorded only once it is proven to decode whole).
    func testAMovieThatHoldsItsClipsFramesInAnotherWayIsDecodedWhole() async throws {
        let made = try await DevelopedMovie()
        defer { made.remove() }
        let clips = try made.clips([1, 2, 3])
        var proofs: [VerifiedMedia] = []
        for clip in clips { proofs.append(try await VerifiedMedia.movie(at: clip.url, allowsAudio: true)) }
        func assembled(_ clips: [StoredMediaAsset]) async throws -> URL {
            let url = made.root.appendingPathComponent("\(UUID()).mov")
            try await NativeMovieRenderer.assemble(clips: clips.map(\.url), destination: url)
            return url
        }
        func assertIsDecoded(_ movie: URL, from clips: [StoredMediaAsset], _ name: String) async {
            let decodes = await MediaReads.during {
                _ = try? await VerifiedMedia.assembledMovie(at: movie, from: clips, proofs: proofs, allowsAudio: false)
            }.decodes
            XCTAssertEqual(decodes, [movie.lastPathComponent: 1], name)
        }
        let movie = try await assembled(clips)
        let first = proofs[0].decodedFrameCount, second = first..<first + proofs[1].decodedFrameCount
        let threeSteps = CMTime(value: 3, timescale: 600), oneStep = CMTime(value: 1, timescale: 600)
        let end = try await AVURLAsset(url: movie).load(.duration)

        await assertIsDecoded(try await copy(of: movie) {
            try $0.enumerated().map { second.contains($0.offset) ? try $0.element.moved(by: threeSteps) : $0.element }
        }, from: clips, "A clip that plays late")
        await assertIsDecoded(try await copy(of: movie, longer: CMTime(value: 1, timescale: 1)) { $0 },
                              from: clips, "The last frame held for a second")
        await assertIsDecoded(try await copy(of: movie) {
            let last = try XCTUnwrap($0.last)
            return $0 + [try last.moved(by: end - oneStep - last.presentationTimeStamp)]
        }, from: clips, "A frame more, in the time of the last one")
        await assertIsDecoded(try await withoutThePicture(at: 1, of: clips, in: made.root), from: clips, "A frame that is not shown")
        await assertIsDecoded(try await copy(of: movie) {
            $0[4].markAsKeyFrame()
            return $0
        }, from: clips, "A frame marked as a key frame")

        var settings = try Data(contentsOf: try await copy(of: movie) { $0 })
        // The first byte of the sequence parameter set, behind the box's six bytes ahead of it and its length.
        settings[try XCTUnwrap(settings.range(of: Data("avcC".utf8))).upperBound + 8] ^= 0xff
        let unset = made.root.appendingPathComponent("unset.mov")
        try settings.write(to: unset)
        await assertIsDecoded(unset, from: clips, "A byte of the decoder's settings changed")

        // Another codec's key frame need not start a decoder afresh. ProRes is one that every Mac can write.
        let proRes = made.root.appendingPathComponent("prores.mov")
        let export = try XCTUnwrap(AVAssetExportSession(asset: AVURLAsset(url: clips[0].url), presetName: AVAssetExportPresetAppleProRes422LPCM))
        try await export.export(to: proRes, as: .mov)
        let recoded = [StoredMediaAsset(record: clips[0].record, url: proRes)]
        await assertIsDecoded(try await assembled(recoded), from: recoded, "Clips of another codec")

        let headless = StoredMediaAsset(record: clips[1].record, url: try await copy(of: clips[1].url) { Array($0.dropFirst()) })
        let cut = [clips[0], headless, clips[2]]
        await assertIsDecoded(try await assembled(cut), from: cut, "A clip that does not start at a key frame")
    }

    /// A Movie assembled from `clips` with the first picture of the clip at `index` cut away. The file keeps that frame,
    /// since the ones after it need it to be decoded, and marks it as not to be shown.
    private func withoutThePicture(at index: Int, of clips: [StoredMediaAsset], in folder: URL) async throws -> URL {
        let composition = AVMutableComposition()
        let video = try XCTUnwrap(composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid))
        var cursor = CMTime.zero
        for (offset, clip) in clips.enumerated() {
            let asset = AVURLAsset(url: clip.url)
            let duration = try await asset.load(.duration), tracks = try await asset.loadTracks(withMediaType: .video)
            let start = offset == index ? CMTime(value: 1, timescale: 18) : .zero
            try video.insertTimeRange(CMTimeRange(start: start, end: duration), of: try XCTUnwrap(tracks.first), at: cursor + start)
            cursor = cursor + duration
        }
        let url = folder.appendingPathComponent("\(UUID()).mov")
        let export = try XCTUnwrap(AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough))
        try await export.export(to: url, as: .mov)
        return url
    }

    /// A copy of a movie's picture, its index first, with its compressed frames as `change` leaves them, each of them at
    /// the time it plays, and its last one held `longer`.
    private func copy(
        of url: URL, longer: CMTime = .zero, _ change: ([CMSampleBuffer]) throws -> [CMSampleBuffer]
    ) async throws -> URL {
        let destination = url.deletingLastPathComponent().appendingPathComponent("\(UUID()).mov")
        let frames = try await compressedSamples(of: url)
        let writer = try AVAssetWriter(outputURL: destination, fileType: .mov)
        writer.shouldOptimizeForNetworkUse = true
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: nil, sourceFormatHint: frames[0].formatDescription)
        input.mediaTimeScale = 600
        writer.add(input)
        XCTAssertTrue(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for frame in try change(frames.map { try $0.moved(by: $0.outputPresentationTimeStamp - $0.presentationTimeStamp) }) {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(1)) }
            XCTAssertTrue(input.append(frame))
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: try await AVURLAsset(url: url).load(.duration) + longer)
        await writer.finishWriting()
        XCTAssertEqual(writer.status, .completed, "\(String(describing: writer.error))")
        return destination
    }
}

/// The compressed frames of a movie's picture, or the packets of its sound, in the order they are stored.
private func compressedSamples(of url: URL, _ kind: AVMediaType = .video) async throws -> [CMSampleBuffer] {
    let asset = AVURLAsset(url: url)
    let tracks = try await asset.loadTracks(withMediaType: kind)
    let reader = try AVAssetReader(asset: asset)
    let output = AVAssetReaderTrackOutput(track: try XCTUnwrap(tracks.first), outputSettings: nil)
    reader.add(output)
    XCTAssertTrue(reader.startReading())
    var samples: [CMSampleBuffer] = []
    while let sample = output.copyNextSampleBuffer() { if sample.numSamples > 0 { samples.append(sample) } }
    XCTAssertEqual(reader.status, .completed, reader.failureDescription(framesRead: samples.count))
    return samples
}

private extension CMSampleBuffer {
    var bytes: Data { get throws { try dataBuffer!.dataBytes() } }

    /// The same frame, decoded and played later by `time`.
    func moved(by time: CMTime) throws -> CMSampleBuffer {
        var timing = try sampleTimingInfo(at: 0)
        timing.decodeTimeStamp = timing.decodeTimeStamp + time
        timing.presentationTimeStamp = timing.presentationTimeStamp + time
        return try CMSampleBuffer(copying: self, withNewTiming: [timing])
    }

    func markAsKeyFrame() {
        let marks = CMSampleBufferGetSampleAttachmentsArray(self, createIfNecessary: true)! as! [CFMutableDictionary]
        CFDictionaryRemoveValue(marks[0], Unmanaged.passUnretained(kCMSampleAttachmentKey_NotSync).toOpaque())
    }
}

/// A developed Super 8 Film of four clips with Live Audio, stopped early, with nothing chosen for its originals. The
/// clips' lengths leave a gap at each cut, as those of any recording do.
private struct DevelopedMovie {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("MovieChange-\(UUID())")
    let repository: FilmRepository
    let processor: FilmProcessor
    let film: Film

    init(clipSeconds: [Double] = [0.4, 0.7, 0.5, 0.3]) async throws {
        repository = try FilmRepository(rootURL: root)
        let loaded = try repository.createFilm(camera: CameraCatalog.super8HomeMovie, title: "Synthetic", movieOrientation: .landscape)
        for (index, seconds) in clipSeconds.enumerated() {
            let clip = try await RecordedSound.clip(seconds: seconds, in: root.appendingPathComponent("Fixtures-\(index)"))
            try repository.saveMovieClip(filmID: loaded.id, sourceData: Data(contentsOf: clip.url), durationSeconds: clip.seconds,
                                         orientation: .landscape)
        }
        film = try repository.completeEarly(filmID: loaded.id)
        processor = try FilmProcessor(root: root)
        try await processor.develop(filmID: film.id)
    }

    func remove() { try? FileManager.default.removeItem(at: root) }

    func choose(_ sound: MovieSoundChoice) async throws {
        try await processor.selectMovieSound(filmID: film.id, choice: sound, assetID: nil, catalog: nil)
    }

    func clips(_ sequences: [Int]) throws -> [StoredMediaAsset] {
        try sequences.map { try repository.revealedAsset(filmID: film.id, sequenceNumber: $0, kind: .clip) }
    }

    /// The names of the app's files of this Film, or of every Film where the folder is not split by Film.
    func files(under folder: String) throws -> [String] {
        let url = root.appendingPathComponent(folder)
        guard let found = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey]) else { return [] }
        return try found.compactMap { $0 as? URL }
            .filter { try $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true }
            .map(\.lastPathComponent).sorted()
    }

    /// The stored Movie decodes whole, holds the frames of these clips and no others, and has its sound or none.
    func assertMovieIs(clips sequences: [Int], sound: Bool, line: UInt = #line) async throws {
        let movie = try repository.revealedAsset(filmID: film.id, sequenceNumber: 0, kind: .movie).url
        let proof = try await VerifiedMedia.movie(at: movie, allowsAudio: true)
        XCTAssertEqual(proof.audioTrackCount, sound ? 1 : 0, line: line)
        var frames: [Data] = []
        for clip in try clips(sequences) { frames += try await compressedSamples(of: clip.url).map { try $0.bytes } }
        let movieFrames = try await compressedSamples(of: movie).map { try $0.bytes }
        XCTAssertTrue(movieFrames == frames, "\(movieFrames.count) frames are not the \(frames.count) of clips \(sequences)", line: line)
    }
}

/// Holds a Film's rebuild at one stage until it is let go, or stopped.
private actor Hold {
    private let filmID: UUID
    private let stage: DevelopmentStage
    private var isOpen = false
    private(set) var visits: [DevelopmentStage] = []

    init(_ filmID: UUID, at stage: DevelopmentStage) { self.filmID = filmID; self.stage = stage }

    func observe(_ film: UUID, _ reached: DevelopmentStage) async throws {
        guard film == filmID else { return }
        visits.append(reached)
        guard reached == stage else { return }
        while !isOpen { try await Task.sleep(for: .milliseconds(5)) }
    }

    func letGo() { isOpen = true }
}

/// A rebuild that has written its Movie and goes on for half a second after it is stopped, watching that file.
private actor SlowToStop {
    enum End: Equatable { case withItsMovieStillThere, withItsMovieGone }
    private let work: URL
    private var hasWritten = false
    private(set) var end: End?

    init(filesIn work: URL) { self.work = work }

    func observe(_ reached: DevelopmentStage) async throws {
        guard reached == .beforeRevealOrCleanup(.filmReveal), !hasWritten else { return }
        hasWritten = true
        while !Task.isCancelled { try? await Task.sleep(for: .milliseconds(5)) }
        for _ in 0..<100 where itsMovieIsThere {
            // A stopped task's own sleep ends at once.
            await Task.detached { try? await Task.sleep(for: .milliseconds(5)) }.value
        }
        end = itsMovieIsThere ? .withItsMovieStillThere : .withItsMovieGone
    }

    func waitForItsMovie() async throws {
        let deadline = ContinuousClock.now + .seconds(20)
        while !hasWritten {
            guard ContinuousClock.now < deadline else { throw CancellationError() }
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    private var itsMovieIsThere: Bool {
        let folders = (try? FileManager.default.contentsOfDirectory(at: work, includingPropertiesForKeys: nil)) ?? []
        return folders.contains { FileManager.default.fileExists(atPath: $0.appendingPathComponent("assembled.mov").path) }
    }
}

private struct UnreachedPhotos: PhotoLibraryAuthorizing, PhotoLibraryWriting {
    func authorizationStatus(for accessLevel: PhotoLibraryAccessLevel) -> PhotoLibraryAuthorizationStatus { .authorized }
    func requestAuthorization(for accessLevel: PhotoLibraryAccessLevel) async -> PhotoLibraryAuthorizationStatus { .authorized }
    func write(_ request: PhotoExportRequest) async throws -> PhotoExportReceipt { throw CancellationError() }
}
