import AuthenticationServices
import DeclaredAgeRange
import ImmersiaServer
import SwiftUI
import Synchronization

extension EnvironmentValues {
    /// Signing in to host, where the app has a server; nil everywhere else, which hides every part of it.
    @Entry var hosting: HostingSession? = nil
}

/// Group Film under Start a Film (V2-FR-02, V2-FR-10): the one place that asks a signed-out person to sign in: the age
/// 16-or-over confirmation, then Sign in with Apple, Google or email through Clerk, then the Account, then Load Film.
struct GroupFilmEntry: View {
    var body: some View {
        NavigationLink { GroupFilmGate() } label: {
            Label("Host a Group Film", systemImage: "person.2").labelStyle(.titleAndIcon)
        }
        .buttonStyle(OrbitPillStyle(kind: .outline, minHeight: 48))
        .accessibilityIdentifier("group-film")
    }
}

/// Whatever needs a signed-in Host (V2-FR-02): Load Film, and the Rolls sheet, which asks a signed-out person to sign in
/// before anything is bought (V2-FR-60). It shows the sign-in steps until there is an Account, then its content.
struct GroupFilmGate<SignedIn: View>: View {
    @Environment(\.hosting) private var hosting
    @Environment(\.groupFilms) private var groupFilms
    @State private var ageCheck = AgeCheck()
    let title: String
    @ViewBuilder let signedIn: () -> SignedIn

    init(title: String, @ViewBuilder signedIn: @escaping () -> SignedIn) {
        self.title = title
        self.signedIn = signedIn
    }

    var body: some View {
        Group {
            if let hosting {
                switch ageCheck.step(for: hosting.phase) {
                case .signedIn: signedIn()
                case .blocked(let reference):
                    ScrollView {
                        BlockedNotice(reference: reference, supportAddress: groupFilms?.supportAddress)
                            .padding(.horizontal, Orbit.gutter).padding(.vertical, 16)
                    }
                case .tooYoung: TooYoungView()
                case .askAge: AgeConfirmationView(confirmed: { ageCheck.confirmation = $0 }, declined: decline)
                case .createAccount(let confirmation): CreatingAccount(confirmation: confirmation)
                case .signIn(let confirmation): SignInMethodsView(confirmation: confirmation)
                }
            }
        }
        .orbitSheetGround(screen: true)
        .navigationTitle(title)
        .toolbarTitleDisplayMode(.inline)
        .onAppear { ageCheck.tooYoung = hosting.map { AgeDecline.isRecent(defaults: $0.defaults) } ?? false }
        .onChange(of: hosting?.phase) { old, _ in
            if case .signedIn = old { ageCheck.confirmation = nil }
        }
        .task { await hosting?.refresh() }
    }

    private func decline() {
        ageCheck.tooYoung = true
        Task { await hosting?.declineAge() }
    }
}

/// What a Host's way in shows next: until there is an Account, nothing that reaches Clerk with a person's data comes
/// before the age confirmation (V2-FR-03). The confirmation counts for one visit and one sign-in: it goes when an
/// Account leaves this iPhone, so whoever signs in next is asked again.
struct AgeCheck {
    enum Step: Equatable {
        case askAge, tooYoung, signedIn
        case blocked(reference: String)
        case signIn(AgeConfirmationMethod)
        case createAccount(AgeConfirmationMethod)
    }

    var confirmation: AgeConfirmationMethod?
    var tooYoung = false

    func step(for phase: HostingSession.Phase) -> Step {
        if case .signedIn = phase { return .signedIn }
        if case .blocked(let reference) = phase { return .blocked(reference: reference) }
        if tooYoung { return .tooYoung }
        guard let confirmation else { return .askAge }
        return phase == .needsAccount ? .createAccount(confirmation) : .signIn(confirmation)
    }
}

/// The age 16-or-over confirmation (V2-FR-03, open check OC-9). Where iOS says the person is in a region whose law
/// requires an age check (iOS 26.2's `isEligibleForAgeFeatures`), Apple's Declared Age Range answers with a gate at 16.
/// Everywhere else, or when the person does not share an age range, they give their birth month and year, which stay on
/// the iPhone: a neutral question with no answer chosen for them, never an "I'm 16 or over" box.
struct AgeConfirmationView: View {
    let confirmed: (AgeConfirmationMethod) -> Void
    let declined: () -> Void
    @State private var askingApple = true
    @State private var month: Int?
    @State private var yearText = ""
    @FocusState private var yearFocused: Bool
    @Environment(\.dynamicTypeSize) private var textSize

    /// Side by side, or one above the other at the accessibility sizes, where half a row would break a month's name.
    private var fields: AnyLayout {
        textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
    }

    /// The year typed, once it is four digits from 120 years ago to this year.
    private var year: Int? {
        guard yearText.count == 4, let value = Int(yearText), AgeGate.selectableYears().contains(value) else { return nil }
        return value
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Hosting needs an Account").orbitFont(.title).accessibilityAddTraits(.isHeader)
                Text("Only the Host signs in. Guests and personal Films never need an Account. Accounts are for people 16 or over.")
                    .orbitFont(.body).foregroundStyle(Orbit.body).fixedSize(horizontal: false, vertical: true)
                if askingApple {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 20)
                } else {
                    birthMonthAndYear
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, Orbit.gutter).padding(.vertical, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .task { await askApple() }
    }

