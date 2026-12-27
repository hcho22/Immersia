import FilmDomain
import ImageIO
import RenderCore
import SwiftUI

/// The Darkroom's print and its controls, in one arrangement in every hold: `DarkroomView` holds the window upright (the
/// captain, 2026-10-26: "No darkroom on landscape across all cameras").
///
/// The print takes what the screen leaves above one band of fixed height, so its frame is the same whatever tool is
/// selected (the captain, 2026-10-26: "Darkroom - keep the screen size consistent."); it differs between iPhones, never
/// between tools. The band holds the tool buttons and the selected tool's controls and is as tall as the tallest tool
/// needs at the default text size (`controlBandHeight`). At larger text sizes, and under an error or the note about saved
/// Dodge/Burn strokes, the band scrolls inside itself and shows that it does (`BandScrollView`); the print never
/// shrinks. Rendering shows over the print. Reset to Original stays in the bottom bar.
struct DarkroomLayout<Preview: View, Tools: View, Controls: View>: View {
    let rendering: Bool
    let error: String?
    @ViewBuilder let preview: Preview
    /// One button per tool, in a row across the band.
    @ViewBuilder let tools: Tools
    @ViewBuilder let controls: Controls
    let resetToOriginal: @MainActor () -> Void

    /// The band's height: what the tallest tool needs at the default text size, with Orbit's tool row of round buttons
    /// named under them (I01), held whole on an iPhone SE by `PopulatedWorkflowTests`. It was 250 with a row of icons alone,
    /// and 330 while Adjust had five rows of crop and straightening sliders.
    private static var controlBandHeight: CGFloat { 280 }
    /// The space between the band's rows.
    private static var spacing: CGFloat { 12 }
    private static var bottomMargin: CGFloat { 12 }
    /// The space between the band's sides and what it holds, the tool row included.
    static var contentInset: CGFloat { 12 }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                preview.frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .topTrailing) { progress }
                    .accessibilityIdentifier("darkroom-print-area")
                // The band on its own darker ground with 28-point corners (I01).
                BandScrollView {
                    VStack(alignment: .leading, spacing: Self.spacing) {
                        if let error { OrbitNote(.error, error) }
                        HStack(alignment: .top, spacing: 0) { tools }
                        controls
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Self.contentInset).padding(.top, 16)
                    .padding(.bottom, Self.bottomMargin)
                }
                .accessibilityIdentifier("darkroom-control-band")
                .frame(height: min(Self.controlBandHeight, geometry.size.height))
                .mask { fade }
                .background(Color(hex: 0x0F0F0F), in: RoundedRectangle(cornerRadius: 28))
                .padding(.horizontal, Orbit.gutter)
            }
        }
        // Reset to Original stays under the band (I01) at one height, as a bar's button does: its words grow no further
        // than the default text size, and larger sizes get the Large Content Viewer, so the print's area never changes.
        .safeAreaBar(edge: .bottom) {
            Button("Reset to Original", systemImage: "arrow.counterclockwise", action: resetToOriginal)
                .buttonStyle(DarkroomResetStyle())
                .dynamicTypeSize(...DynamicTypeSize.large)
                .largeContentViewer(action: resetToOriginal)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
        }
    }

    @ViewBuilder private var progress: some View {
        if rendering { ProgressView().tint(.white).padding(12).accessibilityLabel("Rendering print") }
    }

    /// The scroll area, with its last `bottomMargin` fading out.
    private var fade: some View {
        VStack(spacing: 0) {
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: Self.bottomMargin)
        }.ignoresSafeArea(edges: .top)
    }
}

/// The Darkroom band's scroll area. Where its content runs more than a point past what it shows, it flashes its scroll
/// indicator, so a band that cannot show everything shows that it scrolls: 0.6 s after its content comes to run past
/// it, as the Darkroom opens and whenever a tool's controls, an explanation or a larger text size come to run past it.
/// The wait is longer than the sheet takes to rise, since a flash at the band's first layout, as the sheet rises, is not
/// drawn, nor is one asked for in the same update as the content grows, before the scroll view has its new height. It
/// flashes only as its content comes to run past it, never as it comes to fit, and a band that holds everything never
/// flashes.
private struct BandScrollView<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var overflows = false
    @State private var flashes = 0

    var body: some View {
        ScrollView { content }
            .scrollBounceBehavior(.basedOnSize)
            .onScrollGeometryChange(for: Bool.self) { $0.contentSize.height > $0.containerSize.height + 1 } action: {
                overflows = $1
            }
            .scrollIndicatorsFlash(trigger: flashes)
            .task(id: overflows) {
                guard overflows else { return }
                try? await Task.sleep(for: .seconds(0.6))
                if !Task.isCancelled { flashes += 1 }
            }
    }
}

/// The Darkroom's tools as a row of round buttons, each with its name under it (I01), in equal slots across the band.
///
/// Every name is drawn at one size (`DarkroomToolNames`), on one baseline, so the row reads as a set and a long name is
/// never smaller or higher than the rest, and neighbouring names always keep space between them, so each reads as its
/// own word. A name is centred under its button and may run past its slot where its neighbour's name is short; it never
/// moves the slots, so the buttons stay evenly spaced and each one's tap area is its slot.
struct DarkroomToolRow: View {
    let tools: [DarkroomView.PrintTool]
    @Binding var selection: DarkroomView.PrintTool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The row's width, which the names' size depends on; nil until the row is first laid out.
    @State private var width: CGFloat?

