import Foundation
import ImmersiaServer
import Observation

/// Signing in with Clerk (V2-FR-01): Sign in with Apple, Google, or an email address and the code Clerk sends to it.
/// `ClerkHostSignIn` is the real one; Debug builds can stand a stub in for screen tests.
@MainActor
protocol HostSignIn: AnyObject, Sendable {
    /// Whether Clerk holds a session on this iPhone. It stays true without a network: losing the network never signs
    /// anyone out (V2-FR-08).
    var hasSession: Bool { get }
    /// Whether `hasSession` is Clerk's answer yet. Until Clerk has read its Keychain or reached its server, no session
    /// does not mean signed out, so nothing the iPhone remembers is cleared for it.
    var sessionIsKnown: Bool { get }
    /// A name to start the Host's display name from: the name Apple, Google or the person gave Clerk, or nil.
    var suggestedDisplayName: String? { get }
    /// The current session token for Convex, refreshed by Clerk's SDK, or nil when signed out or unreachable.
    func sessionToken() async -> String?
    /// Signs in, or up, with the identity token of a Sign in with Apple authorization and the name Apple gives once.
    func signInWithApple(identityToken: String, givenName: String?, familyName: String?) async throws
    func signInWithGoogle() async throws
    /// Sends a code to the address, for signing in or, for a new address, signing up.
    func sendEmailCode(to address: String) async throws
    func verifyEmailCode(_ code: String) async throws
    func signOut() async throws
}

/// Whether the person is signed in to host, and the Account operations around it (V2-FR-01 to V2-FR-08).
///
/// It exists only where the app has a server configuration (`ServerConfiguration`), and nothing else in the app reads
/// it: personal Films, the Trial and the subscription never ask for sign-in and never wait on it (V2-FR-02, V2-FR-07).
@MainActor @Observable
final class HostingSession {
    enum Phase: Equatable {
        case signedOut
        /// Signed in with Clerk, with no Account on the server yet.
        case needsAccount
        case signedIn(displayName: String)
        /// Signed in, with the Account closed by support's block (V2-FR-58).
        case blocked(reference: String)
    }

    private(set) var phase: Phase
    /// Counts the times a signed-in Account left this iPhone, so what was read for one Account is never shown for the next.
    private(set) var accountSession = 0
    private(set) var busy = false
    /// What went wrong with the last request, in words for the person.
    var problem: String?
    /// Said once after Delete Account succeeds.
    var accountDeletedNotice = false
    /// Called once Delete Account has succeeded on the server, so Group Films can delete what waits on this phone for the
    /// Account's places (v2 PRD V2-FR-05).
    @ObservationIgnored var accountDeleted: (@MainActor () -> Void)?
    /// Called whenever the Account on this iPhone has changed: signed in, signed out, deleted or another one.
    @ObservationIgnored var accountChanged: (@MainActor () -> Void)?

    /// Whether a Host is signed in with an Account.
    var isSignedIn: Bool {
        if case .signedIn = phase { return true }
        return false
    }

    /// Whether an Account is on this iPhone, closed by a block or not: its places stay its own, and whoever joins through
    /// a link still joins with it, rather than as a new guest the block does not name.
    var holdsAccount: Bool { isSignedIn || blockReference != nil }

    /// The number of the block that closed the Account on this iPhone.
    var blockReference: String? {
        if case .blocked(let reference) = phase { return reference }
        return nil
    }

    /// The signed-in Host's display name.
    var displayName: String? {
        if case .signedIn(let name) = phase { return name }
        return nil
    }

    let signIn: HostSignIn
    private let accounts: AccountServer
    let functions: any ServerFunctions
    /// Whether this iPhone is a blocked person's (V2-FR-58); nil in tests and stand-ins that ask Apple nothing.
    let phone: PhoneCheck?
    /// Where this session keeps its small records: the last Account seen, a recent age decline.
    let defaults: UserDefaults
    private static let displayNameKey = "ImmersiaHostDisplayName"
    private static let blockKey = "ImmersiaHostBlock"

