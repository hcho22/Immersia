import AVKit
import FilmDomain
import FilmPersistence
import MediaCatalog
import SwiftUI

struct CameraSamplesView: View {
    @Environment(JournalModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let camera: CameraPackage

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    if let catalog = model.mediaCatalog {
                        ForEach(Self.pictures(of: camera.id, in: catalog)) { sample in
                            CatalogSampleView(catalog: catalog, sample: sample, allowsAudio: camera.recordsLiveSound == true)
                        }
                    }
                }.padding()
            }
            .orbitSheetGround(screen: true)
            .navigationTitle(SpokenText.title(camera.shortName))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { dismiss() }.buttonStyle(OrbitCircleButtonStyle(selected: true))
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
    }

    /// The Camera's own samples, or the introduction's pictures from that Camera until the catalog holds any (DEC-05's
    /// exception for a Group Film's Preview). The introduction's scene is left out: it is the photograph before any Camera.
    static func pictures(of camera: CameraID, in catalog: BundleMediaCatalog) -> [CatalogMediaAsset] {
        let samples = catalog.assets(for: camera, purpose: .cameraSample)
        guard samples.isEmpty else { return samples }
        return catalog.assets(for: camera, purpose: .introduction).filter { $0.id != IntroductionLook.scene }
    }
}

private struct CatalogSampleView: View {
    let catalog: BundleMediaCatalog
    let sample: CatalogMediaAsset
    let allowsAudio: Bool
    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @State private var aspect = 4.0 / 3
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Group {
                if let image { Image(uiImage: image).resizable().scaledToFit().accessibilityLabel(sample.title) }
                else if let player { VideoPlayer(player: player).aspectRatio(aspect, contentMode: .fit) }
                else if failed { ContentUnavailableView("Sample unavailable", systemImage: "photo.badge.exclamationmark") }
                else { ProgressView().frame(height: 180) }
            }
            Text(sample.title).orbitFont(.headline).foregroundStyle(.white)
            if !sample.rights.attribution.isEmpty { Text(sample.rights.attribution).orbitFont(.footnote).foregroundStyle(Orbit.label) }
        }
        .task(id: sample.id) {
            do {
                let verified = try catalog.resolve(id: sample.id)
                if sample.kind == .photo {
                    _ = try VerifiedMedia.photo(at: verified.url)
                    guard let decoded = DisplayPhoto.image(try verified.data()) else { throw MediaCatalogError.incompatibleAsset }
                    guard !Task.isCancelled else { return }
                    image = decoded
                } else if sample.kind == .movie {
                    _ = try await VerifiedMedia.movie(at: verified.url, allowsAudio: allowsAudio)
                    let asset = AVURLAsset(url: verified.url)
                    guard let track = try await asset.loadTracks(withMediaType: .video).first else {
                        throw MediaCatalogError.incompatibleAsset
                    }
                    let size = try await track.load(.naturalSize)
                    let transform = try await track.load(.preferredTransform)
                    let displayed = CGRect(origin: .zero, size: size).applying(transform).standardized
                    guard displayed.width > 0, displayed.height > 0, !Task.isCancelled else { return }
                    aspect = displayed.width / displayed.height
                    MoviePlaybackAudio.prepare()
                    player = AVPlayer(url: verified.url)
                } else { throw MediaCatalogError.incompatibleAsset }
            } catch { if !Task.isCancelled { failed = true } }
        }
        .onDisappear {
            if player != nil { MoviePlaybackAudio.finish() }
            player?.pause(); player?.replaceCurrentItem(with: nil); player = nil; image = nil
        }
    }
}