    var body: some View {
        let names = DarkroomToolNames(tools.map(\.rawValue), rowWidth: width, textSize: dynamicTypeSize)
        HStack(alignment: .top, spacing: 0) {
            ForEach(tools) { tool in
                // A round tool button with its name under it (I01), white when chosen.
                Button { selection = tool } label: {
                    VStack(spacing: 6) {
                        Image(systemName: tool.symbol).font(.system(size: 17, weight: .regular)).accessibilityHidden(true)
                            .foregroundStyle(selection == tool ? Color.black : Color.white)
                            .frame(width: 44, height: 44)
                            .background(selection == tool ? Color.white : Orbit.button, in: Circle())
                        // The button's label says its name; the word under it is what it shows.
                        Text(names.text(tool.rawValue))
                            .font(names.font)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(selection == tool ? Color.white : Orbit.label)
                            .fixedSize()
                            // As wide as the slot whatever the name's width, so a name running past it moves no slot.
                            .frame(minWidth: 0, maxWidth: .infinity)
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tool.rawValue).help(tool.rawValue)
                .accessibilityAddTraits(selection == tool ? [.isButton, .isSelected] : .isButton)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

/// The one size and the lines the Darkroom's tool names are drawn in, in a row of equal slots (`DarkroomToolRow`).
///
/// The size is the one the text size asks for, through the extra large size, unless a pair of neighbouring names would
/// then come closer than `gap`, or the first or last name would run out of the row: then it is the largest size at which
/// neither happens. Pairs set it rather than the widest name alone, since a long name beside a short one has room to
/// spare. A name of more than one word ("Chemical toning") takes a line per word where that lets every name be larger,
/// and one line where it fits. No name is cut short or shrunk on its own.
@MainActor
struct DarkroomToolNames {
    /// The least space between two neighbouring names, in points: about two word spaces at their size. About a point
    /// apart, no wider than the space between a name's own letters, "Exposure", "Contrast" and "Filtration" read as one
    /// word.
    static let gap: CGFloat = 6
    /// The names follow the text size this far and no further: larger names would make the row taller and push the
    /// selected tool's controls down the band, whose height is fixed.
    static let largestTextSize = DynamicTypeSize.xLarge

    /// The names' size in points.
    let size: CGFloat
    /// Whether a name of more than one word takes a line per word.
    let wordPerLine: Bool

    init(_ names: [String], rowWidth: CGFloat?, textSize: DynamicTypeSize) {
        let category = UIContentSizeCategory(min(textSize, Self.largestTextSize))
        let font = OrbitFonts.uiFont(.semibold, size: 11, relativeTo: .caption2,
                                     compatibleWith: UITraitCollection(preferredContentSizeCategory: category))
        guard let rowWidth, rowWidth > 0, !names.isEmpty else {
            size = font.pointSize
            wordPerLine = false
            return
        }
        let slot = rowWidth / CGFloat(names.count)
        // A line's width grows in proportion to its size (the names have no tracking), so one measure at the asked-for
        // size gives every smaller one.
        func width(_ line: some StringProtocol) -> CGFloat {
            ceil((String(line) as NSString).size(withAttributes: [.font: font]).width)
        }
        func largest(_ widths: [CGFloat]) -> CGFloat {
            var scale: CGFloat = 1
            for (left, right) in zip(widths, widths.dropFirst()) {
                scale = min(scale, (slot - Self.gap) / ((left + right) / 2))
            }
            for end in [widths.first, widths.last].compactMap({ $0 }) { scale = min(scale, slot / end) }
            return font.pointSize * scale
        }
        let oneLine = largest(names.map { width($0) })
        let split = largest(names.map { name in name.split(separator: " ").map { width($0) }.max() ?? 0 })
        size = max(oneLine, split)
        wordPerLine = split > oneLine
    }

    var font: Font {
        OrbitFonts.register()
        return .custom(OrbitFonts.Weight.semibold.rawValue, fixedSize: size)
    }

    /// The name as drawn.
    func text(_ name: String) -> String {
        wordPerLine ? name.replacingOccurrences(of: " ", with: "\n") : name
    }
}

/// Sets an Instant print's white card apart from a white screen with a hairline edge, in the thumbnails. The large views
/// draw the same edge with a margin and a soft shadow in `PrintZoom`.
private struct PrintCardEdge: ViewModifier {
    let isInstant: Bool

    func body(content: Content) -> some View {
        if isInstant {
            content.overlay(Rectangle().strokeBorder(Color.primary.opacity(0.22), lineWidth: 0.5))
        } else {
            content
        }
    }
}

/// A developed print as the Film screen's grid and the Journal show it: a thumbnail on the grid's gray.
struct RevealedPhoto: View {
    @Environment(JournalModel.self) private var model
    let filmID: UUID
    let sequence: Int
    /// Whether the decoded picture stays while the view is out of sight: only the Film screen's grid, which the photo
    /// view covers and which then reloads it in place. Every other print lets its picture go as it leaves the screen.
    var keepsPictureOutOfSight = false
    /// Whether the picture fills its frame, cropped, as in the Journal's round thumbnail, rather than fitting inside it.
    var fills = false
    /// Whether the view takes the print's own shape, upright or sideways, as in the Film screen's loose grid; until the
    /// print is decoded it takes its Camera's usual shape.
    var takesItsShape = false
    @State private var image: UIImage?
    @State private var failed = false
    /// The decoded print's width over its height, kept while the picture itself is let go out of sight.
    @State private var aspect: CGFloat?

    /// The longest side the print is decoded to, in pixels.
    private static let maximumPixels = 600

    /// What the shown picture depends on: a new print or an edit saved to it reloads it.
    private struct Load: Hashable {
        let revision: UUID
        let sequence: Int
    }

    var body: some View {
        if takesItsShape {
            picture.aspectRatio(aspect ?? defaultAspect, contentMode: .fit)
        } else {
            picture
        }
    }

    /// The Camera's usual shape: the Instant's card, square for the 6×6 and a sideways 3:2 for the Disposable.
    private var defaultAspect: CGFloat {
        switch model.film(filmID)?.camera.id {
        case .instant1970s: CGFloat(InstantPrintCard.width) / CGFloat(InstantPrintCard.height)
        case .mediumFormat6x6: 1
        default: 1.5
        }
    }

    private var picture: some View {
        ZStack {
            Rectangle().fill(Orbit.surface)
            if !model.hiddenFilms.contains(filmID), !failed, let image {
                if fills || takesItsShape {
                    Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill() }.clipped()
                } else {
                    Image(uiImage: image).resizable().scaledToFit()
                        .modifier(PrintCardEdge(isInstant: model.film(filmID)?.camera.id == .instant1970s))
                }
            } else if failed { Image(systemName: "exclamationmark.triangle").foregroundStyle(Orbit.label) }
            else { ProgressView().tint(.white) }
        }
        .task(id: Load(revision: model.mediaRevision, sequence: sequence)) {
            failed = false
            guard !model.hiddenFilms.contains(filmID) else { image = nil; return }
            do {
                let data = try await model.processor.photo(filmID: filmID, sequence: sequence)
                guard !Task.isCancelled, !model.hiddenFilms.contains(filmID) else { return }
                let pixels = Self.maximumPixels
                let decoded = await Task.detached(priority: .userInitiated) {
                    DisplayPhoto.image(data, maximumPixels: pixels)
                }.value
                guard !Task.isCancelled else { return }
                image = decoded
                if let decoded, decoded.size.height > 0 { aspect = decoded.size.width / decoded.size.height }
                failed = decoded == nil
            } catch { if !Task.isCancelled { failed = true } }
        }
        .onDisappear { if !keepsPictureOutOfSight { image = nil } }
        .accessibilityLabel("Developed photo \(sequence)")
    }
}

/// The photo view's print, on black, with Print Zoom. It is decoded to the screen's size and, once zoomed in past that,
/// to the print's own (`ZoomedPicture`). Another print, an edit saved to this one and a return from the Darkroom show it
/// whole; a change to another Film's media leaves the zoom and the sharp picture as they are.
private struct ZoomablePrint: View {
    @Environment(JournalModel.self) private var model
    let filmID: UUID
    let sequence: Int
    /// How many times the Darkroom has closed over the photo view; each shows the print whole, as the Photos app shows
    /// a photo whole after editing it, whether the edit was saved or not.
    let darkroomClosings: Int
    let swipe: ((Int) -> Void)?
    @Binding var reading: PrintZoomReading
    @State private var picture = ZoomedPicture()
    @State private var failed = false

    private struct Load: Hashable {
        let revision: UUID
        let sequence: Int
    }

    /// The print shown: another sequence, other bytes for this one, or the Darkroom closing shows it whole.
    private struct Shown: Hashable {
        let sequence: Int
        let print: Int
        let darkroomClosings: Int
    }

    var body: some View {
        let load = Load(revision: model.mediaRevision, sequence: sequence)
        ZStack {
            if !model.hiddenFilms.contains(filmID), !failed, let image = picture.shown {
                PrintZoom(image: image, printSize: picture.printSize,
                          cardEdge: model.film(filmID)?.camera.id == .instant1970s,
                          whole: Shown(sequence: sequence, print: picture.generation, darkroomClosings: darkroomClosings),
                          swipe: swipe, zoomed: {
                    reading = $0
                    picture.follow($0)
                })
            } else if failed { Image(systemName: "exclamationmark.triangle").foregroundStyle(Orbit.label) }
            else { ProgressView().tint(.white) }
        }
        .task(id: load) {
            // The picture shown stays until the next one is decoded, so a swipe to another print does not flash a spinner.
            failed = false
            guard !model.hiddenFilms.contains(filmID) else { picture.clear(); return }
            do {
                let data = try await model.processor.photo(filmID: filmID, sequence: sequence)
                guard !Task.isCancelled, !model.hiddenFilms.contains(filmID) else { return }
                let pixels = DisplayPhoto.fullScreenPixels
                // A screen-sized decode is too slow for the main actor, which it would hold up on every swipe.
                let decoded = await Task.detached(priority: .userInitiated) {
                    (DisplayPhoto.image(data, maximumPixels: pixels), DisplayPhoto.pixelSize(data))
                }.value
                guard !Task.isCancelled else { return }
                guard let image = decoded.0, let size = decoded.1 else { failed = true; return }
                picture.show(data, image: image, printSize: size, reading: PrintZoomReading())
            } catch { if !Task.isCancelled { failed = true } }
        }
        .onDisappear { picture.clear() }
    }
}

enum DisplayPhoto {
    /// The longest side of this iPhone's screen in pixels, which a full-screen print is decoded to, so it is sharp
    /// whichever way the iPhone is held.
    @MainActor static var fullScreenPixels: Int {
        let screen = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }.first
        guard let screen else { return 2_048 }
        return Int((max(screen.bounds.width, screen.bounds.height) * screen.scale).rounded(.up))
    }

    /// The longest side in pixels of a print's screen-sized picture, before Print Zoom needs more.
    nonisolated static let printPixels = 1600

    nonisolated static func image(_ data: Data, maximumPixels: Int = printPixels) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maximumPixels
              ] as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }
}

#if DEBUG
/// For hosted tests, which cannot read SwiftUI's accessibility tree: presses the photo view's Darkroom, and the Darkroom's
/// Cancel or Save once it can be pressed, through each button's own action, as a person would.
@MainActor @Observable final class PhotoViewProbe {
    var darkroomPresses = 0
    var cancelPresses = 0
    var savePresses = 0
    /// Whether the open Darkroom's Save can be pressed.
    var saveEnabled = false
}

/// A button drawn in `style` that a `PhotoViewProbe` count presses through the button's own action each time it changes,
/// as a tap would, and only while the button is enabled.
private struct ProbedButtonStyle<Style: ButtonStyle>: PrimitiveButtonStyle {
    let style: Style
    let presses: Int?
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        Button(configuration).buttonStyle(style)
            .onChange(of: presses) { if isEnabled { configuration.trigger() } }
    }
}

