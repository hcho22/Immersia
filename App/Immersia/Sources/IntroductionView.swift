import FilmDomain
import MediaCatalog
import SwiftUI

/// The introduction (PRD 2.1 FR-02): one practice picture of a sample scene, sealed, developed while the person
/// waits, then shown as each Camera makes it. The practice picture is the app's own: it opens no camera, makes no Film,
/// uses no Trial and is saved nowhere.
struct IntroductionView: View {
    @Environment(JournalModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Skip and Not now, which open the Film Journal.
    let leave: () -> Void
    /// Choose my first Film, with the Camera of the last look shown.
    let choose: (CameraID) -> Void

    enum Step: Hashable { case opening, practice, sealed, developing, print }
    @State private var step = Step.opening
    @State private var look = IntroductionLook.all[0]
    @State private var pictures: [String: UIImage] = [:]
    /// The shutter's blink, a moment of black between the practice picture and its sealed screen.
    @State private var blink = false
    @State private var openingWords: CGFloat = 0
    @AccessibilityFocusState private var heading: Step?

    /// How long the practice picture develops (the captain, 2026-12-13).
    static let developmentSeconds = 6

    var body: some View {
        Group {
            switch step {
            case .opening: opening
            case .practice: practice
            case .sealed: sealed
            case .developing: developing
            case .print: PrintStep(pictures: pictures, look: $look, heading: $heading, leave: leave) { choose(look.camera) }
            }
        }
        .transition(.opacity)
        .overlay { if blink { Color.black.ignoresSafeArea() } }
        .orbitGround()
        .foregroundStyle(.white)
        .holdsPortraitOrientationPreservingCurrent()
        .task { await loadPictures() }
        // VoiceOver starts each step at its heading, once the step has drawn.
        .task(id: step) {
            try? await Task.sleep(for: .milliseconds(300))
            heading = step
        }
    }

    private func go(to next: Step) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { step = next }
    }

    private func loadPictures() async {
        guard let catalog = model.mediaCatalog else { return }
        for id in [IntroductionLook.scene] + IntroductionLook.all.map(\.id) where pictures[id] == nil {
            pictures[id] = await Task.detached(priority: .userInitiated) {
                (try? catalog.resolve(id: id).data()).flatMap { DisplayPhoto.image($0) }
            }.value
        }
    }

