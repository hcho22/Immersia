import AuthenticationServices
import Foundation
import ImmersiaServer
import Synchronization
import XCTest
@testable import Immersia

/// The hosting session's rules (V2-FR-01 to V2-FR-08), with a stand-in server and sign-in: losing the network never
/// signs anyone out, a deleted Account signs the iPhone out, and nothing about it survives sign-out but the Films.
@MainActor
final class HostingSessionTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: "HostingSessionTests-\(UUID().uuidString)")
    }

    func testASignedInHostStaysSignedInWithoutANetwork() async {
        let server = ScriptedServer()
        let signIn = StubSignIn(session: true)
        let session = HostingSession(signIn: signIn, functions: server, defaults: defaults)
        server.reply("accounts:me", ["state": "signedIn", "account": ["displayName": "Maya", "ageConfirmedAt": 1, "createdAt": 1]])
        await session.refresh()
        XCTAssertEqual(session.phase, .signedIn(displayName: "Maya"))
        // The network goes; a relaunch and a refresh keep the Host signed in.
        server.failEverything(with: .unreachable)
        let relaunched = HostingSession(signIn: signIn, functions: server, defaults: defaults)
        XCTAssertEqual(relaunched.phase, .signedIn(displayName: "Maya"))
        await relaunched.refresh()
        XCTAssertEqual(relaunched.phase, .signedIn(displayName: "Maya"))
        XCTAssertEqual(signIn.signOuts, 0)
    }

    /// Clerk's Sign in with Apple guide for iOS: an app that makes its own request to Apple sets "a new random nonce on
    /// each request", or Clerk can refuse the sign-in with `authorization_invalid`.
    func testEachRequestToAppleCarriesANewNonce() throws {
        let requests = (0..<2).map { _ in ASAuthorizationAppleIDProvider().createRequest() }
        requests.forEach { $0.prepareForClerk() }
        let nonces = try requests.map { try XCTUnwrap($0.nonce) }
        XCTAssertNotEqual(nonces[0], nonces[1])
        XCTAssertTrue(nonces.allSatisfy { $0.count >= 32 })
        XCTAssertEqual(requests[0].requestedScopes, [.fullName, .email])
    }

    func testSigningInCreatesTheAccountWithTheAgeConfirmationAndTheSuggestedName() async {
        let server = ScriptedServer()
        let signIn = StubSignIn(session: false)
        let session = HostingSession(signIn: signIn, functions: server, defaults: defaults)
        XCTAssertEqual(session.phase, .signedOut)
        server.reply("accounts:me", ["state": "noAccount"])
        server.reply("accounts:createAccount", ["created": true])
        server.onCall("accounts:createAccount") {
            server.reply("accounts:me", ["state": "signedIn", "account": ["displayName": "Maya", "ageConfirmedAt": 1, "createdAt": 1]])
        }
        await session.signInWithGoogle(confirmedBy: .birthMonthAndYear)
        XCTAssertEqual(session.phase, .signedIn(displayName: "Maya"))
        let create = server.calls.first { $0.path == "accounts:createAccount" }
        XCTAssertEqual(create?.args["ageConfirmation"]?.string, "birthMonthAndYear")
        XCTAssertEqual(create?.args["displayName"]?.string, "Maya")
    }

    /// The block covers the iPhone its person used (V2-FR-58), so a new sign-in on it makes no Account.
    func testSigningInOnABlockedIPhoneMakesNoAccount() async {
        let server = ScriptedServer()
        let url = FileManager.default.temporaryDirectory.appending(path: "HostingSessionTests-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        let phone = PhoneCheck(functions: server, folder: GroupFilmsFolder(url: url, isShared: false), environment: .development) {
            Data("token".utf8)
        }
        let session = HostingSession(signIn: StubSignIn(session: false), functions: server, phone: phone, defaults: defaults)
        server.reply("accounts:me", ["state": "noAccount"])
        server.reply("phones:check", ["blocked": true, "marked": true, "reference": "K7MW-4QXD"])
        server.onCall("phones:check") { server.reply("accounts:me", ["state": "blocked", "reference": "K7MW-4QXD"]) }
        await session.signInWithGoogle(confirmedBy: .birthMonthAndYear)
        XCTAssertEqual(session.phase, .blocked(reference: "K7MW-4QXD"))
        XCTAssertFalse(server.calls.contains { $0.path == "accounts:createAccount" })
    }

    func testAnAccountDeletedElsewhereSignsThisIPhoneOut() async {
        let server = ScriptedServer()
        let signIn = StubSignIn(session: true)
        defaults.set("Maya", forKey: "ImmersiaHostDisplayName")
        let session = HostingSession(signIn: signIn, functions: server, defaults: defaults)
        server.reply("accounts:me", ["state": "accountDeleted"])
        await session.refresh()
        XCTAssertEqual(session.phase, .signedOut)
        XCTAssertEqual(signIn.signOuts, 1)
    }

    /// A block closes the Account without signing the iPhone out (V2-FR-58): the person still has Sign Out and Delete
    /// Account, and is never asked their age as if they had no Account.
    func testABlockedAccountStaysOnThisIPhoneClosedUntilTheBlockIsLifted() async {
        let server = ScriptedServer()
        let signIn = StubSignIn(session: true)
        defaults.set("Maya", forKey: "ImmersiaHostDisplayName")
        let session = HostingSession(signIn: signIn, functions: server, defaults: defaults)
        server.reply("accounts:me", ["state": "blocked", "reference": "K7MW-4QXD"])
        await session.refresh()
        XCTAssertEqual(session.phase, .blocked(reference: "K7MW-4QXD"))
        XCTAssertFalse(session.isSignedIn)
        XCTAssertTrue(session.holdsAccount)
        XCTAssertEqual(signIn.signOuts, 0)
        // Opened again with no network, the Account is still the closed one.
        server.failEverything(with: .unreachable)
        let relaunched = HostingSession(signIn: signIn, functions: server, defaults: defaults)
        await relaunched.refresh()
        XCTAssertEqual(relaunched.phase, .blocked(reference: "K7MW-4QXD"))
        XCTAssertEqual(AgeCheck().step(for: relaunched.phase), .blocked(reference: "K7MW-4QXD"))

        let lifted = ScriptedServer()
        lifted.reply("accounts:me", ["state": "signedIn", "account": ["displayName": "Maya", "ageConfirmedAt": 1, "createdAt": 1]])
        let again = HostingSession(signIn: signIn, functions: lifted, defaults: defaults)
        await again.refresh()
        XCTAssertEqual(again.phase, .signedIn(displayName: "Maya"))
    }

    func testDeleteAccountSignsOutOnlyOnceTheServerHasDeletedIt() async {
        let server = ScriptedServer()
        let signIn = StubSignIn(session: true)
        defaults.set("Maya", forKey: "ImmersiaHostDisplayName")
        let session = HostingSession(signIn: signIn, functions: server, defaults: defaults)
        server.fail("deletion:deleteAccount", with: .unreachable)
        await session.deleteAccount()
        XCTAssertEqual(session.phase, .signedIn(displayName: "Maya"), "A deletion the server did not confirm signs nobody out")
        XCTAssertNotNil(session.problem)
        server.reply("deletion:deleteAccount", ["deleted": true])
        await session.deleteAccount()
        XCTAssertEqual(session.phase, .signedOut)
        XCTAssertTrue(session.accountDeletedNotice)
        XCTAssertEqual(signIn.signOuts, 1)
        XCTAssertNil(defaults.string(forKey: "ImmersiaHostDisplayName"))
    }

    func testSignOutDropsThisInstallationsPushToken() async {
        let server = ScriptedServer()
        let signIn = StubSignIn(session: true)
        let session = HostingSession(signIn: signIn, functions: server, defaults: defaults)
        server.reply("pushTokens:unregister", ["unregistered": true])
        await session.signOut()
        XCTAssertEqual(session.phase, .signedOut)
        XCTAssertEqual(server.calls.map(\.path), ["pushTokens:unregister"])
        XCTAssertEqual(server.calls.first?.args["installationId"]?.string, HostingSession.installationID(defaults: defaults))
    }

    func testAHostIsNotSignedOutBeforeClerkHasAnswered() async {
        let server = ScriptedServer()
        let signIn = StubSignIn(session: false)
        signIn.sessionIsKnown = false
        defaults.set("Maya", forKey: "ImmersiaHostDisplayName")
        let session = HostingSession(signIn: signIn, functions: server, defaults: defaults)
        XCTAssertEqual(session.phase, .signedIn(displayName: "Maya"))
        await session.refresh()
        XCTAssertEqual(session.phase, .signedIn(displayName: "Maya"), "Nothing is cleared before Clerk answers")
        XCTAssertEqual(defaults.string(forKey: "ImmersiaHostDisplayName"), "Maya")
        // Once Clerk answers that there is no session, the iPhone is signed out.
        signIn.sessionIsKnown = true
        await session.refresh()
        XCTAssertEqual(session.phase, .signedOut)
        XCTAssertNil(defaults.string(forKey: "ImmersiaHostDisplayName"))
    }

    func testAMethodThatEndsWithNoSessionSaysSo() async {
        let server = ScriptedServer()
        let signIn = StubSignIn(session: false)
        signIn.endsWithoutSession = true
        let session = HostingSession(signIn: signIn, functions: server, defaults: defaults)
        await session.signInWithGoogle(confirmedBy: .birthMonthAndYear)
        XCTAssertEqual(session.phase, .signedOut)
        XCTAssertEqual(session.problem, "Sign-in did not finish. Try again.")
        XCTAssertTrue(server.calls.isEmpty, "No Account is made without a session")
    }

    func testNothingThatReachesClerkComesBeforeTheAgeCheck() {
        // Never asked: a guest signing in later, a person signing in again, and a Clerk session with no Account yet.
        XCTAssertEqual(AgeCheck().step(for: .signedOut), .askAge)
        XCTAssertEqual(AgeCheck().step(for: .needsAccount), .askAge)
        for method in [AgeConfirmationMethod.birthMonthAndYear, .declaredAgeRange] {
            XCTAssertEqual(AgeCheck(confirmation: method).step(for: .signedOut), .signIn(method))
            XCTAssertEqual(AgeCheck(confirmation: method).step(for: .needsAccount), .createAccount(method))
            // A decline wins over a confirmation, such as a late answer from Apple.
            XCTAssertEqual(AgeCheck(confirmation: method, tooYoung: true).step(for: .signedOut), .tooYoung)
            XCTAssertEqual(AgeCheck(confirmation: method, tooYoung: true).step(for: .needsAccount), .tooYoung)
        }
        XCTAssertEqual(AgeCheck().step(for: .signedIn(displayName: "Maya")), .signedIn)
    }

    func testDecliningTheAgeLeavesAClerkSessionWithNoAccountSignedOut() async {
        let server = ScriptedServer()
        let signIn = StubSignIn(session: true)
        let session = HostingSession(signIn: signIn, functions: server, defaults: defaults)
        XCTAssertEqual(session.phase, .needsAccount)
        await session.declineAge()
        XCTAssertEqual(session.phase, .signedOut)
        XCTAssertEqual(signIn.signOuts, 1)
        XCTAssertTrue(AgeDecline.isRecent(defaults: defaults))
        XCTAssertEqual(server.calls.map(\.path), ["accounts:me"], "No Account is made")
    }

    func testDecliningTheAgeAfterAnUnreachableServerSignsOut() async {
        let server = ScriptedServer()
        let signIn = StubSignIn(session: false)
        let session = HostingSession(signIn: signIn, functions: server, defaults: defaults)
        server.failEverything(with: .unreachable)
        await session.signInWithGoogle(confirmedBy: .birthMonthAndYear)
        XCTAssertTrue(signIn.hasSession)
        XCTAssertEqual(session.phase, .signedOut)
        await session.refresh()
        XCTAssertEqual(signIn.signOuts, 0, "Nobody is signed out without an under-16 answer")
        await session.declineAge()
        XCTAssertFalse(signIn.hasSession)
        XCTAssertEqual(session.phase, .signedOut)
        XCTAssertEqual(signIn.signOuts, 1)
    }

    func testAFailedSignOutAfterADeclineIsTriedAgainWhenTheGateReopens() async {
        let server = ScriptedServer()
        let signIn = StubSignIn(session: true)
        signIn.signOutFails = true
        server.reply("accounts:me", ["state": "noAccount"])
        let session = HostingSession(signIn: signIn, functions: server, defaults: defaults)
        await session.declineAge()
        XCTAssertTrue(signIn.hasSession)
        await session.createAccount(confirmedBy: .birthMonthAndYear)
        await session.signInWithGoogle(confirmedBy: .birthMonthAndYear)
        let sent = await session.sendEmailCode(to: "a@example.com")
        XCTAssertFalse(sent)
        XCTAssertEqual(signIn.signIns, 0, "No sign-in goes on while the decline is recent")
        XCTAssertFalse(server.calls.contains { $0.path == "accounts:createAccount" })
        signIn.signOutFails = false
        let relaunched = HostingSession(signIn: signIn, functions: server, defaults: defaults)
        await relaunched.refresh()
        XCTAssertFalse(signIn.hasSession)
        XCTAssertEqual(relaunched.phase, .signedOut)
    }

    func testADeclineNeverSignsOutAnAccount() async {
        let server = ScriptedServer()
        let signIn = StubSignIn(session: true)
        let session = HostingSession(signIn: signIn, functions: server, defaults: defaults)
        XCTAssertEqual(session.phase, .needsAccount, "The iPhone does not know of the Account yet")
        server.reply("accounts:me", ["state": "signedIn", "account": ["displayName": "Maya", "ageConfirmedAt": 1, "createdAt": 1]])
        await session.declineAge()
        XCTAssertEqual(session.phase, .signedIn(displayName: "Maya"))
        server.failEverything(with: .unreachable)
        await session.refresh()
        XCTAssertEqual(session.phase, .signedIn(displayName: "Maya"))
        XCTAssertEqual(signIn.signOuts, 0)
    }

    func testDecliningTheAgeSignedOutReachesNothing() async {
        let server = ScriptedServer()
        let signIn = StubSignIn(session: false)
        let session = HostingSession(signIn: signIn, functions: server, defaults: defaults)
        await session.declineAge()
        XCTAssertEqual(session.phase, .signedOut)
        XCTAssertEqual(signIn.signOuts, 0)
        XCTAssertTrue(server.calls.isEmpty)
    }

    func testAnAnswerThatComesAfterADeclineSignsNobodyIn() async {
        let server = ScriptedServer()
        let signIn = StubSignIn(session: true)
        let session = HostingSession(signIn: signIn, functions: server, defaults: defaults)
        server.reply("accounts:me", ["state": "signedIn", "account": ["displayName": "Maya", "ageConfirmedAt": 1, "createdAt": 1]])
        // The session ends while the server answers.
        server.onCall("accounts:me") {
            if Thread.isMainThread { MainActor.assumeIsolated { signIn.hasSession = false } }
            else { DispatchQueue.main.sync { signIn.hasSession = false } }
        }
        await session.refresh()
        XCTAssertEqual(session.phase, .needsAccount)
        XCTAssertNil(defaults.string(forKey: "ImmersiaHostDisplayName"))
    }

    func testAgeDeclinesLastADay() {
        let now = Date()
        XCTAssertFalse(AgeDecline.isRecent(defaults: defaults, now: now))
        AgeDecline.record(defaults: defaults, now: now)
        XCTAssertTrue(AgeDecline.isRecent(defaults: defaults, now: now.addingTimeInterval(23 * 3600)))
        XCTAssertFalse(AgeDecline.isRecent(defaults: defaults, now: now.addingTimeInterval(25 * 3600)))
    }

    func testTheDisplayNameStartsFromWhatClerkKnows() {
        XCTAssertEqual(HostingSession.displayName(from: "  Maya "), "Maya")
        XCTAssertEqual(HostingSession.displayName(from: nil), "Host")
        XCTAssertEqual(HostingSession.displayName(from: String(repeating: "x", count: 60)).count, 40)
    }
}

