#if DEBUG
import Foundation
import ImmersiaServer
import Synchronization

/// Debug builds only: a stand-in server and sign-in for screen tests, so they can open the hosting screens with no
/// Clerk instance and no Convex deployment. `-ImmersiaDebugHosting signedOut` starts signed out, `signedIn` with an
/// Account, `blocked` with one support has blocked. Every sign-in method succeeds at once. `Scripts/verify-release-excludes-testing-unlock.sh` holds it out of
/// Release.
@MainActor
enum DebugHosting {
    static func session(arguments: [String]) -> HostingSession? {
        guard let index = arguments.firstIndex(of: "-ImmersiaDebugHosting"), index + 1 < arguments.count else { return nil }
        let start = arguments[index + 1]
        let server = DebugHostingServer(accountName: start == "signedOut" ? nil : "Maya", blocked: start == "blocked")
        let signIn = DebugHostSignIn(server: server, signedIn: start != "signedOut")
        let defaults = UserDefaults(suiteName: "ImmersiaDebugHosting")!
        defaults.removePersistentDomain(forName: "ImmersiaDebugHosting")
        return HostingSession(signIn: signIn, functions: server, defaults: defaults)
    }
}

@MainActor
final class DebugHostSignIn: HostSignIn {
    private let server: DebugHostingServer
    private(set) var hasSession: Bool

    init(server: DebugHostingServer, signedIn: Bool) {
        self.server = server
        self.hasSession = signedIn
        server.setSession(signedIn)
    }

    var sessionIsKnown: Bool { true }
    var suggestedDisplayName: String? { "Maya" }
    func sessionToken() async -> String? { hasSession ? "debug-session" : nil }
    func signInWithApple(identityToken: String, givenName: String?, familyName: String?) async throws { start() }
    func signInWithGoogle() async throws { start() }
    func sendEmailCode(to address: String) async throws {}
    func verifyEmailCode(_ code: String) async throws { start() }
    func signOut() async throws {
        hasSession = false
        server.setSession(false)
    }

    private func start() {
        hasSession = true
        server.setSession(true)
    }
}

/// The server functions the hosting screens call, held in memory, and Group Films' event functions where a screen test
/// asked for them (`DebugGroupFilms`).
final class DebugHostingServer: ServerFunctions {
    private let state: Mutex<(session: Bool, accountName: String?)>
    private let eventBackend = Mutex<DebugEventBackend?>(nil)
    #if !APPCLIP
    private let rollBackend = Mutex<DebugRollBackend?>(nil)
    #endif

    /// The number of the block on everyone this stand-in knows, where it has one.
    static let blockReference = "K7MW-4QXD"
    private let blocked: Bool

    init(accountName: String?, blocked: Bool = false) {
        self.blocked = blocked
        state = Mutex((false, accountName))
    }

    var events: DebugEventBackend? {
        get { eventBackend.withLock { $0 } }
        set { eventBackend.withLock { $0 = newValue } }
    }

    #if !APPCLIP
    /// The Roll functions, where a screen test asked for them (`DebugRollStore`). The mini-app sells nothing.
    var rolls: DebugRollBackend? {
        get { rollBackend.withLock { $0 } }
        set { rollBackend.withLock { $0 = newValue } }
    }
    #endif

    func setSession(_ session: Bool) { state.withLock { $0.session = session } }

    func call(_ kind: FunctionKind, _ path: String, _ args: [String: JSONValue]) async throws(ServerError) -> JSONValue {
        let (session, accountName) = state.withLock { ($0.session, $0.accountName) }
        #if !APPCLIP
        if let rolls, let reply = try rolls.call(path, args, signedIn: session) { return reply }
        #endif
        if let events, let reply = try events.call(path, args, signedIn: session, accountName: accountName) { return reply }
        return try state.withLock { (state) throws(ServerError) -> JSONValue in
            guard state.session else {
                if path == "accounts:me" { return ["state": "signedOut"] }
                throw .refused(.unauthenticated)
            }
            switch path {
            case "accounts:me":
                if blocked { return ["state": "blocked", "reference": .string(Self.blockReference)] }
                guard let name = state.accountName else { return ["state": "noAccount"] }
                return ["state": "signedIn", "account": ["displayName": .string(name), "ageConfirmedAt": 1_795_000_000_000, "createdAt": 1]]
            case "accounts:createAccount":
                if state.accountName == nil { state.accountName = args["displayName"]?.string ?? "Host" }
                return ["created": true]
            case "deletion:deleteAccount":
                state.accountName = nil
                return ["deleted": true]
            case "pushTokens:register", "pushTokens:unregister":
                return [:]
            default:
                throw .failed("The stand-in server has no \(path)")
            }
        }
    }
}
#endif