    private var opening: some View {
        IntroductionScreen(leave: ("Skip", leave)) { room in
            // The drawing gives up height first, so the words and the action stay on an iPhone SE's screen together.
            let drawing = max(min(room - openingWords - 24, 300), 200)
            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 0)
                ZStack {
                    OrbitDashedRing(lineWidth: 1, dash: [2, 6], color: Orbit.hairline)
                    Rectangle().fill(Orbit.sunken).overlay(FrameCorners().stroke(.white, lineWidth: 2))
                        .frame(width: 178, height: 178)
                    Circle().fill(Orbit.button).frame(width: 26, height: 26).offset(x: -107, y: -104)
                    Circle().fill(Orbit.pressed).frame(width: 16, height: 16).offset(x: 115, y: -94)
                    Circle().fill(Orbit.button).frame(width: 22, height: 22).offset(x: 131, y: 69)
                }
                .frame(width: 300, height: 300)
                .scaleEffect(drawing / 300)
                .frame(width: drawing, height: drawing)
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
                Spacer(minLength: 16)
                VStack(alignment: .leading, spacing: 14) {
                    Text("Your journal begins here.").orbitFont(.display)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($heading, equals: .opening)
                    Text("Take one practice picture.\nIt develops in \(Self.developmentSeconds) seconds.")
                        .orbitFont(.body).foregroundStyle(Orbit.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.bottom, 24)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { openingWords = $0 }
            }
            .padding(.horizontal, 24)
        } action: {
            Button("Take a practice picture") { go(to: .practice) }.primaryAction()
                .accessibilityIdentifier("introduction-begin")
        }
    }

    /// The shooting screen's layout with a still scene in its viewfinder: the camera never opens.
    private var practice: some View {
        PracticeStep(scene: pictures[IntroductionLook.scene], heading: $heading, leave: leave) {
            guard !blink else { return }
            guard !reduceMotion else { return go(to: .sealed) }
            blink = true
            Task {
                try? await Task.sleep(for: .milliseconds(170))
                step = .sealed
                blink = false
            }
        }
    }

    private var sealed: some View {
        IntroductionScreen(leave: ("Skip", leave)) { _ in
            VStack(alignment: .leading, spacing: 0) {
                StepHeading(title: "Your picture is sealed", step: .sealed, heading: $heading)
                Text("You cannot see it yet. A real Film stays sealed until you finish it and develop it.")
                    .orbitFont(.body).foregroundStyle(Orbit.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
                Spacer(minLength: 24)
                FilmRing(progress: 1, white: true) {
                    Text("1").orbitFont(.numeral).lineLimit(1)
                    Text("sealed exposure").font(.orbit(.footnote, weight: .semibold)).foregroundStyle(Orbit.onWhiteSecondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("1 sealed exposure")
                .accessibilityAddTraits(.isStaticText)
                Spacer(minLength: 24)
                SealedDots(sealed: 1, toTake: 0)
                Spacer(minLength: 24)
            }
            .padding(.horizontal, Orbit.gutter)
        } action: {
            Button("Develop Film", systemImage: "sparkles") { go(to: .developing) }.primaryAction()
                .accessibilityIdentifier("introduction-develop")
        }
    }

    private var developing: some View {
        IntroductionScreen(leave: nil) { _ in
            VStack(alignment: .leading, spacing: 0) {
                StepHeading(title: "Developing", step: .developing, heading: $heading)
                Spacer(minLength: 24)
                DevelopmentCountdown(seconds: Self.developmentSeconds).frame(maxWidth: .infinity)
                Spacer(minLength: 24)
            }
            .padding(.horizontal, Orbit.gutter)
        } action: {
            HStack(spacing: 14) {
                Circle().fill(.white).frame(width: 8, height: 8).accessibilityHidden(true)
                Text("There is nothing to do until it finishes.")
                    .font(.orbit(.callout)).foregroundStyle(Orbit.body)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24).padding(.vertical, 10)
            .frame(minHeight: 48)
            .background(Orbit.surface, in: RoundedRectangle(cornerRadius: 24))
        }
        .task {
            do { try await Task.sleep(for: .seconds(Self.developmentSeconds)) } catch { return }
            go(to: .print)
        }
    }
}

/// One step's frame: the way out at the top, its content centred in the room between, and its one action on the home
/// area. Content taller than its room scrolls, and at the accessibility sizes the action scrolls after it, so neither
/// covers the other.
private struct IntroductionScreen<Content: View, Action: View, Trailing: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let leave: (title: String, action: () -> Void)?
    /// The content, given the height between the bars.
    @ViewBuilder let content: (CGFloat) -> Content
    @ViewBuilder let action: Action
    @ViewBuilder let trailing: Trailing
    /// Whether the action stays on the home area at every text size, as the shutter does, whose size never changes.
    var pinsAction = false
    @State private var room: CGFloat = 0

    private var pinned: Bool { pinsAction || !dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                content(room).frame(maxWidth: .infinity, minHeight: pinned ? room : nil)
                if !pinned { action.padding(.horizontal, 24).padding(.vertical, 24) }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        // The container leaves the bars' insets out already.
        .onScrollGeometryChange(for: CGFloat.self) { $0.containerSize.height } action: { room = max($1, 0) }
        .safeAreaBar(edge: .top, spacing: 0) {
            HStack {
                if let leave {
                    Button(leave.title, action: leave.action).buttonStyle(OrbitPillStyle(inBar: true))
                        .accessibilityIdentifier("introduction-leave")
                }
                Spacer()
                trailing
            }
            .frame(minHeight: 44)
            .padding(.horizontal, Orbit.gutter)
        }
        .safeAreaBar(edge: .bottom, spacing: 0) {
            if pinned { action.padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 8) }
        }
    }
}

extension IntroductionScreen where Trailing == EmptyView {
    init(leave: (title: String, action: () -> Void)?, @ViewBuilder content: @escaping (CGFloat) -> Content,
         @ViewBuilder action: () -> Action) {
        self.init(leave: leave, content: content, action: action, trailing: { EmptyView() })
    }
}

/// A step's small label and title.
private struct StepHeading: View {
    let title: String
    let step: IntroductionView.Step
    let heading: AccessibilityFocusState<IntroductionView.Step?>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            OrbitSectionLabel("Practice • 6×6")
            Text(title).orbitFont(.title)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused(heading, equals: step)
        }
        .padding(.top, 16)
    }
}

