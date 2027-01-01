import FilmDomain
import ImmersiaServer
import SwiftUI

/// The Host's Load Film for a Group Film (v2 PRD V2-FR-10 to V2-FR-14): its title, one of the three photo Cameras with
/// its Camera Preview, the 6×6's Film Stock for everyone, its Rolls from the balance, an optional later Start Time, its
/// End Time and Reveal Delay, and the sharing rule. Load Film needs a connection; offline it says so and keeps every
/// choice.
struct GroupFilmLoadView: View {
    @Environment(\.groupFilms) private var groupFilms
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var camera: EventCamera = .disposable
    @State private var filmStock: EventFilmStock = .color
    /// The Rolls the Host set on the Stepper; until then the number follows the balance, which can arrive or grow while the
    /// screen is open.
    @State private var chosenRolls: Int?
    @State private var startsLater = false
    @State private var startsAt = Date.now.addingTimeInterval(7 * 24 * 3600)
    @State private var endsAt = Date.now.addingTimeInterval(6 * 3600)
    @State private var revealDelayHours = 0
    @State private var confirming = false
    @State private var sampling: CameraPackage?
    @State private var buyingRolls = false

    private var opens: Date { startsLater ? startsAt : .now }
    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// The balance as read for this screen; nil while it is not, which the screen never takes for 0 Rolls.
    private var balance: Int? { groupFilms.flatMap { $0.balanceReadFailed ? nil : $0.balance } }
    private var rolls: Int { chosenRolls ?? Self.openingRolls(balance: balance) }
    private var problem: String? {
        if trimmedTitle.isEmpty { return "Give the Film a title." }
        if startsLater && startsAt <= .now { return "The Start Time is in the past." }
        if endsAt <= opens { return "The End Time comes after the event opens." }
        if endsAt.timeIntervalSince(opens) > EndTime.longestShooting { return "Shooting lasts at most 7 days from the event's opening." }
        guard let balance else { return Self.balanceLine(groupFilms) }
        if rolls > balance { return RollsCopy.tooFew(balance) }
        return nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Load a Group Film").orbitFont(.title).accessibilityAddTraits(.isHeader)
                field("Film Title") {
                    TextField("Ana & Leo", text: $title)
                        .modifier(GroupFieldLook()).accessibilityIdentifier("group-title")
                }
                field("Camera") {
                    VStack(spacing: 10) {
                        ForEach(EventCamera.allCases, id: \.self) { option in cameraRow(option) }
                    }
                }
                if camera == .sixBySix {
                    field("Film Stock for everyone") {
                        Picker("Film Stock", selection: $filmStock) {
                            Text("Color").tag(EventFilmStock.color)
                            Text("Black and white").tag(EventFilmStock.blackAndWhite)
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("group-film-stock")
                    }
                }
                field("Rolls") {
                    Stepper(value: Binding(get: { rolls }, set: { chosenRolls = $0 }), in: 1...max(1, min(200, balance ?? 200))) {
                        Text("\(rolls) \(rolls == 1 ? "Roll" : "Rolls"), one for each guest").orbitFont(.body, weight: .semibold)
                    }
                    .accessibilityIdentifier("group-rolls")
                    Text("\(Self.balanceLine(groupFilms)) Rolls nobody takes come back at the End Time.")
                        .orbitFont(.footnote).foregroundStyle(Orbit.label)
                    // The balance too small for the Rolls wanted: buy Rolls or set aside fewer (section 7).
                    BuyRollsButton(buying: $buyingRolls)
                }
                field("When") {
                    Toggle(isOn: $startsLater) { Text("Open later, at a Start Time").orbitFont(.body, weight: .semibold) }
                        .accessibilityIdentifier("group-starts-later")
                    if startsLater {
                        DatePicker("Start Time", selection: $startsAt, in: Date.now..., displayedComponents: [.date, .hourAndMinute])
                            .accessibilityIdentifier("group-start-time")
                        Text("The link and QR code work at once, so you can print them ahead; nobody can join before the Start Time.")
                            .orbitFont(.footnote).foregroundStyle(Orbit.label)
                    }
                    DatePicker("End Time", selection: $endsAt, in: EndTime.offered(opening: opens),
                               displayedComponents: [.date, .hourAndMinute])
                        .accessibilityIdentifier("group-end-time")
                    Stepper(value: $revealDelayHours, in: 0...24) {
                        Text("Reveal: \(GroupFilmsCopy.revealDelay(TimeInterval(revealDelayHours) * 3600))").orbitFont(.body)
                    }
                    .accessibilityIdentifier("group-reveal-delay")
                }
                Text(GroupFilmsCopy.sharingRule(instant: camera == .instant)).orbitFont(.body).foregroundStyle(Orbit.body)
                    .fixedSize(horizontal: false, vertical: true)
                if let problem, !trimmedTitle.isEmpty { OrbitNote(.info, problem, identifier: "group-load-problem") }
                if let notice = groupFilms?.notice { OrbitNote(.error, notice, identifier: "group-notice") }
                Button("Load Film") { confirming = true }
                    .primaryAction()
                    .disabled(problem != nil || groupFilms?.busy == true)
                    .accessibilityIdentifier("group-load")
                if groupFilms?.busy == true { ProgressView().frame(maxWidth: .infinity) }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, Orbit.gutter).padding(.vertical, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .task { await groupFilms?.readBalance() }
        .onChange(of: startsLater) { endsAt = EndTime.following(endsAt, opening: opens) }
        .onChange(of: startsAt) { endsAt = EndTime.following(endsAt, opening: opens) }
        .sheet(item: $sampling) { CameraSamplesView(camera: $0) }
        .sheet(isPresented: $buyingRolls) { RollsSheet() }
        .orbitConfirmation(isPresented: $confirming, symbol: "film", title: "Load \(trimmedTitle)?", message: summary,
                           confirm: "Load Film", identifier: "confirm-group-load") {
            Task { await load() }
        }
    }

    /// 3, or what the balance holds when that is less; 3 while the balance is not read. Never below 1, which an empty
    /// balance does not cover either, so the screen still says to buy Rolls.
    static func openingRolls(balance: Int?) -> Int { max(1, min(3, balance ?? 3)) }

    /// What the screen says of the balance, which is also why Load Film is off while it is not read.
    static func balanceLine(_ groupFilms: GroupFilms?) -> String {
        guard let groupFilms else { return RollsCopy.groupFilmsDidNotOpen }
        if groupFilms.balanceReadFailed { return RollsCopy.notRead }
        return groupFilms.balance.map(RollsCopy.holds) ?? RollsCopy.reading
    }

    /// Load Film's confirmation (V2-FR-13): every setting, the sharing rule, and that the Camera is fixed for good.
    private var summary: String {
        var lines = ["\(GroupFilmsCopy.camera(camera)), \(camera.exposuresPerRoll) exposures a Roll"]
        if camera == .sixBySix, let stock = GroupFilmsCopy.filmStock(filmStock) { lines.append(stock) }
        lines.append("\(rolls) \(rolls == 1 ? "Roll" : "Rolls")")
        if startsLater { lines.append("Opens \(GroupFilmsCopy.time(startsAt))") }
        lines.append("Shooting ends \(GroupFilmsCopy.time(endsAt))")
        lines.append("Reveals \(GroupFilmsCopy.time(endsAt.addingTimeInterval(TimeInterval(revealDelayHours) * 3600)))")
        lines.append(GroupFilmsCopy.sharingRule(instant: camera == .instant))
        lines.append("The Camera\(camera == .sixBySix ? " and Film Stock" : "") cannot change after Load Film.")
        return lines.joined(separator: "\n")
    }

    private func load() async {
        guard let groupFilms else { return }
        let setup = EventSetup(title: trimmedTitle, camera: camera, filmStock: camera == .sixBySix ? filmStock : nil, rolls: rolls,
                               startsAt: startsLater ? startsAt : nil, endsAt: endsAt,
                               revealDelay: TimeInterval(revealDelayHours) * 3600,
                               treatmentVersion: GroupFilms.package(for: camera).treatmentVersion ?? CameraCatalog.treatmentVersion)
        if await groupFilms.loadFilm(setup) { dismiss() }
    }

    private func cameraRow(_ option: EventCamera) -> some View {
        let package = GroupFilms.package(for: option)
        return HStack(spacing: 12) {
            Button {
                camera = option
            } label: {
                HStack {
                    Image(systemName: camera == option ? "largecircle.fill.circle" : "circle").accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(GroupFilmsCopy.camera(option)).orbitFont(.headline)
                        Text("\(option.exposuresPerRoll) exposures a Roll").orbitFont(.footnote).foregroundStyle(Orbit.label)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(camera == option ? .isSelected : [])
            .accessibilityIdentifier("group-camera-\(option.rawValue)")
            Button("Preview") { sampling = package }
                .buttonStyle(OrbitPillStyle(kind: .outline, minHeight: 44))
                .accessibilityLabel("Camera Preview of the \(GroupFilmsCopy.camera(option))")
        }
        .padding(12)
        .background(Orbit.button, in: RoundedRectangle(cornerRadius: 20))
    }

    private func field(_ label: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            OrbitSectionLabel(label).padding(.leading, 4)
            content()
        }
    }
}

/// The End Times V2-FR-12 allows, for Load Film and The Times: after the opening and at most 7 days after it, 7 days
/// exactly included, as the server counts them (`checkTimes` in Backend/convex/lib/events.ts).
enum EndTime {
    static let longestShooting: TimeInterval = 7 * 24 * 3600

    /// What the End Time's picker offers. An event's 7 days can pass while its picker is up, and a range that ends
    /// before it starts would stop the app.
    static func offered(opening: Date) -> ClosedRange<Date> {
        let last = opening.addingTimeInterval(longestShooting)
        return min(max(opening, .now), last)...last
    }

    /// The End Time once the opening has moved: as it was where it is still allowed, or else 6 hours after the opening.
    /// A `DatePicker` shows a time outside its range as the nearest one inside and leaves the stored time alone, so the
    /// Host would read an allowed End Time while the app held another.
    static func following(_ endsAt: Date, opening: Date) -> Date {
        endsAt > opening && endsAt.timeIntervalSince(opening) <= longestShooting ? endsAt : opening.addingTimeInterval(6 * 3600)
    }
}
