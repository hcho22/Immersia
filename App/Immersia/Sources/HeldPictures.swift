import SwiftUI

/// The pictures the check held back (V2-FR-75), after the reveal: each is shown to the person who took it alone, who can
/// save or delete it. None can be sent from here, and none gives its exposure back. What is true of every one of them is
/// said once: beside the picture where there is one, as the captain approved it drawn, and above them where there are more.
struct HeldPicturesSection: View {
    @Environment(\.groupFilms) private var groupFilms
    let eventID: String
    let exposures: [Int]
    @State private var thumbnails: [Int: UIImage] = [:]
    @State private var notDeveloped: Set<Int> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            OrbitSectionLabel("Held back").padding(.leading, 4).padding(.top, 8)
            if exposures.count > 1 {
                Text(GroupFilmsCopy.heldPicture(exposures.count)).orbitFont(.body).foregroundStyle(Orbit.body)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(Array(exposures.enumerated()), id: \.element) { index, exposure in
                HeldPictureRow(eventID: eventID, exposure: exposure, place: index + 1, of: exposures.count,
                               thumbnail: thumbnails[exposure], notDeveloped: notDeveloped.contains(exposure)) { picture in
                    await developed(picture, exposure)
                }
            }
            Text(GroupFilmsCopy.heldUntil(exposures.count)).orbitFont(.footnote).foregroundStyle(Orbit.label)
                .fixedSize(horizontal: false, vertical: true)
        }
        // One at a time: each is developed again at full size, and only its thumbnail is kept.
        .task(id: exposures) {
            for exposure in exposures where thumbnails[exposure] == nil && !Task.isCancelled {
                let picture = await groupFilms?.heldPicture(eventID, exposureNumber: exposure)
                if !Task.isCancelled { await developed(picture, exposure) }
            }
        }
    }

    /// Shows what the latest try made of a picture, here or as it is saved: an earlier try's failure is no longer true of one
    /// that has developed since.
    private func developed(_ picture: Data?, _ exposure: Int) async {
        guard let thumbnail = await picture.flatMap(UIImage.init(data:))?.byPreparingThumbnail(ofSize: HeldPictureRow.thumbnailPixels) else {
            notDeveloped.insert(exposure)
            return
        }
        thumbnails[exposure] = thumbnail
        notDeveloped.remove(exposure)
    }
}

private struct HeldPictureRow: View {
    private enum Save { case none, saving, saved }

    static let side: CGFloat = 88
    static let thumbnailPixels = CGSize(width: 480, height: 480)
    @Environment(\.groupFilms) private var groupFilms
    @Environment(\.dynamicTypeSize) private var textSize
    let eventID: String
    let exposure: Int
    let place: Int
    let of: Int
    let thumbnail: UIImage?
    let notDeveloped: Bool
    /// Told of each try at developing the picture, nil where it failed.
    let developed: (Data?) async -> Void
    @State private var save = Save.none
    @State private var failure: String?
    @State private var confirmDelete = false

    private var columns: AnyLayout {
        textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
    }
    /// Which picture a button is for, said to VoiceOver where there are several.
    private var spoken: String { of == 1 ? "held picture" : "held picture \(place) of \(of)" }
    private var saveTitle: String {
        #if APPCLIP
        "Save"
        #else
        save == .saved ? "Saved to Photos" : "Save to Photos"
        #endif
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            columns {
                Color.clear.frame(width: Self.side, height: Self.side)
                    .overlay {
                        if let thumbnail {
                            Image(uiImage: thumbnail).resizable().scaledToFill()
                        } else {
                            Orbit.surface.overlay { if !notDeveloped { ProgressView() } }
                        }
                    }
                    .clipShape(.rect(cornerRadius: 8))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spoken.prefix(1).uppercased() + spoken.dropFirst())
                    .accessibilityAddTraits(.isImage)
                    .accessibilityIdentifier("group-held-picture")
                if of == 1 {
                    Text(GroupFilmsCopy.heldPicture(1)).orbitFont(.body).foregroundStyle(Orbit.body)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    // One under the other where the two do not fit beside the picture.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) { buttons }
                        VStack(alignment: .leading, spacing: 12) { buttons }
                    }
                }
            }
            if of == 1 { columns { buttons } }
            if let words = failure ?? (notDeveloped ? GroupFilmsCopy.heldNotDeveloped : nil) {
                OrbitNote(.error, words, identifier: "group-held-problem")
            }
        }
        .orbitConfirmation(isPresented: $confirmDelete, symbol: "trash", title: "Delete this picture?",
                           message: GroupFilmsCopy.deleteHeld, confirm: "Delete", identifier: "confirm-delete-held") {
            Task {
                if await groupFilms?.deleteHeld(eventID, exposureNumber: exposure) == false { failure = GroupFilmsCopy.heldNotDeleted }
            }
        }
    }

    @ViewBuilder private var buttons: some View {
        Group {
            Button(saveTitle) { Task { await saveIt() } }
                .disabled(save != .none)
                .accessibilityLabel("\(saveTitle), \(spoken)")
                .accessibilityIdentifier("group-held-save")
            Button("Delete") { confirmDelete = true }
                .accessibilityLabel("Delete, \(spoken)")
                .accessibilityIdentifier("group-held-delete")
        }
        .buttonStyle(OrbitPillStyle(kind: .outline, minHeight: 44))
    }

    /// Saves the whole developed picture: to Photos from the full app, through the share sheet from the mini-app.
    private func saveIt() async {
        failure = nil
        save = .saving
        defer { if save == .saving { save = .none } }
        let picture = await groupFilms?.heldPicture(eventID, exposureNumber: exposure)
        await developed(picture)
        guard let picture else { return }
        #if APPCLIP
        if !ShareSheet.present(picture, named: "Immersia held picture \(place).jpg") { failure = GroupFilmsCopy.notReadyToShare }
        #else
        guard await PhotosAlbum.isAllowed() else {
            failure = GroupFilmsCopy.photosRefused
            return
        }
        do {
            try await PhotosAlbum.add(picture)
            save = .saved
        } catch {
            failure = GroupFilmsCopy.heldNotSaved
        }
        #endif
    }
}

/// The notice Yahoo asks for with the model that checks pictures (`PictureCheck.license`): in Settings in the full app, in
/// a sheet in the mini-app, which has no Settings.
struct PictureCheckLicense: View {
    var body: some View {
        Text(GroupFilmsCopy.pictureCheckLicense)
        Text(PictureCheck.license).accessibilityIdentifier("picture-check-license")
    }
}

#if APPCLIP
struct MiniAppLicenses: View {
    @State private var shown = false

    var body: some View {
        Button { shown = true } label: {
            Text("Licenses").orbitFont(.footnote).foregroundStyle(Orbit.label)
                .frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect)
        }
        .accessibilityIdentifier("mini-app-licenses")
        .sheet(isPresented: $shown) {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) { PictureCheckLicense() }
                        .orbitFont(.footnote).foregroundStyle(Orbit.body)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Orbit.gutter)
                }
                .orbitSheetGround(screen: true)
                .navigationTitle("Licenses").toolbarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { shown = false }.buttonStyle(OrbitPillStyle(kind: .white, inBar: true))
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
            }
        }
    }
}
#endif