/// The empty frame's four corners.
private struct FrameCorners: Shape {
    func path(in rect: CGRect) -> Path {
        let arm: CGFloat = 24
        var path = Path()
        for (x, y) in [(rect.minX, rect.minY), (rect.maxX, rect.minY), (rect.maxX, rect.maxY), (rect.minX, rect.maxY)] {
            path.move(to: CGPoint(x: x, y: y == rect.minY ? y + arm : y - arm))
            path.addLine(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: x == rect.minX ? x + arm : x - arm, y: y))
        }
        return path
    }
}

private struct PracticeStep: View {
    let scene: UIImage?
    let heading: AccessibilityFocusState<IntroductionView.Step?>.Binding
    let leave: () -> Void
    let take: () -> Void
    @State private var words: CGFloat = 0
    @State private var width: CGFloat = 0

    var body: some View {
        IntroductionScreen(leave: ("Skip", leave)) { room in
            VStack(spacing: 0) {
                // The Viewfinder area is four-thirds as tall as it is wide, as on the shooting screen, or what the words
                // leave of a shorter screen: at the largest text size an iPhone SE's is about a third as tall as it is wide,
                // which keeps the words clear of the shutter.
                let area = max(min(width * 4 / 3, room - words), width * 0.34)
                ZStack {
                    Orbit.sunken
                    Group {
                        if let scene { Image(uiImage: scene).resizable() } else { Color.black }
                    }
                    .frame(width: min(width, area), height: min(width, area))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Sample scene: a small stone statue in a red knitted hat and a red bib, among moss and rocks")
                    .accessibilityAddTraits(.isImage)
                }
                .frame(height: area)
                VStack(spacing: 4) {
                    Text("Every exposure is intentional.").orbitFont(.headline)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused(heading, equals: .practice)
                    Text("A sample scene. Your camera is off.").orbitFont(.footnote).foregroundStyle(Orbit.label)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24).padding(.vertical, 14)
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { words = $0 }
                Spacer(minLength: 0)
            }
            .padding(.top, 3)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        } action: {
            Button(action: take) { Color.clear.frame(width: 76, height: 76) }
                .buttonStyle(ShutterStyle(recording: false))
                .accessibilityLabel("Take the practice picture")
                .accessibilityIdentifier("introduction-shutter")
                .padding(.vertical, 8)
        } trailing: {
            HStack(spacing: 10) {
                Text("6×6").font(.orbit(size: 15, weight: .bold, relativeTo: .body))
                Text("1").font(.orbit(size: 14, weight: .extraBold, relativeTo: .body))
                    .frame(width: 40, height: 40)
                    .background { OrbitRing(progress: 1, lineWidth: 3) }
            }
            // At the size the shooting screen's own top bar keeps.
            .dynamicTypeSize(...DynamicTypeSize.large)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("6 by 6, 1 exposure left")
            .accessibilityShowsLargeContentViewer()
            .accessibilityAddTraits(.isStaticText)
        }
        .pinningAction()
    }
}

private extension IntroductionScreen {
    func pinningAction() -> Self {
        var screen = self
        screen.pinsAction = true
        return screen
    }
}

/// The practice picture developing: the ring fills over the whole wait, a second at a time where Reduce Motion is on.
private struct DevelopmentCountdown: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let seconds: Int
    @State private var start = Date()

    var body: some View {
        TimelineView(Schedule(start: start, step: reduceMotion ? 1 : 1 / 60)) { context in
            let elapsed = context.date.timeIntervalSince(start)
            // Reduce Motion's timeline turns on each whole second, and may land a little before it.
            let shown = reduceMotion ? (elapsed + 0.05).rounded(.down) : elapsed
            VStack(spacing: 4) {
                Image(systemName: "sparkles").font(.system(size: 34, weight: .light))
                WholeWords("Processing Film").orbitFont(.headline)
            }
            .multilineTextAlignment(.center)
            .modifier(CircleFit(minimum: 200))
            .background(Orbit.surface, in: Circle())
            // At the accessibility sizes "Processing" is wider than the smaller disc on an iPhone SE.
            .padding(dynamicTypeSize.isAccessibilitySize ? 30 : 50)
            .background(OrbitRing(progress: shown / Double(seconds), lineWidth: 16))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Processing Film")
        .accessibilityAddTraits(.isStaticText)
        .accessibilityIdentifier("introduction-developing")
    }

    private struct Schedule: TimelineSchedule {
        let start: Date
        let step: TimeInterval
        func entries(from startDate: Date, mode: Mode) -> PeriodicTimelineSchedule.Entries {
            PeriodicTimelineSchedule(from: start, by: step).entries(from: startDate, mode: mode)
        }
    }
}

