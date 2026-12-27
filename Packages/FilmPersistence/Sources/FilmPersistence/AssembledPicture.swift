@preconcurrency import AVFoundation
import Foundation

/// The proof that an assembled Movie's picture is its Developed Clips' own, read as it is stored and never decoded.
///
/// Assembly copies each clip's compressed frames. A Movie that holds the very frames of clips that decode whole does so
/// too: a decoder gets the same bytes in the same order, and starts afresh at each clip's first frame, an H.264 key frame.
enum AssembledPicture {
    /// A Movie's edits are timed in this step, so assembly can place each cut up to one step off the clip's own length.
    private static let editStep = CMTime(value: 1, timescale: 600)

    /// Whether `track`, the picture of the Movie `asset`, holds every frame of `clips`, one clip after the other, and
    /// nothing else: the same bytes and decoder settings, each played when its clip plays it. False wherever that is not
    /// shown, for a file that cannot be read too: it is no proof of damage, so the caller decodes the Movie to find out.
    static func holds(_ clips: [URL], in track: AVAssetTrack, of asset: AVAsset) async throws -> Bool {
        guard !clips.isEmpty else { return false }
        do {
            let movie = try await StoredFrames(of: track, in: asset)
            var next = CMTime.zero
            var end = CMTime.zero
            for url in clips {
                let clip = AVURLAsset(url: url)
                guard let picture = try await clip.loadTracks(withMediaType: .video).first,
                      let start = try movie.start(ofAll: await StoredFrames(of: picture, in: clip)),
                      isWithinAStep(start, of: next) else { return false }
                // A clip's sound can end after its picture, and the next clip starts after both.
                end = start + (try await picture.load(.timeRange).end)
                next = start + (try await clip.load(.duration))
            }
            let movieEnd = try await track.load(.timeRange).end
            return try movie.next() == nil && isWithinAStep(movieEnd, of: end)
        } catch let error where !(error is CancellationError) {
            return false
        }
    }

    private static func isWithinAStep(_ time: CMTime, of expected: CMTime) -> Bool {
        CMTimeAbsoluteValue(time - expected) <= editStep
    }
}

/// A movie's compressed frames, in the order they are stored.
final class StoredFrames {
    struct Unreadable: Error {}
    private let reader: AVAssetReader
    private let output: AVAssetReaderTrackOutput
    private let listedBytes: Int64
    private var readBytes: Int64 = 0

    init(of track: AVAssetTrack, in asset: AVAsset) async throws {
        listedBytes = try await track.load(.totalSampleDataLength)
        reader = try AVAssetReader(asset: asset)
        output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw Unreadable() }
        reader.add(output)
        guard reader.startReading() else { throw Unreadable() }
    }

    deinit { if reader.status == .reading { reader.cancelReading() } }

    /// The next frame, or nil after the last one the file lists. Bytes are counted because the reader's status is no proof
    /// of that: it can leave out a frame that lies past the end of a cut-off file and still end as completed.
    func next() throws -> CMSampleBuffer? {
        while let sample = output.copyNextSampleBuffer() {
            // A gap in the picture, such as the one after a clip whose sound is longer, is read as a sample of nothing.
            guard sample.numSamples > 0 else { continue }
            readBytes += Int64(sample.totalSampleSize)
            return sample
        }
        guard readBytes == listedBytes else { throw Unreadable() }
        return nil
    }

    /// When `clip` starts playing here, if the next frames are all of its own. Nil if one differs.
    func start(ofAll clip: StoredFrames) throws -> CMTime? {
        var start: CMTime?
        while true {
            try Task.checkCancellation()
            let isTheClips: Bool? = try autoreleasepool {
                guard let frame = try clip.next() else { return nil }
                guard let copy = try next(), start != nil || frame.isKeyFrame else { return false }
                let clipStart = start ?? copy.outputPresentationTimeStamp - frame.outputPresentationTimeStamp
                start = clipStart
                return try copy.isFrame(frame, from: clipStart)
            }
            guard let isTheClips else { return start }
            guard isTheClips else { return nil }
        }
    }
}

private extension CMSampleBuffer {
    var isKeyFrame: Bool { sampleAttachments.first?[.notSync] as? Bool != true }
    var isHidden: Bool { sampleAttachments.first?[.doNotDisplay] as? Bool == true }

    /// Whether this is `frame` of a clip that plays from `start`. It compares the playing time, not the time stored with
    /// the frame: the two part after a clip that leaves a gap.
    func isFrame(_ frame: CMSampleBuffer, from start: CMTime) throws -> Bool {
        guard numSamples == 1, frame.numSamples == 1, let bytes = dataBuffer, let frameBytes = frame.dataBuffer,
              let format = formatDescription, format == frame.formatDescription, format.mediaSubType == .h264 else { return false }
        return try outputPresentationTimeStamp == start + frame.outputPresentationTimeStamp
            && isKeyFrame == frame.isKeyFrame && isHidden == frame.isHidden
            && bytes.dataBytes() == frameBytes.dataBytes()
    }
}
