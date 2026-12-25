@preconcurrency import AVFoundation
import CryptoKit
import FilmDomain
import Foundation
import ImageIO
@testable import NativeAdapters
import RenderFixtures
import UniformTypeIdentifiers
import XCTest

final class CapturedMediaFileTests: XCTestCase {
    func testRecoveryAcceptsOneRecordedSoundTrackOnlyForANewMovieFilm() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let manifest = try await fixtures(at: root)
        let video = root.appendingPathComponent(manifest.movie.relativePath)
        let wave = root.appendingPathComponent("captured-sound.wav")
        try Self.wave().write(to: wave)
        let captured = root.appendingPathComponent("captured-with-sound.mov")
        try await Self.addAudio(wave, to: video, destination: captured)

        let soundFiles = try CapturedMediaFiles(directory: root.appendingPathComponent("new-film-staging"))
        let soundID = UUID()
        try soundFiles.prepare(PendingCaptureRecord(id: soundID, mediaKind: .movie,
            orientation: .portrait, remainingFrames: 6_000, allowsAudio: true))
        try FileManager.default.copyItem(at: captured, to: soundFiles.movieDestination(id: soundID))
        let recovered = try await Self.recover(soundFiles)
        XCTAssertEqual(recovered.count, 1,
                       "A new sound-capable Film recovers its one captured sound track")

