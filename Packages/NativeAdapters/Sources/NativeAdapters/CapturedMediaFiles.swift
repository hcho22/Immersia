@preconcurrency import AVFoundation
import CryptoKit
import FilmDomain
import Foundation
import ImageIO

public struct CapturedMediaFiles: Sendable {
    private let directory: URL

    public init(directory: URL) throws {
        self.directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var url = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = false
        try url.setResourceValues(values)
    }

    public func movieDestination(id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString).mov")
    }

    /// Flushes a photo beside its recovery record. Its file says it is whole here, and it is decoded as it is saved
    /// (`savedEvent`), behind the shutter.
    public func savePhoto(_ data: Data, id: UUID) throws -> URL {
        _ = try Self.wholePhoto(data)
        if try !FileManager.default.itemExists(at: recordURL(id)) {
            try prepare(PendingCaptureRecord(id: id, mediaKind: .photo))
        }
        let url = directory.appendingPathComponent("\(id.uuidString).photo")
        let partial = partialURL(url)
        do {
            try data.write(to: partial)
            try synchronize(partial)
            try FileManager.default.moveItem(at: partial, to: url)
        } catch {
            try? FileManager.default.removeItemIfPresent(at: partial)
            throw error
        }
        return url
    }

    /// A file that holds one whole picture, as far as it says of itself.
    private static func wholePhoto(_ data: Data) throws -> CGImageSource {
        guard let imageSource = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetStatus(imageSource) == .statusComplete,
              CGImageSourceGetCount(imageSource) == 1 else { throw NativeCaptureError.invalidMedia }
        return imageSource
    }

    private static func decodePhoto(_ data: Data) throws {
        let imageSource = try wholePhoto(data)
        guard let image = CGImageSourceCreateImageAtIndex(imageSource, 0, [
                  kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary), image.width > 0, image.height > 0,
              CGImageSourceGetStatusAtIndex(imageSource, 0) == .statusComplete else {
            throw NativeCaptureError.invalidMedia
        }
    }

    public func prepare(_ record: PendingCaptureRecord) throws {
        let url = recordURL(record.id)
        try JSONEncoder().encode(record).write(to: url, options: [.atomic])
        try synchronize(url)
    }

    public func pendingRecords() throws -> [PendingCaptureRecord] {
        let urls = try FileManager.default.contentsOfDirectoryIfPresent(at: directory)
        let records = try urls.filter { $0.pathExtension == "json" }.map { url in
            try JSONDecoder().decode(PendingCaptureRecord.self, from: Data(contentsOf: url))
        }
        return records.sorted {
            $0.createdAt == $1.createdAt ? $0.id.uuidString < $1.id.uuidString : $0.createdAt < $1.createdAt
        }
    }

    public static func metadata(for mediaURL: URL) throws -> PendingCaptureRecord? {
        let path = mediaURL.deletingPathExtension().appendingPathExtension("json")
        guard try FileManager.default.itemExists(at: path) else { return nil }
        return try JSONDecoder().decode(PendingCaptureRecord.self, from: Data(contentsOf: path))
    }

    /// The complete check of a staged capture, and the hash of the bytes that passed it. Nil where the camera never
    /// handed one over.
    public func savedEvent(for record: PendingCaptureRecord) async throws -> CaptureSaveEvent? {
        let url = record.mediaKind == .movie ? movieDestination(id: record.id)
            : directory.appendingPathComponent("\(record.id).photo")
        guard try FileManager.default.itemExists(at: url) else { return nil }
        if record.mediaKind == .photo {
            let data = try Data(contentsOf: url)
            try Self.decodePhoto(data)
            return .photoSaved(url, sha256: Checksum.sha256Hex(data))
        }
        guard let orientation = record.orientation, let budget = record.remainingFrames else {
            throw NativeCaptureError.invalidMedia
        }
        return try await movieSavedEvent(id: record.id, orientation: orientation, remainingFrames: budget,
                                         allowsAudio: record.allowsAudio == true)
    }

    /// Saves the captures left here one at a time, in the order taken, and removes each once `commit` has it. The first
    /// that fails stops those behind it, so a retry finds them in order. Only a photo that does not decode is passed
    /// over: no save has ever kept one, so it goes, the rest are saved, and the failure is told at the end.
    public func recover(
        isolation: isolated (any Actor)? = #isolation,
        commit: (CaptureSaveEvent) async throws -> Void, saved: (CaptureSaveEvent) -> Void = { _ in }
    ) async throws {
        for leftover in try FileManager.default.contentsOfDirectoryIfPresent(at: directory)
            where leftover.pathExtension == "partial" {
            try FileManager.default.removeItemIfPresent(at: leftover)
        }
        var refusedPhoto = false
        for record in try pendingRecords() {
            let event: CaptureSaveEvent?
            do { event = try await savedEvent(for: record) }
            catch NativeCaptureError.invalidMedia where record.mediaKind == .photo {
                refusedPhoto = true
                event = nil
            }
            guard let event else {
                try removeUncommitted(id: record.id)
                continue
            }
            try await commit(event)
            try removeCommittedFile(for: event)
            saved(event)
        }
        if refusedPhoto { throw NativeCaptureError.invalidMedia }
    }

    /// Flushes a finished clip, and reads its length from its header. Its samples are read as it is saved
    /// (`savedEvent`), behind the shutter.
    func flushClip(_ record: PendingCaptureRecord) async throws -> TimeInterval {
        let clip = try await clip(id: record.id, remainingFrames: record.remainingFrames ?? 0,
                                  allowsAudio: record.allowsAudio == true)
        try synchronize(movieDestination(id: record.id))
        return clip.seconds
    }

    public func movieSavedEvent(
        id: UUID,
        orientation: ClipOrientation,
        remainingFrames: Int,
        allowsAudio: Bool = false
    ) async throws -> CaptureSaveEvent {
        let url = movieDestination(id: id)
        let clip = try await clip(id: id, remainingFrames: remainingFrames, allowsAudio: allowsAudio)
        // Hashed before it decodes, so a clip that changes from here on no longer matches and its copy is refused.
        let sha256 = try Checksum.sha256Hex(contentsOf: url)
        // Every movie format the camera records from is 420v, so any other format converts each frame for nothing.
        try Self.decodeWhole(clip.picture, of: clip.asset, settings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        ]) { CMSampleBufferGetImageBuffer($0) != nil }
        if let sound = clip.sound {
            try Self.decodeWhole(sound, of: clip.asset, settings: [AVFormatIDKey: kAudioFormatLinearPCM]) {
                CMSampleBufferDataIsReady($0) && CMSampleBufferGetDataBuffer($0) != nil
            }
        }
        try synchronize(url)
        return .movieClipSaved(url: url, durationSeconds: clip.seconds, orientation: orientation, sha256: sha256)
    }

    /// What a clip's header says of it: one picture track, at most one sound track, and no longer than the Film has left.
    private func clip(
        id: UUID, remainingFrames: Int, allowsAudio: Bool
    ) async throws -> (asset: AVAsset, picture: AVAssetTrack, sound: AVAssetTrack?, seconds: TimeInterval) {
        guard remainingFrames > 0 else {
            throw NativeCaptureError.invalidDuration
        }
        let asset = AVURLAsset(url: movieDestination(id: id))
        let tracks = try await asset.loadTracks(withMediaType: .video)
        let audio = try await asset.loadTracks(withMediaType: .audio)
        guard let track = tracks.first, tracks.count == 1, audio.count <= 1, allowsAudio || audio.isEmpty else {
            throw NativeCaptureError.invalidMedia
        }
        // A clip is as long as its picture: its sound can end a packet after the last frame, and Movie capacity is whole
        // picture frames, so the clip that fills a Film is never refused for its sound.
        let duration = try await track.load(.timeRange).duration.seconds
        guard let clipFrames = MovieFrames.count(seconds: duration), clipFrames <= remainingFrames else {
            throw NativeCaptureError.invalidMedia
        }
        return (asset, track, audio.first, duration)
    }

    /// Reads a track's decoded samples through EOF; a readable container alone is not a valid saved clip.
    private static func decodeWhole(
        _ track: AVAssetTrack, of asset: AVAsset, settings: [String: Any], isWhole: (CMSampleBuffer) -> Bool
    ) throws {
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw NativeCaptureError.invalidMedia }
        reader.add(output)
        guard reader.startReading() else { throw NativeCaptureError.invalidMedia }
        defer { if reader.status == .reading { reader.cancelReading() } }
        var samples = 0
        while let sample = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            guard isWhole(sample) else { throw NativeCaptureError.invalidMedia }
            samples += CMSampleBufferGetNumSamples(sample)
        }
        guard reader.status == .completed, samples > 0 else { throw NativeCaptureError.invalidMedia }
    }

    public func removeCommittedFile(for event: CaptureSaveEvent) throws {
        let url: URL
        switch event {
        case let .photoSaved(value, _), let .movieClipSaved(value, _, _, _): url = value
        default: return
        }
        guard url.deletingLastPathComponent().standardizedFileURL.path == directory.standardizedFileURL.path else {
            throw NativeCaptureError.invalidMedia
        }
        try FileManager.default.removeItemIfPresent(at: url)
        try FileManager.default.removeItemIfPresent(at: url.deletingPathExtension().appendingPathExtension("json"))
    }

    public func removeUncommitted(id: UUID) throws {
        for suffix in ["photo", "photo.partial", "mov", "json"] {
            try FileManager.default.removeItemIfPresent(at: directory.appendingPathComponent("\(id).\(suffix)"))
        }
    }

    private func recordURL(_ id: UUID) -> URL { directory.appendingPathComponent("\(id).json") }
    private func partialURL(_ url: URL) -> URL { url.appendingPathExtension("partial") }

    private func synchronize(_ url: URL) throws {
        let file = try FileHandle(forWritingTo: url)
        defer { try? file.close() }
        try file.synchronize()
    }
}

/// The hashes `FilmPersistence` proves a capture's copies by.
enum Checksum {
    static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func sha256Hex(contentsOf url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = SHA256()
        // `FileHandle` autoreleases each chunk, so without a pool for each the whole clip stays in memory to the end.
        while try autoreleasepool(invoking: {
            guard let chunk = try handle.read(upToCount: 1_048_576), !chunk.isEmpty else { return false }
            hash.update(data: chunk)
            return true
        }) {}
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

/// `fileExists(atPath:)` also returns false when an existing item cannot be inspected.
/// Staging recovery and privacy cleanup treat only a confirmed-missing item as absent.
private extension FileManager {
    func itemExists(at url: URL) throws -> Bool {
        do { return try url.checkResourceIsReachable() }
        catch CocoaError.fileReadNoSuchFile { return false }
    }

    func contentsOfDirectoryIfPresent(at url: URL) throws -> [URL] {
        do { return try contentsOfDirectory(at: url, includingPropertiesForKeys: nil) }
        catch CocoaError.fileReadNoSuchFile { return [] }
    }

    func removeItemIfPresent(at url: URL) throws {
        do { try removeItem(at: url) }
        catch CocoaError.fileNoSuchFile {}
    }
}