    init(signIn: HostSignIn, functions: any ServerFunctions, phone: PhoneCheck? = nil, defaults: UserDefaults = .standard) {
        self.signIn = signIn
        self.phone = phone
        self.functions = functions
        self.accounts = AccountServer(functions: functions)
        self.defaults = defaults
        // The last Account this iPhone saw, so the Host stays signed in without a network (V2-FR-08).
        let remembered = defaults.string(forKey: Self.displayNameKey).map { Phase.signedIn(displayName: $0) }
            ?? defaults.string(forKey: Self.blockKey).map { Phase.blocked(reference: $0) }
        if signIn.hasSession {
            phase = remembered ?? .needsAccount
        } else if !signIn.sessionIsKnown, let remembered {
            // Clerk has not answered yet: the Host stays signed in as last seen until it does.
            phase = remembered
        } else {
            phase = .signedOut
        }
    }

    /// The installation's random id for its push token: never a device identifier (section 8).
    static func installationID(defaults: UserDefaults = .standard) -> String {
        let key = "ImmersiaInstallationID"
        if let existing = defaults.string(forKey: key) { return existing }
        var bytes = [UInt8](repeating: 0, count: 18)
        for index in bytes.indices { bytes[index] = UInt8.random(in: 0...255) }
        let id = Data(bytes).base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        defaults.set(id, forKey: key)
        return id
    }

    /// Reads the Account from the server. Without a network it keeps what it knew.
    func refresh() async {
        guard signIn.hasSession else {
            if signIn.sessionIsKnown { settle(.signedOut) }
            return
        }
        do {
            var state = try await accounts.state()
            // The other two answers are about nobody the server knows, so they say nothing of a block.
            if let phone, state != .signedOut, state != .accountDeleted,
               await phone.settles(.account, told: state.blockReference) {
                state = try await accounts.state()
            }
            // Signed out while the server answered, as by an age decline: its answer is about a session that has gone.
            guard signIn.hasSession else { return }
            switch state {
            case .signedIn(let account): settle(.signedIn(displayName: account.displayName))
            case .noAccount: settle(.needsAccount)
            case .blocked(let reference): settle(.blocked(reference: reference))
            case .signedOut:
                // Clerk holds a session the server could not verify yet, such as one whose token could not be refreshed.
                break
            case .accountDeleted:
                try? await signIn.signOut()
                settle(.signedOut)
            }
        } catch {
            // Unreachable, or refused for a moment: nobody is signed out for it.
        }
        await signOutIfDeclined()
    }

    /// Creates the Account once the person signed in and confirmed age 16 or over (V2-FR-03).
    func createAccount(confirmedBy method: AgeConfirmationMethod) async {
        await runUnlessDeclined {
            if let phone = self.phone, await !phone.letsIn(.account) { return await self.refresh() }
            let name = HostingSession.displayName(from: self.signIn.suggestedDisplayName)
            try await self.accounts.createAccount(displayName: name, confirmedBy: method)
            await self.refresh()
        }
    }

    func signInWithApple(identityToken: String, givenName: String?, familyName: String?,
                         confirmedBy method: AgeConfirmationMethod) async {
        await runUnlessDeclined {
            try await self.signIn.signInWithApple(identityToken: identityToken, givenName: givenName, familyName: familyName)
        }
        await finishSignIn(confirmedBy: method)
    }

    func signInWithGoogle(confirmedBy method: AgeConfirmationMethod) async {
        await runUnlessDeclined { try await self.signIn.signInWithGoogle() }
        await finishSignIn(confirmedBy: method)
    }

    func sendEmailCode(to address: String) async -> Bool {
        await runUnlessDeclined { try await self.signIn.sendEmailCode(to: address) }
    }

    func verifyEmailCode(_ code: String, confirmedBy method: AgeConfirmationMethod) async {
        await runUnlessDeclined { try await self.signIn.verifyEmailCode(code) }
        await finishSignIn(confirmedBy: method)
    }