        let silentFiles = try CapturedMediaFiles(directory: root.appendingPathComponent("earlier-film-staging"))
        let silentID = UUID()
        try silentFiles.prepare(PendingCaptureRecord(id: silentID, mediaKind: .movie,
            orientation: .portrait, remainingFrames: 6_000, allowsAudio: false))
        try FileManager.default.copyItem(at: captured, to: silentFiles.movieDestination(id: silentID))
        do {
            _ = try await Self.recover(silentFiles)
            XCTFail("An earlier Film's staging record must refuse newly added sound")
        } catch { }
        XCTAssertEqual(try silentFiles.pendingRecords().map(\.id), [silentID], "Rejected media remains pending")
    }

    func testReopenedJournalRecoversPhotoAndMovieInCaptureOrderUntilAcknowledged() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let manifest = try await fixtures(at: root)
        let staging = root.appendingPathComponent("staging")
        let files = try CapturedMediaFiles(directory: staging)
        let photoID = UUID(), movieID = UUID(), unusedID = UUID()
        let date = Date(timeIntervalSince1970: 1_000)
        try files.prepare(PendingCaptureRecord(id: photoID, mediaKind: .photo, createdAt: date))
        let data = try Data(contentsOf: root.appendingPathComponent(manifest.photo.relativePath))
        let photo = try files.savePhoto(data, id: photoID)
        try files.prepare(PendingCaptureRecord(id: movieID, mediaKind: .movie, createdAt: date.addingTimeInterval(1),
            orientation: .portrait, remainingFrames: 300))
        try FileManager.default.copyItem(at: root.appendingPathComponent(manifest.movie.relativePath), to: files.movieDestination(id: movieID))
        try files.prepare(PendingCaptureRecord(id: unusedID, mediaKind: .photo, createdAt: date.addingTimeInterval(2)))
        let reopened = try CapturedMediaFiles(directory: staging)
        do {
            try await reopened.recover { _ in throw CocoaError(.fileWriteOutOfSpace) }
            XCTFail("A capture nobody saved was acknowledged")
        } catch { XCTAssertEqual((error as? CocoaError)?.code, .fileWriteOutOfSpace) }
        XCTAssertEqual(try reopened.pendingRecords().map(\.id), [photoID, movieID, unusedID])
        XCTAssertEqual(try CapturedMediaFiles.metadata(for: photo)?.createdAt, date)
        XCTAssertEqual(try Data(contentsOf: photo), data)

        var recovered: [CaptureSaveEvent] = []
        try await reopened.recover { event in
            recovered.append(event)
            guard case let .movieClipSaved(url, _, _, sha256) = event else { return }
            XCTAssertEqual(sha256, Self.sha256(try Data(contentsOf: url)))
        }
        XCTAssertEqual(recovered.count, 2)
        XCTAssertEqual(recovered.first, .photoSaved(photo, sha256: Self.sha256(data)))
        if case let .movieClipSaved(_, seconds, orientation, _) = recovered.last {
            XCTAssertEqual(seconds, manifest.movie.durationSeconds)
            XCTAssertEqual(orientation, .portrait)
        } else { XCTFail("Expected recovered Movie") }
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: staging.path).isEmpty)
        let retry = try await Self.recover(reopened)
        XCTAssertTrue(retry.isEmpty)
    }

    func testInvalidPendingMovieIsRetainedAndBlocksSuccessfulRecovery() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let files = try CapturedMediaFiles(directory: root)
        let id = UUID()
        try files.prepare(PendingCaptureRecord(id: id, mediaKind: .movie, orientation: .landscape, remainingFrames: 6_000))
        let data = Data("unfinished movie".utf8)
        try data.write(to: files.movieDestination(id: id))
        do { _ = try await Self.recover(files); XCTFail("Must not acknowledge undecodable media") }
        catch { }
        XCTAssertEqual(try files.pendingRecords().count, 1)
        XCTAssertEqual(try Data(contentsOf: files.movieDestination(id: id)), data)
    }

    func testRealPhotoBytesAreRetainedUnchangedUntilCommitCleanup() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let manifest = try await fixtures(at: root)
        let data = try Data(contentsOf: root.appendingPathComponent(manifest.photo.relativePath))
        let staging = root.appendingPathComponent("staging")
        let files = try CapturedMediaFiles(directory: staging)
        let id = UUID()
        let saved = try files.savePhoto(data, id: id)
        XCTAssertEqual(try Data(contentsOf: saved), data)
        XCTAssertThrowsError(try files.savePhoto(data, id: id))
        XCTAssertEqual(try Data(contentsOf: saved), data)
        XCTAssertEqual(try staging.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, false)
        try files.removeCommittedFile(for: .photoSaved(saved))
        XCTAssertFalse(FileManager.default.fileExists(atPath: saved.path))
    }

    func testPhotoInterruptedMidWriteNeverBlocksRecoveryOrBecomesASavedCapture() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let manifest = try await fixtures(at: root)
        let data = try Data(contentsOf: root.appendingPathComponent(manifest.photo.relativePath))
        let files = try CapturedMediaFiles(directory: root.appendingPathComponent("staging"))
        let interrupted = UUID(), saved = UUID()
        try files.prepare(PendingCaptureRecord(id: interrupted, mediaKind: .photo))
        // What a process killed during the write leaves behind: a truncated partial file.
        let partial = root.appendingPathComponent("staging/\(interrupted.uuidString).photo.partial")
        try data.prefix(data.count / 2).write(to: partial)
        let photo = try files.savePhoto(data, id: saved)
        XCTAssertEqual(try Data(contentsOf: photo), data)

        let recovered = try await Self.recover(files)
        XCTAssertEqual(recovered, [.photoSaved(photo, sha256: Self.sha256(data))])
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("staging").path).isEmpty)
    }

    func testMalformedPhotoCannotBecomeASavedCapture() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let files = try CapturedMediaFiles(directory: root)
        XCTAssertThrowsError(try files.savePhoto(Data("not-an-image".utf8), id: UUID()))
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
    }

    /// What says of itself that it is not one whole picture is refused while the camera still has the capture
    /// (`Evidence/NativeApp/shutter-ready-126.md`).
    func testAPhotoFileHoldingTwoPicturesIsNeverStaged() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let manifest = try await fixtures(at: root)
        let photo = root.appendingPathComponent(manifest.photo.relativePath)
        let picture = try XCTUnwrap(CGImageSourceCreateWithURL(photo as CFURL, nil))
        let two = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(two, UTType.heic.identifier as CFString, 2, nil))
        CGImageDestinationAddImageFromSource(destination, picture, 0, nil)
        CGImageDestinationAddImageFromSource(destination, picture, 0, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let staging = root.appendingPathComponent("staging")
        let files = try CapturedMediaFiles(directory: staging)
        XCTAssertThrowsError(try files.savePhoto(two as Data, id: UUID())) {
            XCTAssertEqual($0 as? NativeCaptureError, .invalidMedia)
        }
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: staging.path).isEmpty)
    }

    /// Every later copy of a capture is proved by the hash its event carries, so that has to be the hash of the bytes
    /// that passed the check (`Evidence/NativeApp/capture-save-once-125.md`).
    func testASavedCaptureCarriesTheHashOfItsStagedFile() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let manifest = try await fixtures(at: root)
        let files = try CapturedMediaFiles(directory: root.appendingPathComponent("staging"))
        let data = try Data(contentsOf: root.appendingPathComponent(manifest.photo.relativePath))
        let staged = PendingCaptureRecord(id: UUID(), mediaKind: .photo)
        _ = try files.savePhoto(data, id: staged.id)
        let photoEvent = try await files.savedEvent(for: staged)
        guard case let .photoSaved(photo, photoSHA256) = photoEvent else { return XCTFail("Expected a saved photo") }
        XCTAssertEqual(try Data(contentsOf: photo), data)
        XCTAssertEqual(photoSHA256, Self.sha256(data))
        let id = UUID()
        let movie = root.appendingPathComponent(manifest.movie.relativePath)
        try FileManager.default.copyItem(at: movie, to: files.movieDestination(id: id))
        let event = try await files.movieSavedEvent(id: id, orientation: .landscape, remainingFrames: 6_000)
        guard case let .movieClipSaved(_, _, _, movieSHA256) = event else { return XCTFail("Expected a saved clip") }
        XCTAssertEqual(movieSHA256, Self.sha256(try Data(contentsOf: movie)))
    }

    /// A clip of 200 s is about 180 MB, and all of it stayed in memory while it was hashed
    /// (`Evidence/NativeApp/capture-save-once-125.md`).
    func testHashingALongClipDoesNotKeepItInMemory() throws {
        let clip = makeRoot()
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

    func testMissingStagingDirectoryBehavesAsAlreadyEmptyDuringPrivacyCleanup() async throws {
        let root = makeRoot()
        let files = try CapturedMediaFiles(directory: root)
        try FileManager.default.removeItem(at: root)

        XCTAssertTrue(try files.pendingRecords().isEmpty)
        let recovery = try await Self.recover(files)
        XCTAssertTrue(recovery.isEmpty)
        try files.removeUncommitted(id: UUID())
        try files.removeCommittedFile(for: .photoSaved(root.appendingPathComponent("missing.photo")))
    }

    func testExistingUninspectableStagingPathStillThrowsInsteadOfPretendingEmpty() throws {
        let root = makeRoot()
        let files = try CapturedMediaFiles(directory: root)
        try FileManager.default.removeItem(at: root)
        try Data("not a staging directory".utf8).write(to: root, options: .withoutOverwriting)
        defer { try? FileManager.default.removeItem(at: root) }

        XCTAssertThrowsError(try files.pendingRecords())
    }

    func testExistingStagingDirectoryThatCannotBeInspectedIsNeitherEmptyNorRemoved() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let manifest = try await fixtures(at: root)
        let data = try Data(contentsOf: root.appendingPathComponent(manifest.photo.relativePath))
        let parent = root.appendingPathComponent("Staging")
        let files = try CapturedMediaFiles(directory: parent.appendingPathComponent("film"))
        let id = UUID()
        let photo = try files.savePhoto(data, id: id)
        // The staging directory still exists; its parent denies search, so presence cannot be confirmed.
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: parent.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: parent.path) }

        XCTAssertThrowsError(try files.pendingRecords()) {
            XCTAssertEqual(($0 as? CocoaError)?.code, .fileReadNoPermission)
        }
        do { _ = try await Self.recover(files); XCTFail("Uninspectable staging must not recover as empty") }
        catch { XCTAssertEqual((error as? CocoaError)?.code, .fileReadNoPermission) }
        XCTAssertThrowsError(try files.removeUncommitted(id: id)) {
            XCTAssertEqual(($0 as? CocoaError)?.code, .fileWriteNoPermission)
        }
        XCTAssertThrowsError(try files.removeCommittedFile(for: .photoSaved(photo))) {
            XCTAssertEqual(($0 as? CocoaError)?.code, .fileWriteNoPermission)
        }

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: parent.path)
        XCTAssertEqual(try files.pendingRecords().map(\.id), [id])
        XCTAssertEqual(try Data(contentsOf: photo), data)
    }

    func testCommittedCleanupRejectsOutsideStagingFilesAndLeavesThemUntouched() throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let staging = root.appendingPathComponent("staging")
        let files = try CapturedMediaFiles(directory: staging)
        let outside = root.appendingPathComponent("outside.photo")
        let bytes = Data("outside synthetic file".utf8)
        try bytes.write(to: outside)

        XCTAssertThrowsError(try files.removeCommittedFile(for: .photoSaved(outside))) { error in
            XCTAssertEqual(error as? NativeCaptureError, .invalidMedia)
        }
        XCTAssertEqual(try Data(contentsOf: outside), bytes)
    }

    func testDecodedMoviePreservesFractionalDurationAndIndependentPortraitClip() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let manifest = try await fixtures(at: root)
        let files = try CapturedMediaFiles(directory: root.appendingPathComponent("staging"))
        let id = UUID()
        let destination = files.movieDestination(id: id)
        try FileManager.default.copyItem(at: root.appendingPathComponent(manifest.movie.relativePath), to: destination)
        let event = try await files.movieSavedEvent(id: id, orientation: .portrait, remainingFrames: 300)
        guard case let .movieClipSaved(url, seconds, orientation, _) = event else {
            return XCTFail("Expected validated Movie file")
        }
        XCTAssertEqual(url, destination)
        XCTAssertEqual(seconds, manifest.movie.durationSeconds, accuracy: 0.000001)
        XCTAssertGreaterThan(seconds, 0)
        XCTAssertLessThan(seconds, 1)
        XCTAssertEqual(orientation, .portrait)
        XCTAssertTrue(FileManager.default.fileExists(atPath: destination.path))
        do {
            _ = try await files.movieSavedEvent(id: id, orientation: .portrait, remainingFrames: 3)
            XCTFail("Over-budget footage must never be committed")
        } catch { XCTAssertEqual(error as? NativeCaptureError, .invalidMedia) }
        XCTAssertTrue(FileManager.default.fileExists(atPath: destination.path))
    }

    func testClipThatRecordsExactlyTheRemainingFramesIsSavedAndOneMoreFrameIsNot() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let manifest = try await fixtures(at: root, frameRate: MovieFrames.perSecond, seconds: MovieFrames.seconds(17))
        let files = try CapturedMediaFiles(directory: root.appendingPathComponent("staging"))
        let id = UUID()
        try FileManager.default.copyItem(at: root.appendingPathComponent(manifest.movie.relativePath),
                                         to: files.movieDestination(id: id))
        do {
            _ = try await files.movieSavedEvent(id: id, orientation: .landscape, remainingFrames: 16)
            XCTFail("A clip one frame over the remaining budget must not be committed")
        } catch { XCTAssertEqual(error as? NativeCaptureError, .invalidMedia) }
        let event = try await files.movieSavedEvent(id: id, orientation: .landscape, remainingFrames: 17)
        guard case let .movieClipSaved(_, seconds, _, _) = event else { return XCTFail("Expected validated Movie file") }
        XCTAssertEqual(MovieFrames.count(seconds: seconds), 17)
    }

    /// A clip's sound can end a packet after its last picture frame. The clip that records exactly the remaining frames is
    /// still saved, at its picture's length: capacity is whole picture frames (S7).
    func testClipWhoseSoundEndsAfterItsLastFrameIsMeasuredByItsPicture() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let manifest = try await fixtures(at: root, frameRate: MovieFrames.perSecond, seconds: MovieFrames.seconds(17))
        let video = root.appendingPathComponent(manifest.movie.relativePath)
        let wave = root.appendingPathComponent("longer-sound.wav")
        try Self.wave(seconds: 1).write(to: wave)
        let captured = root.appendingPathComponent("sound-past-the-picture.mov")
        try await Self.addAudio(wave, to: video, destination: captured, overrunning: CMTime(value: 25, timescale: 1_000))
        let asset = AVURLAsset(url: captured)
        let whole = try await asset.load(.duration).seconds
        XCTAssertEqual(MovieFrames.count(seconds: whole), 18, "The file as a whole runs into an 18th frame")

        let files = try CapturedMediaFiles(directory: root.appendingPathComponent("staging"))
        let id = UUID()
        try FileManager.default.copyItem(at: captured, to: files.movieDestination(id: id))
        let event = try await files.movieSavedEvent(id: id, orientation: .landscape, remainingFrames: 17, allowsAudio: true)
        guard case let .movieClipSaved(_, seconds, _, _) = event else { return XCTFail("Expected validated Movie file") }
        XCTAssertEqual(MovieFrames.count(seconds: seconds), 17, "The clip is as long as its picture")
    }

    /// The save is checked once, here, so a clip's sound is read to its end here too, as the save's own check read it
    /// (`Evidence/NativeApp/capture-save-once-125.md`).
    func testAClipWhosePictureIsWholeAndSoundIsCutOffIsNotSaved() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let manifest = try await fixtures(at: root, frameRate: MovieFrames.perSecond, seconds: 1)
        let wave = root.appendingPathComponent("captured-sound.wav")
        try Self.wave(seconds: 3).write(to: wave)
        let captured = root.appendingPathComponent("captured-with-sound.mov")
        // The sound runs past the picture, so the end of the file holds sound alone.
        try await Self.addAudio(wave, to: root.appendingPathComponent(manifest.movie.relativePath), destination: captured,
                                overrunning: CMTime(value: 2, timescale: 1), indexFirst: true)
        let files = try CapturedMediaFiles(directory: root.appendingPathComponent("staging"))
        let id = UUID()
        let staged = files.movieDestination(id: id)
        try FileManager.default.copyItem(at: captured, to: staged)
        _ = try await files.movieSavedEvent(id: id, orientation: .landscape, remainingFrames: 6_000, allowsAudio: true)

        let whole = try Data(contentsOf: staged)
        try whole.dropLast(4_096).write(to: staged)
        let frames = try await Self.decodedFrames(of: staged)
        XCTAssertEqual(frames, 30, "The cut reaches the sound alone")
        do {
            _ = try await files.movieSavedEvent(id: id, orientation: .landscape, remainingFrames: 6_000, allowsAudio: true)
            XCTFail("A clip whose sound is cut off was saved")
        } catch { XCTAssertEqual(error as? NativeCaptureError, .invalidMedia) }
        XCTAssertEqual(try Data(contentsOf: staged), whole.dropLast(4_096), "The recording is kept")
    }

    func testUnfinishedMovieIsRetainedWithoutReportingSaveSuccess() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let files = try CapturedMediaFiles(directory: root)
        let id = UUID()
        let url = files.movieDestination(id: id)
        let partial = Data("unfinished-movie".utf8)
        try partial.write(to: url)
        do {
            _ = try await files.movieSavedEvent(id: id, orientation: .landscape, remainingFrames: 6_000)
            XCTFail("Incomplete file must not become a save event")
        } catch { }
        XCTAssertEqual(try Data(contentsOf: url), partial)
    }

    /// What recovery hands to a save that takes everything.
    private static func recover(_ files: CapturedMediaFiles) async throws -> [CaptureSaveEvent] {
        var events: [CaptureSaveEvent] = []
        try await files.recover { events.append($0) }
        return events
    }

    /// Writes `videoURL`'s picture with `audioURL`'s sound to `destination`, the sound as long as the picture plus
    /// `overrunning`.
    private static func addAudio(_ audioURL: URL, to videoURL: URL, destination: URL, overrunning: CMTime = .zero,
                                 indexFirst: Bool = false) async throws {
        let videoAsset = AVURLAsset(url: videoURL)
        let audioAsset = AVURLAsset(url: audioURL)
        let composition = AVMutableComposition()
        let videoTracks = try await videoAsset.loadTracks(withMediaType: .video)
        let audioTracks = try await audioAsset.loadTracks(withMediaType: .audio)
        let video = try XCTUnwrap(videoTracks.first)
        let audio = try XCTUnwrap(audioTracks.first)
        let duration = try await videoAsset.load(.duration)
        let videoTarget = try XCTUnwrap(composition.addMutableTrack(withMediaType: .video,
            preferredTrackID: kCMPersistentTrackID_Invalid))
        let audioTarget = try XCTUnwrap(composition.addMutableTrack(withMediaType: .audio,
            preferredTrackID: kCMPersistentTrackID_Invalid))
        try videoTarget.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: video, at: .zero)
        let audioDuration = try await audioAsset.load(.duration)
        try audioTarget.insertTimeRange(CMTimeRange(start: .zero, duration: min(duration + overrunning, audioDuration)),
                                        of: audio, at: .zero)
        let exporter = try XCTUnwrap(AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough))
        exporter.shouldOptimizeForNetworkUse = indexFirst
        try await exporter.export(to: destination, as: .mov)
    }

    private static func wave(seconds: Double = 0.5) -> Data {
        let rate: UInt32 = 22_050
        let samples = Int(Double(rate) * seconds)
        var bytes = Data()
        func text(_ value: String) { bytes.append(contentsOf: value.utf8) }
        func integer<T: FixedWidthInteger>(_ value: T) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { bytes.append(contentsOf: $0) }
        }
        text("RIFF"); integer(UInt32(36 + samples * 2)); text("WAVEfmt ")
        integer(UInt32(16)); integer(UInt16(1)); integer(UInt16(1)); integer(rate)
        integer(rate * 2); integer(UInt16(2)); integer(UInt16(16)); text("data"); integer(UInt32(samples * 2))
        for sample in 0..<samples {
            integer(Int16(sin(Double(sample) * 2 * .pi * 440 / Double(rate)) * 4_000))
        }
        return bytes
    }

    private static func decodedFrames(of url: URL) async throws -> Int {
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        let output = AVAssetReaderTrackOutput(track: try XCTUnwrap(tracks.first), outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        let reader = try AVAssetReader(asset: asset)
        reader.add(output)
        XCTAssertTrue(reader.startReading())
        var frames = 0
        while let sample = output.copyNextSampleBuffer() { frames += CMSampleBufferGetNumSamples(sample) }
        XCTAssertEqual(reader.status, .completed)
        return frames
    }

    private static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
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

    private func makeRoot() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("NativeCaptureFiles-\(UUID())")
    }

    private func fixtures(at root: URL, frameRate: Int = 24, seconds: Double = 0.5) async throws -> RenderFixtureManifest {
        try await RenderFixtureGenerator.writeFixtures(
            outputDirectory: root,
            settings: RenderFixtureSettings(
                photoWidth: 64, photoHeight: 64, movieWidth: 64, movieHeight: 64,
                movieFrameRate: frameRate, movieDurationSeconds: seconds, movieOrientation: .landscape
            )
        )
    }
}