    private var birthMonthAndYear: some View {
        VStack(alignment: .leading, spacing: 16) {
            OrbitSectionLabel("When were you born?").padding(.leading, 4)
            fields {
                Menu {
                    ForEach(1...12, id: \.self) { value in
                        Button(Calendar.current.monthSymbols[value - 1]) { month = value }
                    }
                } label: {
                    choice(month.map { Calendar.current.monthSymbols[$0 - 1] } ?? "Month")
                }
                .accessibilityIdentifier("birth-month")
                TextField("Year", text: $yearText)
                    .keyboardType(.numberPad).textContentType(.none)
                    .focused($yearFocused)
                    .onChange(of: yearText) { _, typed in
                        let digits = String(typed.filter(\.isNumber).prefix(4))
                        if digits != typed { yearText = digits }
                    }
                    .orbitFont(.headline).foregroundStyle(.white).tint(.white)
                    .padding(.horizontal, 20).frame(minHeight: 56)
                    .background(Orbit.button, in: Capsule())
                    .accessibilityLabel("Birth year")
                    .accessibilityIdentifier("birth-year")
            }
            Text("Your birth month and year stay on this iPhone. Immersia keeps only that you confirmed you are 16 or over.")
                .orbitFont(.footnote).foregroundStyle(Orbit.label).fixedSize(horizontal: false, vertical: true)
            Button("Continue") {
                yearFocused = false
                guard let month, let year else { return }
                if AgeGate.isOldEnough(birthYear: year, birthMonth: month) { confirmed(.birthMonthAndYear) } else { declined() }
            }
            .primaryAction()
            .disabled(month == nil || year == nil)
            .accessibilityIdentifier("age-continue")
            .padding(.top, 8)
        }
    }

    private func choice(_ text: String) -> some View {
        HStack {
            Text(text).orbitFont(.headline)
            Spacer(minLength: 4)
            Image(systemName: "chevron.up.chevron.down").font(.system(size: 13, weight: .bold)).foregroundStyle(Orbit.label)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20).frame(minHeight: 56)
        .background(Orbit.button, in: Capsule())
    }

    /// Whether iOS says the person is in a region whose law requires apps to check age (iOS 26.2 and later). An answer
    /// that does not come within three seconds, as on an iPhone or simulator with no Apple Account, counts as no: the birth
    /// month and year stand in rather than leaving the person waiting.
    private nonisolated static func regionRequiresAgeCheck() async -> Bool {
        guard #available(iOS 26.2, *) else { return false }
        // A task group would wait for a call that never returns, so whichever answers first resumes the wait.
        return await withCheckedContinuation { continuation in
            let answered = Mutex(false)
            let answer: @Sendable (Bool) -> Void = { value in
                let first = answered.withLock { done in
                    defer { done = true }
                    return !done
                }
                if first { continuation.resume(returning: value) }
            }
            Task { answer((try? await AgeRangeService.shared.isEligibleForAgeFeatures) == true) }
            Task {
                try? await Task.sleep(for: .seconds(3))
                answer(false)
            }
        }
    }

    private enum AppleAnswer: Sendable { case oldEnough, tooYoung, notShared }

    /// Apple's Declared Age Range with a gate at `AgeGate.minimumAge`, presented over `controller`.
    private nonisolated static func askAppleForAgeRange(in controller: UIViewController) async -> AppleAnswer {
        do {
            switch try await AgeRangeService.shared.requestAgeRange(ageGates: AgeGate.minimumAge, in: controller) {
            case .sharing(let range):
                return AgeGate.isOldEnough(sharedLowerBound: range.lowerBound) ? .oldEnough : .tooYoung
            case .declinedSharing:
                return .notShared
            @unknown default:
                return .notShared
            }
        } catch {
            // Not available on this Account or iPhone: the birth month and year stand in.
            return .notShared
        }
    }

    private func askApple() async {
        defer { askingApple = false }
        guard await Self.regionRequiresAgeCheck(), let controller = Self.presentingController() else { return }
        switch await Self.askAppleForAgeRange(in: controller) {
        case .oldEnough: confirmed(.declaredAgeRange)
        case .tooYoung: declined()
        case .notShared: break
        }
    }