/// The practice print, and the same picture in every other look.
private struct PrintStep: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let pictures: [String: UIImage]
    @Binding var look: IntroductionLook
    let heading: AccessibilityFocusState<IntroductionView.Step?>.Binding
    let leave: () -> Void
    let choose: () -> Void
    @State private var words: CGFloat = 0
    /// How far the first print has come up out of the paper.
    @State private var developed = false

    var body: some View {
        IntroductionScreen(leave: ("Not now", leave)) { room in
            VStack(spacing: 0) {
                print.frame(height: max(min(room - words, 360), 240))
                VStack(spacing: 0) {
                    about.padding(.horizontal, 24).padding(.top, 18)
                    OrbitSectionLabel("The same picture on every Camera")
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 24).padding(.top, 20)
                    strip.padding(.top, 6)
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { words = $0 }
            }
        } action: {
            Button("Choose my first Film", action: choose).primaryAction()
                .accessibilityIdentifier("introduction-choose")
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 1.2)) { developed = true }
        }
    }

    private var print: some View {
        Group {
            if let picture = pictures[look.id] {
                Image(uiImage: picture).resizable().scaledToFit()
            } else {
                Orbit.sunken.aspectRatio(1, contentMode: .fit)
            }
        }
        .saturation(developed ? 1 : 0.2)
        .brightness(developed ? 0 : -0.6)
        .opacity(developed ? 1 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 24).padding(.top, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(SpokenText.shown("Your practice picture, \(look.name)")))
        .accessibilityAddTraits(.isImage)
        .accessibilityIdentifier("introduction-print")
    }

    /// The look's name and words, in the room the longest of them takes, so the print keeps its size from look to look.
    /// At the accessibility sizes, where the print has its least height and the screen scrolls, only its own.
    private var about: some View {
        ZStack(alignment: .top) {
            ForEach(dynamicTypeSize.isAccessibilitySize ? [look] : IntroductionLook.all) { other in
                about(other).opacity(other == look ? 1 : 0).accessibilityHidden(other != look)
            }
        }
    }

    private func about(_ look: IntroductionLook) -> some View {
        VStack(spacing: 5) {
            Text(SpokenText.shown(look.name)).orbitFont(.heading)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused(heading, equals: look == self.look ? .print : nil)
            Text(look.description).orbitFont(.footnote).foregroundStyle(Orbit.label)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }

    private var strip: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: dynamicTypeSize.isAccessibilitySize ? 28 : 10) {
                    ForEach(IntroductionLook.all) { other in
                        Button {
                            look = other
                            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { scroll.scrollTo(other.id) }
                        } label: {
                            VStack(spacing: 9) { thumbnail(other); caption(other) }
                                .frame(minWidth: 62)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(SpokenText.shown(other.name)))
                        .accessibilityAddTraits(other == look ? [.isButton, .isSelected] : .isButton)
                        .accessibilityIdentifier(other.id)
                        .id(other.id)
                    }
                }
                .padding(.vertical, 8)
            }
            .contentMargins(.horizontal, 24, for: .scrollContent)
            .scrollIndicators(.hidden)
        }
    }

    private func caption(_ other: IntroductionLook) -> some View {
        Text(other.caption)
            .font(.orbit(size: 11, weight: .semibold, relativeTo: .caption2))
            .foregroundStyle(other == look ? Color.white : Orbit.label)
            .multilineTextAlignment(.center)
            .fixedSize()
    }

    private func thumbnail(_ other: IntroductionLook) -> some View {
        Color.clear.frame(width: 62, height: 62)
            .overlay {
                if let picture = pictures[other.id] {
                    Image(uiImage: picture).resizable().scaledToFill()
                        // The Instant's picture without its white card.
                        .scaleEffect(other.camera == .instant1970s ? 1.28 : 1)
                        .offset(y: other.camera == .instant1970s ? 8 : 0)
                } else {
                    Orbit.sunken
                }
            }
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(Orbit.hairline, lineWidth: 1))
            .overlay { if other == look { Circle().strokeBorder(.white, lineWidth: 2).padding(-5) } }
    }
}