private struct PhotoViewProbeKey: EnvironmentKey {
    static let defaultValue: PhotoViewProbe? = nil
}

extension EnvironmentValues {
    var photoViewProbe: PhotoViewProbe? {
        get { self[PhotoViewProbeKey.self] }
        set { self[PhotoViewProbeKey.self] = newValue }
    }
}
#endif

struct PhotoView: View {
    @Environment(JournalModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    #if DEBUG
    @Environment(\.photoViewProbe) private var probe
    #endif
    let filmID: UUID
    let sequence: Int
    let isInstantReveal: Bool
    /// The Group Film whose Roll this print belongs to (v2); nil for a personal Film.
    @Environment(\.eventShooting) private var eventShooting
    @State private var shownSequence: Int
    @State private var editing = false
    /// Counts the Darkroom's closings, by Save or Cancel, each of which shows the print whole.
    @State private var darkroomClosings = 0
    @State private var discarding = false
    @State private var error: String?
    @State private var zoom = PrintZoomReading()

    init(filmID: UUID, sequence: Int, isInstantReveal: Bool = false) {
        self.filmID = filmID
        self.sequence = sequence
        self.isInstantReveal = isInstantReveal
        _shownSequence = State(initialValue: sequence)
    }

    /// Where the view is among the Film's developed prints. The Instant's reveal at the camera shows its one new print
    /// and moves nowhere, but counts it among the pack's prints as the Film screen does.
    private var navigation: PhotoNavigation {
        PhotoNavigation(developed: PhotoNavigation.developed(in: model.film(filmID)), shown: shownSequence)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if model.hiddenFilms.contains(filmID) { ProgressView("Removing photo").tint(.white).frame(maxHeight: .infinity) }
                else {
                    // Print Zoom (FR-22 with the 2026-10-29 amendment): swiping to the previous or next print only at the
                    // whole print, as in the Photos app, and never at the camera's reveal.
                    ZoomablePrint(filmID: filmID, sequence: shownSequence, darkroomClosings: darkroomClosings,
                                  swipe: isInstantReveal ? nil : { move(by: $0) }, reading: $zoom)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background { if isInstantReveal { packRing } }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(navigation.label)
                        .accessibilityValue(zoom.isZoomed ? "Zoomed in" : "")
                        .accessibilityAddTraits(.isImage)
                        .accessibilityIdentifier("photo-view-image")
                        .accessibilityActions {
                            // Only the moves there are: none at the ends, and none at the camera's reveal.
                            if !isInstantReveal, navigation.previous != nil {
                                Button("Previous photo") { move(by: -1) }
                            }
                            if !isInstantReveal, navigation.next != nil {
                                Button("Next photo") { move(by: 1) }
                            }
                        }
                }
                if let error { OrbitNote(.error, error).padding(.horizontal, Orbit.gutter).padding(.top, 8) }
            }
            .safeAreaBar(edge: .bottom) {
                // Darkroom, white, and Discard, as labelled round actions (H03). An event Roll's print has neither: event
                // pictures are never edited in Immersia (v2 PRD section 2.2), and its shooter withdraws rather than discards.
                if eventShooting == nil {
                HStack(spacing: 48) {
                    Button("Darkroom", systemImage: "slider.horizontal.3") { editing = true }
                        #if DEBUG
                        .buttonStyle(ProbedButtonStyle(style: OrbitLabelledActionStyle(emphasized: true),
                                                       presses: probe?.darkroomPresses))
                        #else
                        .buttonStyle(OrbitLabelledActionStyle(emphasized: true))
                        #endif
                        .disabled(model.hiddenFilms.contains(filmID))
                    Button("Discard", systemImage: "trash") { discarding = true }
                        .buttonStyle(OrbitLabelledActionStyle())
                        .disabled(model.hiddenFilms.contains(filmID))
                }
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .padding(.top, 8)
                }
            }
            .background(Color.black.ignoresSafeArea())
            // The photo view is black as the Photos app is: its progress and errors draw for that.
            .environment(\.colorScheme, .dark)
            .navigationTitle("Photo \(shownSequence)").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Photo \(shownSequence)").orbitFont(.headline).foregroundStyle(.white)
                        .accessibilityAddTraits(.isHeader)
                }
                ToolbarItem(placement: .cancellationAction) {
                    // At the camera's reveal Done is white, since it goes back to the camera (F01).
                    Button("Done") { dismiss() }
                        .buttonStyle(OrbitPillStyle(kind: isInstantReveal ? .white : .standard, inBar: true))
                }
                .sharedBackgroundVisibility(.hidden)
            }
            .toolbarBackground(.hidden, for: .navigationBar)
            .sheet(isPresented: $editing) { DarkroomView(filmID: filmID, sequence: shownSequence) }
            .onChange(of: editing) { _, editing in if !editing { darkroomClosings += 1 } }
            .orbitConfirmation(isPresented: $discarding, symbol: "photo", title: "Discard photo \(shownSequence)?",
                               message: PrivacyCopy.discard, confirm: "Discard", identifier: "confirm-discard-photo") {
                error = nil
                let discardedSequence = shownSequence
                model.perform {
                    try await model.remove(filmID, sequence: discardedSequence)
                    let remaining = PhotoNavigation.developed(in: model.film(filmID))
                    if !isInstantReveal,
                       let nearest = PhotoNavigation.afterDiscarding(discardedSequence, remaining: remaining) {
                        shownSequence = nearest
                    } else { dismiss() }
                } failure: { error = $0 }
            }
        }
    }

    /// The thin ring around a print revealed at the camera (F01): how much of the pack is used.
    private var packRing: some View {
        OrbitRing(progress: model.film(filmID)?.progress ?? 0, lineWidth: 3)
            .frame(width: 340, height: 340)
    }

    private func move(by offset: Int) {
        guard !isInstantReveal, let target = offset < 0 ? navigation.previous : navigation.next else { return }
        error = nil
        shownSequence = target
        // VoiceOver reads the print it moved to, as it would after a swipe.
        AccessibilityNotification.LayoutChanged().post()
    }
}