    private static func presentingController() -> UIViewController? {
        let root = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
        var top = root
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}

private struct TooYoungView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        // Centered where it fits, and scrolled where larger text makes it taller than the screen.
        GeometryReader { screen in
            ScrollView {
                VStack(spacing: 20) {
                    Image(systemName: "person.crop.circle.badge.xmark").font(.system(size: 34, weight: .light))
                        .frame(width: 96, height: 96).background(Orbit.surface, in: Circle())
                        .accessibilityHidden(true)
                    Text("You can't sign in yet").orbitFont(.title).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    Text("Accounts are for people 16 or over. You can still join Group Films as a guest, and every personal Film works as before.")
                        .orbitFont(.body).foregroundStyle(Orbit.body).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Back") { dismiss() }
                        .buttonStyle(OrbitPillStyle(kind: .white, minHeight: 56, fullWidth: true))
                        .accessibilityIdentifier("too-young-back")
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, minHeight: screen.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

/// Sign in with Apple, Google or email, all through Clerk (V2-FR-01). Apple's button is Apple's own, offered first and
/// wherever Google is (guideline 4.8).
struct SignInMethodsView: View {
    @Environment(\.hosting) private var hosting
    let confirmation: AgeConfirmationMethod
    @State private var email = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Sign in to host").orbitFont(.title).accessibilityAddTraits(.isHeader)
                Text("Sign in with Apple, Google or your email address.")
                    .orbitFont(.body).foregroundStyle(Orbit.body).fixedSize(horizontal: false, vertical: true)
                if let hosting {
                    if email {
                        EmailCodeForm(confirmation: confirmation)
                    } else {
                        SignInWithAppleButton(.signIn) { $0.prepareForClerk() } onCompletion: { result in
                            guard case .success(let authorization) = result,
                                  let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                                  let token = credential.identityToken.flatMap({ String(data: $0, encoding: .utf8) })
                            else { return }
                            Task {
                                await hosting.signInWithApple(identityToken: token, givenName: credential.fullName?.givenName,
                                                              familyName: credential.fullName?.familyName, confirmedBy: confirmation)
                            }
                        }
                        .signInWithAppleButtonStyle(.white)
                        .frame(height: 56).clipShape(Capsule())
                        .accessibilityIdentifier("sign-in-apple")
                        Button { Task { await hosting.signInWithGoogle(confirmedBy: confirmation) } } label: {
                            Text("Continue with Google")
                        }
                        .buttonStyle(OrbitPillStyle(kind: .outline, minHeight: 56, fullWidth: true))
                        .accessibilityIdentifier("sign-in-google")
                        Button { email = true } label: { Text("Continue with email") }
                            .buttonStyle(OrbitPillStyle(kind: .outline, minHeight: 56, fullWidth: true))
                            .accessibilityIdentifier("sign-in-email")
                    }
                    LegalAgreement(action: "signing in")
                    if hosting.busy { ProgressView().frame(maxWidth: .infinity) }
                    if let problem = hosting.problem { OrbitNote(.error, problem, identifier: "sign-in-problem") }
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, Orbit.gutter).padding(.vertical, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .disabled(hosting?.busy == true)
    }
}

private struct EmailCodeForm: View {
    @Environment(\.hosting) private var hosting
    let confirmation: AgeConfirmationMethod
    @State private var address = ""
    @State private var code = ""
    @State private var codeSent = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if codeSent {
                Text("Enter the code sent to \(address).").orbitFont(.footnote).foregroundStyle(Orbit.label)
                TextField("Code", text: $code)
                    .textContentType(.oneTimeCode).keyboardType(.numberPad)
                    .modifier(FieldLook()).accessibilityIdentifier("email-code")
                Button("Sign In") { Task { await hosting?.verifyEmailCode(code, confirmedBy: confirmation) } }
                    .primaryAction().disabled(code.isEmpty).accessibilityIdentifier("email-verify")
            } else {
                TextField("Email address", text: $address)
                    .textContentType(.emailAddress).keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .modifier(FieldLook()).accessibilityIdentifier("email-address")
                Button("Send Code") {
                    Task { if await hosting?.sendEmailCode(to: address) == true { codeSent = true } }
                }
                .primaryAction().disabled(!address.contains("@")).accessibilityIdentifier("email-send")
            }
        }
    }
}

private struct FieldLook: ViewModifier {
    func body(content: Content) -> some View {
        content.orbitFont(.headline).foregroundStyle(.white).tint(.white)
            .padding(.horizontal, 20).frame(minHeight: 56)
            .background(Orbit.button, in: Capsule())
    }
}

/// Signed in with Clerk but with no Account yet, as after signing in on a new iPhone whose Account was never made: the
/// Account is made with the confirmation just given.
private struct CreatingAccount: View {
    @Environment(\.hosting) private var hosting
    let confirmation: AgeConfirmationMethod

    var body: some View {
        VStack(spacing: 16) {
            if let problem = hosting?.problem {
                OrbitNote(.error, problem)
                Button("Try Again") { Task { await hosting?.createAccount(confirmedBy: confirmation) } }.primaryAction()
            } else {
                ProgressView()
            }
        }
        .padding(.horizontal, Orbit.gutter)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task { await hosting?.createAccount(confirmedBy: confirmation) }
    }
}

/// Signed in, with an Account: Load Film for the Group Film (v2 Stage 2).
extension GroupFilmGate where SignedIn == GroupFilmLoadView {
    /// Group Film under Start a Film: Load Film once signed in.
    init() {
        self.init(title: "Group Film") { GroupFilmLoadView() }
    }
}