    private func finishSignIn(confirmedBy method: AgeConfirmationMethod) async {
        guard signIn.hasSession else {
            // A method that ended with no session and no error, such as a sign-up Clerk wants more for.
            if problem == nil { problem = "Sign-in did not finish. Try again." }
            return
        }
        await refresh()
        if phase == .needsAccount { await createAccount(confirmedBy: method) }
    }

    /// The person said they are under `AgeGate.minimumAge`: they are left signed out (V2-FR-03), also out of a Clerk
    /// session whose Account was never made, as when the server could not be reached after signing in.
    func declineAge() async {
        AgeDecline.record(defaults: defaults)
        await refresh()
    }

    private func signOutIfDeclined() async {
        guard AgeDecline.isRecent(defaults: defaults), signIn.hasSession, !isSignedIn else { return }
        try? await signIn.signOut()
        if !signIn.hasSession { settle(.signedOut) }
    }

    /// Signs out of Clerk and drops this installation's push token. Personal Films are untouched (V2-FR-02).
    func signOut() async {
        await run {
            try? await self.accounts.unregisterPushToken(installationID: HostingSession.installationID(defaults: self.defaults))
            try await self.signIn.signOut()
            self.settle(.signedOut)
        }
    }

    /// Delete Account (V2-FR-05): the server removes everything that names the person and deletes the Clerk user, then
    /// this iPhone signs out. Personal Films stay. A blocked person's Clerk user stays too, with the block.
    func deleteAccount() async {
        let deleted = await run { try await self.accounts.deleteAccount() }
        guard deleted else { return }
        accountDeleted?()
        try? await signIn.signOut()
        settle(.signedOut)
        accountDeletedNotice = true
    }

    private func settle(_ next: Phase) {
        let changed = next != phase
        if isSignedIn, changed { accountSession += 1 }
        phase = next
        defaults.set(displayName, forKey: Self.displayNameKey)
        defaults.set(blockReference, forKey: Self.blockKey)
        if changed { accountChanged?() }
    }

    @discardableResult
    private func run(_ work: @escaping @MainActor () async throws -> Void) async -> Bool {
        busy = true
        problem = nil
        defer { busy = false }
        do {
            try await work()
            return true
        } catch is CancellationError {
            return false
        } catch {
            problem = HostingSession.words(for: error)
            return false
        }
    }

    @discardableResult
    private func runUnlessDeclined(_ work: @escaping @MainActor () async throws -> Void) async -> Bool {
        guard !AgeDecline.isRecent(defaults: defaults) else {
            await refresh()
            return false
        }
        return await run(work)
    }

    /// A display name of 1 to 40 characters from what Clerk knows, or "Host".
    static func displayName(from suggestion: String?) -> String {
        let trimmed = (suggestion ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "Host" }
        return String(trimmed.prefix(40))
    }

    static func words(for error: Error) -> String {
        switch error as? ServerError {
        case .unreachable: return "Immersia could not reach its server. Check the connection and try again."
        case .refused(.accountDeleted): return "This Account was deleted. Sign in again to make a new one."
        case .refused, .failed: return "Something went wrong on Immersia's server. Try again."
        case nil:
            if let signInError = error as? HostSignInError { return signInError.words }
            return "Sign-in did not finish. Try again."
        }
    }
}

/// A decline is kept for a day, so going back does not simply offer the question again (the FTC's advice on age
/// screens). Nothing about the person is kept with it.
enum AgeDecline {
    private static let key = "ImmersiaAgeDeclinedAt"

    static func record(defaults: UserDefaults, now: Date = .now) { defaults.set(now, forKey: key) }

    static func isRecent(defaults: UserDefaults, now: Date = .now) -> Bool {
        guard let at = defaults.object(forKey: key) as? Date else { return false }
        return now.timeIntervalSince(at) < 24 * 60 * 60
    }
}

/// What a sign-in method can say went wrong, in the person's words.
struct HostSignInError: Error {
    let words: String
}