/// A Film's developed prints as the photo view moves through them (FR-22): capture order, sealed and discarded frames
/// left out.
struct PhotoNavigation: Equatable {
    /// The developed prints' sequence numbers, in capture order.
    let developed: [Int]
    let shown: Int

    static func developed(in film: Film?) -> [Int] {
        film?.captures.filter { $0.revealState == .revealed && !$0.isDiscarded }.map(\.sequenceNumber).sorted() ?? []
    }

    private var index: Int? { developed.firstIndex(of: shown) }

    /// What VoiceOver reads: the print's frame number, then its place among the developed prints, "Photo 12, 11 of 11".
    var label: String { "Photo \(shown), \((index ?? 0) + 1) of \(developed.count)" }

    var previous: Int? { index.flatMap { $0 > 0 ? developed[$0 - 1] : nil } }
    var next: Int? { index.flatMap { $0 + 1 < developed.count ? developed[$0 + 1] : nil } }

    /// The print to show once `discarded` is gone, as the Photos app does: the next later print, else the nearest earlier
    /// one, else none, and the view closes.
    static func afterDiscarding(_ discarded: Int, remaining: [Int]) -> Int? {
        remaining.first { $0 > discarded } ?? remaining.last { $0 < discarded }
    }
}

struct DarkroomView: View {
    @Environment(JournalModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    #if DEBUG
    @Environment(\.photoViewProbe) private var probe
    #endif
    let filmID: UUID
    let sequence: Int
    @State private var recipe = DarkroomRecipe.original
    @State private var process = PhotoPrintProcess.color
    /// The print as the recipe makes it, with Print Zoom's sharper picture once zoomed in.
    @State private var picture = ZoomedPicture()
    @State private var zoom = PrintZoomReading()
    @State private var tool = PrintTool.exposure
    @State private var rendering = false
    @State private var renderTask: Task<Void, Never>?
    @State private var renderID = UUID()
    /// Whether the print has changed under the crop box, which showed the change itself: its picture is made as Adjust is
    /// left, and the crop box stays in its place until then, so the print from before the change never shows.
    @State private var cropBoxStandsIn = false
    @State private var error: String?
    /// The print the crop box sits over, made once for the recipe's other edits.
    @State private var uncropped: UncroppedPrint?
    /// The crop box's shape. It is the Darkroom's choice while it is open, read back from the crop when the print is.
    @State private var shape = CropShape.freeform
    @State private var upright = false
    @State private var shapeRead = false
    /// The crop shapes wholly in sight in their row, the ones that show the Large Content Viewer.
    @State private var shapesInSight = Set<CropShape>()
    /// The width of the crop shapes' row as it shows on screen, which its scroll view does not propose to the shapes; nil
    /// until the row is first laid out.
    @State private var shapeRowWidth: CGFloat?
    /// Whether the straighten dial is moving, which shows the crop box's grid.
    @State private var dialing = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var camera: CameraID? { model.film(filmID)?.camera.id }
    private var isInstant: Bool { camera == .instant1970s }
    /// The 6×6 crops square only (DEC-11, the captain, 2026-10-29, "8A").
    private var isSquareOnly: Bool { camera == .mediumFormat6x6 }

    /// Captions sit beside their sliders through the extra large text size, which keeps the tallest tool inside the
    /// band at the default size; at larger sizes they sit above their sliders and the band scrolls.
    private var captionsBeside: Bool { dynamicTypeSize <= .xLarge }

    enum PrintTool: String, CaseIterable, Identifiable {
        case exposure = "Exposure", contrast = "Contrast", filtration = "Filtration", adjust = "Adjust"
        case saturation = "Saturation", vignette = "Vignette", toning = "Chemical toning"
        var id: Self { self }
        var symbol: String {
            switch self {
            case .exposure: "sun.max"
            case .contrast: "circle.lefthalf.filled"
            case .filtration: "camera.filters"
            case .adjust: "crop.rotate"
            case .saturation: "slider.horizontal.3"
            case .vignette: "circle.dashed"
            case .toning: "drop"
            }
        }

        /// The tools a print offers: Filtration and Saturation on a color print only, and Chemical toning only where its
        /// process takes it.
        static func offered(for process: PhotoPrintProcess) -> [PrintTool] {
            allCases.filter { tool in
                switch tool {
                case .filtration, .saturation: process == .color
                case .toning: process.supportsChemicalToning
                case .exposure, .contrast, .adjust, .vignette: true
                }
            }
        }
    }

    var body: some View {
        NavigationStack {
            DarkroomLayout(rendering: rendering, error: error) {
                printPreview
            } tools: {
                tools
            } controls: {
                if !recipe.dodgeBurnMasks.isEmpty {
                    Text("This print keeps its earlier Dodge/Burn strokes until Reset to Original.")
                        .orbitFont(.footnote).foregroundStyle(Orbit.body)
                        .accessibilityIdentifier("darkroom-legacy-strokes-note")
                }
                heading
                controls
            } resetToOriginal: {
                recipe.resetToOriginal()
                shapeRead = false
                readShape()
                render()
            }
            .navigationTitle("Darkroom").navigationBarTitleDisplayMode(.inline)
            .orbitSheetGround(screen: true)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { cancel() }
                        #if DEBUG
                        .buttonStyle(ProbedButtonStyle(style: OrbitPillStyle(inBar: true), presses: probe?.cancelPresses))
                        #else
                        .buttonStyle(OrbitPillStyle(inBar: true))
                        #endif
                }
                .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .confirmationAction) {
                    // The Darkroom's main action, in cream (I01).
                    Button("Save") { save() }
                        #if DEBUG
                        .buttonStyle(ProbedButtonStyle(style: OrbitSaveStyle(), presses: probe?.savePresses))
                        #else
                        .buttonStyle(OrbitSaveStyle())
                        #endif
                        .disabled(!canSave)
                }
                .sharedBackgroundVisibility(.hidden)
            }
            #if DEBUG
            .onChange(of: canSave, initial: true) { probe?.saveEnabled = canSave }
            #endif
            .holdsPortraitOrientationPreservingCurrent()
            .orbitSheet(screen: true)
            .task {
                do {
                    process = try model.repository.photoPrintProcess(filmID: filmID)
                    recipe = try model.repository.darkroomRecipe(filmID: filmID, sequence: sequence)
                    render()
                }
                catch { self.error = FailureCopy.message(for: error) }
            }
            .task(id: tool == .adjust && !isInstant ? UncroppedPrint.recipe(for: recipe) : nil) { await makeUncropped() }
            .onChange(of: tool) {
                zoom = PrintZoomReading()
                picture.follow(zoom)
                if cropBoxStandsIn { render() }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
                closeDarkroom()
            }
            .onDisappear { renderTask?.cancel(); picture.clear(); uncropped = nil; closeDarkroom() }
        }
    }

    private var canSave: Bool { !rendering && !model.hiddenFilms.contains(filmID) }

    private func cancel() {
        renderTask?.cancel()
        dismiss()
    }

    private func save() {
        error = nil
        model.perform {
            _ = try await model.processor.saveRecipe(filmID: filmID, sequence: sequence, recipe: recipe)
            model.mediaRevision = UUID()
            dismiss()
        } failure: { error = $0 }
    }

    /// The print in its one region: in Adjust the crop box over the print (an Instant only turns, so it shows its print),
    /// and on every other tool the print with Print Zoom, which looks closer without changing it and shows the whole
    /// print again on another tool (the captain, 2026-10-29, "3A").
    @ViewBuilder private var printPreview: some View {
        if model.hiddenFilms.contains(filmID) {
            ProgressView()
        } else if tool == .adjust || cropBoxStandsIn, let uncropped = cropBoxPrint {
            CropEditor(print: uncropped, quarterTurns: recipe.rotationQuarterTurns ?? 0, crop: recipe.crop,
                       degrees: recipe.straighteningDegrees ?? 0, ratio: cropRatio, square: isSquareOnly,
                       dialing: dialing) { crop in
                recipe.crop = crop
                render()
            }
        } else if let image = picture.shown {
            // An Instant print only turns in Adjust, so it shows there unzoomed, in the same place.
            PrintZoom(image: image, printSize: picture.printSize, cardEdge: isInstant, whole: tool, zooms: tool != .adjust,
                      zoomed: {
                zoom = $0
                picture.follow($0)
            })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Photo \(sequence), print preview")
            .accessibilityValue(zoom.isZoomed ? "Zoomed in" : "")
            .accessibilityAddTraits(.isImage)
        } else if error != nil, !rendering {
            // A print that cannot be made, such as one whose saved recipe is outside the limits, has no preview to wait for.
            Image(systemName: "exclamationmark.triangle").font(.largeTitle).foregroundStyle(.secondary)
                .accessibilityLabel("Print unavailable")
        } else { ProgressView() }
    }

    /// One button per tool in the fixed controls band, every tool in reach across the row.
    private var tools: some View {
        DarkroomToolRow(tools: PrintTool.offered(for: process), selection: $tool)
    }

    /// The selected tool's name, and on Adjust its two quarter-turn buttons beside it, which every print offers, the
    /// Instant's included. Where the crop takes shapes, the crop orientation button comes before them: here, not at the
    /// end of the shapes' row, it leaves that row the band's whole width, which all five shapes need to rest whole on a
    /// 375-point iPhone (`CropShapeRow`).
    private var heading: some View {
        HStack {
            Text(tool.rawValue).font(.orbit(size: 13, weight: .bold, relativeTo: .footnote)).foregroundStyle(.white)
            if tool == .adjust {
                Spacer()
                if !isInstant, !isSquareOnly {
                    Self.roundButton("Crop orientation", systemImage: upright ? "rectangle.portrait" : "rectangle") {
                        upright.toggle()
                        reshape()
                    }
                    .disabled(!shape.turns)
                    .accessibilityValue(upright ? "Upright" : "Sideways")
                    .accessibilityIdentifier("darkroom-crop-orientation")
                }
                Self.roundButton("Rotate left", systemImage: "rotate.left") { turn(left: true) }
                    .accessibilityIdentifier("darkroom-rotate-left")
                Self.roundButton("Rotate right", systemImage: "rotate.right") { turn(left: false) }
                    .accessibilityIdentifier("darkroom-rotate-right")
            }
        }
        .buttonStyle(OrbitCircleButtonStyle())
        .frame(minHeight: 44)
    }

    /// One of Adjust's round buttons: its icon inside the 44-point circle the bordered style draws around it, a whole tap
    /// target. Like the tool row's icons it stops growing with the text size at the largest ordinary size, where it still
    /// fits its circle, and the Large Content Viewer shows it larger. The viewer is the button's: inside its label it never
    /// showed (Evidence/NativeApp/large-content-viewer-lift-091.md).
    private static func roundButton(_ title: String, systemImage: String,
                                    action: @escaping @MainActor () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage).labelStyle(.iconOnly).frame(width: 44, height: 44)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .largeContentViewer(action: action)
    }

    @ViewBuilder private var controls: some View {
        switch tool {
        case .exposure:
            DialValue(text: StopsText.shown(recipe.printExposureStops))
            Slider(value: Binding(get: { recipe.printExposureStops }, set: {
                recipe.printExposureStops = StopsText.tenths($0, in: DarkroomLimits.printExposureStops)
            }), in: DarkroomLimits.printExposureStops, step: DarkroomLimits.exposureStep, onEditingChanged: { if !$0 { render() } })
                .accessibilityLabel("Print exposure")
                .accessibilityValue(StopsText.spoken(recipe.printExposureStops))
        case .contrast:
            ContrastGrades(grade: Binding(get: { recipe.contrastGrade }, set: { recipe.contrastGrade = $0; render() }))
        case .filtration:
            captionedSliders {
                filtrationSlider("Cyan", path: \.cyan)
                filtrationSlider("Magenta", path: \.magenta)
                filtrationSlider("Yellow", path: \.yellow)
            }
        case .saturation:
            DialValue(text: "\(recipe.saturation ?? 0)")
            Slider(value: Binding(get: { Double(recipe.saturation ?? 0) }, set: {
                let value = Int($0.rounded())
                recipe.saturation = value == 0 ? nil : value
            }), in: Double(DarkroomLimits.saturation.lowerBound)...Double(DarkroomLimits.saturation.upperBound),
                step: Double(DarkroomLimits.saturationStep),
                onEditingChanged: { if !$0 { render() } })
                .accessibilityLabel("Saturation")
                .accessibilityValue("\(recipe.saturation ?? 0)")
        case .vignette:
            DialValue(text: StopsText.shown(recipe.vignetteStops ?? 0))
            Slider(value: Binding(get: { recipe.vignetteStops ?? 0 }, set: {
                let value = StopsText.tenths($0, in: DarkroomLimits.vignetteStops)
                recipe.vignetteStops = value == 0 ? nil : value
            }), in: DarkroomLimits.vignetteStops, step: DarkroomLimits.vignetteStep,
                onEditingChanged: { if !$0 { render() } })
                .accessibilityLabel("Vignette")
                .accessibilityValue(StopsText.spoken(recipe.vignetteStops ?? 0))
        case .toning:
            ToningChoice(chemistry: Binding(get: { recipe.chemicalToning?.chemistry }, set: {
                recipe.chemicalToning = $0.map { ChemicalToning(chemistry: $0, amount: 0.5) }; render()
            }))
            if recipe.chemicalToning != nil {
                Slider(value: Binding(get: { recipe.chemicalToning?.amount ?? 0 }, set: {
                    recipe.chemicalToning?.amount = $0
                }), in: 0...1, onEditingChanged: { if !$0 { render() } }).accessibilityLabel("Toning amount")
            }
        case .adjust:
            // The turn and crop orientation buttons are beside the heading. The shapes come first, except on the 6×6,
            // whose crop stays square, and the straighten dial follows; with their text stopping at the largest ordinary
            // size, both are in view when Adjust opens at every text size.
            if !isInstant {
                if !isSquareOnly { shapes }
                StraightenDial(degrees: Binding(get: { recipe.straighteningDegrees ?? 0 }, set: {
                    recipe.straighteningDegrees = $0 == 0 ? nil : $0
                })) { editing in
                    dialing = editing
                    if !editing { render() }
                }
            }
        }
    }

    /// The crop box's shapes across the band's whole width, each as `CropShapeRow` sizes it, all five whole at the default
    /// text size on every iPhone. Where the row is wider than the band, at larger text sizes, it scrolls sideways, and the
    /// chosen shape is scrolled whole into view whenever the row appears or the shape changes; the band itself does not
    /// move.
    private var shapes: some View {
        ScrollViewReader { row in
            ScrollView(.horizontal) {
                CropShapeRow(width: shapeRowWidth) {
                    ForEach(CropShape.allCases, id: \.self) { choice in
                        Button { choose(choice) } label: {
                            Text(choice.rawValue).font(.orbit(size: 13, weight: .bold, relativeTo: .footnote)).lineLimit(1)
                                .frame(maxWidth: .infinity, minHeight: 34)
                                .background(shape == choice ? Color.white : Orbit.button, in: Capsule())
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(shape == choice ? Color.black : Color.white)
                        .accessibilityLabel(Self.spoken(choice))
                        .accessibilityAddTraits(shape == choice ? .isSelected : [])
                        .accessibilityIdentifier("darkroom-crop-shape-\(choice.rawValue)")
                        .largeContentViewer(shows: shapesInSight.contains(choice)) { choose(choice) }
                        // 0.99 rather than 1, so rounding cannot take the viewer from a shape the row shows whole; the
                        // hundredth it can leave hidden, under a point, lies over the band's inset, where no control is.
                        .onScrollVisibilityChange(threshold: 0.99) { inSight in
                            if inSight { shapesInSight.insert(choice) } else { shapesInSight.remove(choice) }
                        }
                        .id(choice)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { shapeRowWidth = $0 }
            // The shapes stop growing at the largest ordinary text size, as the tool row does, so the straighten dial
            // under them is in view when Adjust opens at every size; the Large Content Viewer shows them larger.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityIdentifier("darkroom-crop-shapes")
            .onAppear { row.scrollTo(shape) }
            .onChange(of: shape) { _, chosen in withAnimation { row.scrollTo(chosen) } }
            .onChange(of: dynamicTypeSize) { row.scrollTo(shape) }
        }
    }

    /// "4 by 3" for "4:3", as VoiceOver should read a shape.
    private static func spoken(_ shape: CropShape) -> String {
        shape.rawValue.replacingOccurrences(of: ":", with: " by ")
    }

    /// Width over height for the crop box, in the turned print's pixels; nil for Freeform.
    private var cropRatio: Double? {
        guard let size = turnedPrintSize else { return nil }
        return isSquareOnly ? 1 : shape.ratio(printSize: size, upright: upright)
    }

    /// The print's size as it is turned, once the print the crop box sits over is made.
    private var turnedPrintSize: CGSize? {
        guard let size = uncropped?.pixelSize else { return nil }
        return (recipe.rotationQuarterTurns ?? 0) % 2 == 0 ? size : CGSize(width: size.height, height: size.width)
    }

    private func choose(_ choice: CropShape) {
        shape = choice
        reshape()
    }

    /// Gives the crop the chosen shape, about as big as it was and where it was (`CropGeometry.reshaped`).
    private func reshape() {
        guard let size = turnedPrintSize, let ratio = cropRatio else { return }
        let rect = CropGeometry.reshaped(CropGeometry.rect(recipe.crop, printSize: size), ratio: ratio, printSize: size)
        recipe.crop = CropGeometry.crop(rect, printSize: size, square: isSquareOnly)
        render()
    }

    /// Turns the print a quarter, its crop with it; a shape with a ratio turns too, so it still fits the crop.
    private func turn(left: Bool) {
        if left { recipe.rotateLeft() } else { recipe.rotateRight() }
        upright.toggle()
        render()
    }

    /// Reads the shape back from the saved crop, once the print's size is known.
    private func readShape() {
        guard !shapeRead, let size = turnedPrintSize else { return }
        (shape, upright) = CropGeometry.shape(of: recipe.crop, printSize: size)
        shapeRead = true
    }

    /// Makes the print the crop box sits over, for the recipe's other edits as they are.
    private func makeUncropped() async {
        guard tool == .adjust, !isInstant, uncropped?.matches(recipe) != true else { readShape(); return }
        let flat = UncroppedPrint.recipe(for: recipe)
        do {
            let preview = try await model.processor.preview(filmID: filmID, sequence: sequence, recipe: flat,
                                                            maximumPixels: DisplayPhoto.fullScreenPixels)
            guard !Task.isCancelled else { return }
            let picture = ZoomedPicture()
            picture.show(preview, of: flat, reading: PrintZoomReading(), print: print(of: flat))
            uncropped = UncroppedPrint(recipe: flat, picture: picture, pixelSize: preview.printSize)
            readShape()
        } catch { if !Task.isCancelled { self.error = FailureCopy.message(for: error) } }
    }

    /// The space between a caption and the control beside it.
    private static let captionSpacing: CGFloat = 12

    /// A tool's captioned controls: the rows of a grid through the extra large text size, so the controls beside their
    /// captions line up; at larger sizes the content as it is, each caption above its control.
    @ViewBuilder private func captionedSliders(@ViewBuilder _ content: () -> some View) -> some View {
        if captionsBeside {
            Grid(alignment: .leading, horizontalSpacing: Self.captionSpacing) { content() }
        } else {
            content()
        }
    }

    /// A caption and its control: one grid row through the extra large text size, the caption above it beyond.
    @ViewBuilder private func captioned(_ caption: some View, _ control: some View) -> some View {
        if captionsBeside {
            GridRow { caption; control }
        } else {
            VStack(alignment: .leading) { caption; control }
        }
    }

    private func filtrationSlider(_ name: String, path: WritableKeyPath<ColorFiltration, Double>) -> some View {
        captioned(Text(name).font(.orbit(size: 13, weight: .semibold, relativeTo: .caption)).foregroundStyle(Orbit.body), Slider(value: Binding(get: { (recipe.colorFiltration ?? ColorFiltration())[keyPath: path] }, set: {
            var filtration = recipe.colorFiltration ?? ColorFiltration()
            filtration[keyPath: path] = $0
            recipe.colorFiltration = filtration
        }), in: DarkroomLimits.colorFiltration, step: 1, onEditingChanged: { if !$0 { render() } }).accessibilityLabel(name))
    }

    private func render() {
        renderTask?.cancel()
        let id = UUID()
        renderID = id
        if tool == .adjust, cropBoxPrint != nil {
            cropBoxStandsIn = true
            rendering = false
            error = nil
            return
        }
        let selected = recipe
        rendering = true
        renderTask = Task {
            do {
                let preview = try await model.processor.preview(filmID: filmID, sequence: sequence, recipe: selected,
                                                                maximumPixels: DisplayPhoto.printPixels)
                guard !Task.isCancelled, renderID == id, !model.hiddenFilms.contains(filmID) else { return }
                picture.show(preview, of: selected, reading: zoom, print: print(of: selected))
                error = nil
            } catch { if !Task.isCancelled { self.error = FailureCopy.message(for: error) } }
            if renderID == id { rendering = false; cropBoxStandsIn = false }
        }
    }

    /// The print the crop box shows, where it can: every print but an Instant's, once made for the edits as they are.
    private var cropBoxPrint: UncroppedPrint? {
        guard !isInstant, let uncropped, uncropped.matches(recipe) else { return nil }
        return uncropped
    }

    /// Makes the print itself, for a look closer than the preview's.
    private func print(of recipe: DarkroomRecipe) -> @Sendable () async throws -> Data {
        { [processor = model.processor, filmID, sequence] in
            try await processor.darkroomPrint(filmID: filmID, sequence: sequence, recipe: recipe)
        }
    }

    private func closeDarkroom() {
        Task { [processor = model.processor] in await processor.closeDarkroom() }
    }
}

/// A Darkroom value as its dial shows it (I01): the number large, its unit small, one text for VoiceOver.
private struct DialValue: View {
    let text: String

    var body: some View {
        let parts = text.split(separator: " ", maxSplits: 1).map(String.init)
        let value = parts.first ?? text
        let number = Text(value).font(.orbit(.title)).tracking(OrbitType.title.tracking)
        let unit = Text(parts.count > 1 ? " " + parts[1] : "").font(.orbit(.footnote)).foregroundStyle(Orbit.label)
        Text("\(number)\(unit)")
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .accessibilityLabel(text)
    }
}

/// Adjust's crop shapes in a row, each a pill as wide as its name with the same inset at each side of every name.
/// Orbit's inset is 12 points; where that makes the row wider than the room it has, the insets narrow alike until it
/// fits, down to 8 points, the inset the shapes had when the captain approved them on 2026-10-29. So all five rest whole
/// at the default text size on a 375-point iPhone, where the band leaves them 319 points and Orbit's insets would need
/// 331; at larger text sizes, where no inset fits, the row is wider than its room and its scroll view scrolls it.
private struct CropShapeRow: Layout {
    /// The room the row has: the width of the scroll view around it, which proposes no width to what it scrolls. Until
    /// it is read the row takes the narrowest insets, so that once it is read the row only widens, and only where it
    /// then fits whole, which cannot leave the scroll view scrolled past the row's end.
    let width: CGFloat?
    private static let spacing: CGFloat = 5
    private static let insets: ClosedRange<CGFloat> = 8...12

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let names = subviews.map { $0.sizeThatFits(.unspecified) }
        return CGSize(width: rowWidth(names, inset: inset(for: names)), height: names.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let names = subviews.map { $0.sizeThatFits(.unspecified) }
        let inset = inset(for: names)
        var x = bounds.minX
        for (subview, name) in zip(subviews, names) {
            let width = name.width + 2 * inset
            subview.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading,
                          proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width + Self.spacing
        }
    }

    private func rowWidth(_ names: [CGSize], inset: CGFloat) -> CGFloat {
        names.reduce(0) { $0 + $1.width + 2 * inset } + Self.spacing * CGFloat(max(names.count - 1, 0))
    }

    /// The widest inset of `insets` at which the row fits `width`, and the narrowest where none does.
    private func inset(for names: [CGSize]) -> CGFloat {
        guard let width, !names.isEmpty else { return Self.insets.lowerBound }
        let room = width - rowWidth(names, inset: 0)
        return min(max(room / CGFloat(2 * names.count), Self.insets.lowerBound), Self.insets.upperBound)
    }
}

/// The contrast grades (I02): Original, then the grades as round buttons, the chosen one white with a ring.
private struct ContrastGrades: View {
    @Binding var grade: Int?

    var body: some View {
        VStack(spacing: 10) {
            Button("Original") { grade = nil }
                .buttonStyle(GradeStyle(selected: grade == nil, round: false))
                .accessibilityLabel("Contrast grade, Original")
                .accessibilityAddTraits(grade == nil ? .isSelected : [])
            HStack(spacing: 8) {
                ForEach(DarkroomLimits.contrastGrades, id: \.self) { value in
                    Button(String(value)) { grade = value }
                        .buttonStyle(GradeStyle(selected: grade == value, round: true))
                        .accessibilityLabel("Contrast grade, Grade \(value)")
                        .accessibilityAddTraits(grade == value ? .isSelected : [])
                }
            }
        }
        .frame(maxWidth: .infinity)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private struct GradeStyle: ButtonStyle {
        let selected: Bool
        let round: Bool

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .font(.orbit(size: round ? 15 : 14, weight: .bold, relativeTo: .callout))
                .foregroundStyle(selected ? Color.black : Color.white)
                .padding(.horizontal, round ? 0 : 18)
                .frame(minWidth: 44, minHeight: round ? 44 : 40)
                .background(selected ? Color.white : configuration.isPressed ? Orbit.pressed : Orbit.button, in: Capsule())
                .background { if selected { Capsule().strokeBorder(Color.white, lineWidth: 2).padding(-6) } }
                .frame(minHeight: 44)
                .contentShape(Capsule())
        }
    }
}

/// Chemical toning (I05): None and each chemistry as pills, the chosen one white.
private struct ToningChoice: View {
    @Binding var chemistry: ChemicalToning.Chemistry?

    var body: some View {
        HStack(spacing: 8) {
            option("None", nil)
            ForEach(ChemicalToning.Chemistry.allCases, id: \.self) { option($0.rawValue.capitalized, $0) }
        }
        .frame(maxWidth: .infinity)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Chemical toning")
    }

    private func option(_ title: String, _ value: ChemicalToning.Chemistry?) -> some View {
        Button { chemistry = value } label: {
            Text(title).font(.orbit(size: 14, weight: .bold, relativeTo: .callout))
                .foregroundStyle(chemistry == value ? Color.black : Color.white)
                .padding(.horizontal, 16).frame(minHeight: 40)
                .background(chemistry == value ? Color.white : Orbit.button, in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chemistry == value ? .isSelected : [])
    }
}

/// The Darkroom's Save (I01): the cream main action as a bar pill.
private struct OrbitSaveStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.orbit(size: 14, weight: .bold, relativeTo: .callout))
            .foregroundStyle(isEnabled ? Color.black : Orbit.smallest)
            .padding(.horizontal, 20).frame(minHeight: 44)
            .background(isEnabled ? (configuration.isPressed ? Orbit.creamPressed : Orbit.cream) : Orbit.creamDisabled,
                        in: Capsule())
            .contentShape(Capsule())
            .fixedSize()
    }
}

/// Reset to Original (I01): plain words under the band.
private struct DarkroomResetStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.titleOnly)
            .font(.orbit(size: 15, weight: .semibold, relativeTo: .body))
            .foregroundStyle(configuration.isPressed ? Orbit.label : Orbit.body)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }
}
