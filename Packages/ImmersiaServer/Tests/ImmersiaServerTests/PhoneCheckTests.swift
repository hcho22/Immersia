import Foundation
import Synchronization
import XCTest
@testable import ImmersiaServer

/// The iPhone's side of V2-FR-58's block on an iPhone: when it asks the server about its mark, what it keeps of the
/// answer, and that nobody is stopped for want of one. What the mark means is the server's
/// (`Backend/tests/blocking.test.ts`).
@MainActor
final class PhoneCheckTests: XCTestCase {
    /// Answers `phones:check` in turn from a script, and as unreachable once it is at its end.
    private final class Server: ServerFunctions {
        let calls = Mutex<[[String: JSONValue]]>([])
        private let answers: Mutex<[JSONValue]>
        init(_ answers: JSONValue...) { self.answers = Mutex(answers) }
        func call(_ kind: FunctionKind, _ path: String, _ args: [String: JSONValue]) async throws(ServerError) -> JSONValue {
            XCTAssertEqual(kind, .action)
            XCTAssertEqual(path, "phones:check")
            calls.withLock { $0.append(args) }
            guard let answer = answers.withLock({ $0.isEmpty ? nil : $0.removeFirst() }) else { throw .unreachable }
            return answer
        }
    }

    private static let blockedAndMarked: JSONValue = ["blocked": true, "marked": true, "reference": "K7MW-4QXD"]
    private static let free: JSONValue = ["blocked": false, "marked": false]
    private let guest = EventCaller.guest(GuestIdentity(publicId: "a-guest", secret: "a-secret"))
    private var folder: GroupFilmsFolder!

    override func setUp() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "PhoneCheckTests-\(UUID().uuidString)")
        folder = GroupFilmsFolder(url: url, isShared: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
    }

    private func check(_ server: Server, token: Data? = Data([0xFB, 0xFF])) -> PhoneCheck {
        PhoneCheck(functions: server, folder: folder, environment: .production) { token }
    }

    func testJoiningSendsAppleTokenWithWhoAsksAndIsRefusedOnABlockedIPhone() async {
        let server = Server(Self.blockedAndMarked, Self.free)
        let phone = check(server)
        let letIn = await phone.letsIn(guest)
        XCTAssertFalse(letIn)
        let letsAccountIn = await phone.letsIn(.account)
        XCTAssertTrue(letsAccountIn)
        XCTAssertEqual(server.calls.withLock { $0 }, [
            ["token": "+/8=", "environment": "production", "guest": ["publicId": "a-guest", "secret": "a-secret"]],
            ["token": "+/8=", "environment": "production", "reference": "K7MW-4QXD"],
        ])
    }

    func testAPersonsBlockIsMarkedOnceAndTheMarkIsSettledAgainByWhicheverAppAsksAfterItIsLifted() async {
        let server = Server(Self.blockedAndMarked, Self.free)
        let miniApp = check(server)
        for _ in 0..<3 {
            let changed = await miniApp.settles(guest, told: "K7MW-4QXD")
            XCTAssertFalse(changed)
        }
        XCTAssertEqual(server.calls.withLock { $0.count }, 1)

        let fullApp = check(server)
        for _ in 0..<2 {
            let changed = await fullApp.settles(guest, told: nil)
            XCTAssertFalse(changed)
        }
        XCTAssertEqual(server.calls.withLock { $0.map { $0["reference"]?.string } }, [nil, "K7MW-4QXD"])
    }

    func testSomeoneElseOnABlockedIPhoneLearnsThatTheyAreBlockedNow() async {
        let server = Server(Self.blockedAndMarked, Self.blockedAndMarked)
        let phone = check(server)
        _ = await phone.settles(guest, told: "K7MW-4QXD")
        let changed = await phone.settles(.account, told: nil)
        XCTAssertTrue(changed)
    }

    func testAnIPhoneNeverMarkedAsksNothingUntilSomeoneJoins() async {
        let server = Server()
        let phone = check(server)
        let changed = await phone.settles(guest, told: nil)
        XCTAssertFalse(changed)
        XCTAssertEqual(server.calls.withLock { $0.count }, 0)
    }

    func testNobodyIsStoppedForWantOfAnAnswerAndTheMarkIsNotForgotten() async {
        let server = Server(Self.blockedAndMarked, ["blocked": false])
        let phone = check(server)
        _ = await phone.settles(guest, told: "K7MW-4QXD")
        for _ in 0..<2 {
            let letIn = await phone.letsIn(guest)
            XCTAssertTrue(letIn)
        }
        // With no word from Apple, each of a phone's places asking in turn would hold up the whole refresh.
        let asked = server.calls.withLock { $0.count }
        let changed = await phone.settles(guest, told: nil)
        XCTAssertFalse(changed)
        XCTAssertEqual(server.calls.withLock { $0.count }, asked)
        XCTAssertEqual(server.calls.withLock { $0.last?["reference"]?.string }, "K7MW-4QXD")

        let simulator = check(Server(), token: nil)
        let letIn = await simulator.letsIn(guest)
        XCTAssertTrue(letIn)
    }

    func testPlacesAskingSideBySideAskOnce() async {
        let server = Server(Self.blockedAndMarked, Self.free)
        let phone = check(server)
        let guest = guest
        await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<5 { group.addTask { await phone.settles(guest, told: "K7MW-4QXD") } }
            for await changed in group { XCTAssertFalse(changed) }
        }
        XCTAssertEqual(server.calls.withLock { $0.count }, 1)
    }
}