@MainActor
private final class StubSignIn: HostSignIn {
    var hasSession: Bool
    var sessionIsKnown = true
    var signOuts = 0
    var signIns = 0
    var signOutFails = false
    init(session: Bool) { hasSession = session }
    var suggestedDisplayName: String? { "Maya" }
    func sessionToken() async -> String? { hasSession ? "t" : nil }
    func signInWithApple(identityToken: String, givenName: String?, familyName: String?) async throws { hasSession = true }
    var endsWithoutSession = false
    func signInWithGoogle() async throws {
        signIns += 1
        hasSession = !endsWithoutSession
    }
    func sendEmailCode(to address: String) async throws { signIns += 1 }
    func verifyEmailCode(_ code: String) async throws { hasSession = true }
    func signOut() async throws {
        signOuts += 1
        if signOutFails { throw ServerError.unreachable }
        hasSession = false
    }
}

/// A server whose replies a test scripts per function path.
private final class ScriptedServer: ServerFunctions, @unchecked Sendable {
    struct Call { let path: String; let args: [String: JSONValue] }
    private let lock = NSLock()
    private var replies: [String: Result<JSONValue, ServerError>] = [:]
    private var hooks: [String: () -> Void] = [:]
    private var everything: ServerError?
    private(set) var calls: [Call] = []

    func reply(_ path: String, _ value: JSONValue) { lock.withLock { replies[path] = .success(value) } }
    func fail(_ path: String, with error: ServerError) { lock.withLock { replies[path] = .failure(error) } }
    func failEverything(with error: ServerError) { lock.withLock { everything = error } }
    func onCall(_ path: String, _ hook: @escaping () -> Void) { lock.withLock { hooks[path] = hook } }

    func call(_ kind: FunctionKind, _ path: String, _ args: [String: JSONValue]) async throws(ServerError) -> JSONValue {
        let (result, hook): (Result<JSONValue, ServerError>, (() -> Void)?) = lock.withLock {
            calls.append(Call(path: path, args: args))
            if let everything { return (.failure(everything), nil) }
            return (replies[path] ?? .failure(.failed("no reply for \(path)")), hooks[path])
        }
        let value = try result.get()
        hook?()
        return value
    }
}
