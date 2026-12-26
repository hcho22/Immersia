import Foundation
@testable import ImmersiaServer
import Synchronization
import XCTest
@testable import Immersia

/// The copies this phone keeps of an album's pictures (v2 PRD V2-FR-45) are other people's, so they go with the event or
/// with the person, whichever way either leaves: left, removed by the Host (V2-FR-53), deleted (V2-FR-55), ended,
/// signed out, Account deleted (V2-FR-05) or guest identity deleted (V2-FR-57). A person who stays keeps them, which is
/// what makes the second opening quick (Evidence/NativeApp/album-pictures-kept-128.md).
@MainActor
final class AlbumCopiesOnThePhoneTests: XCTestCase {
    /// The stand-in server, with one answer changed, or something that happens while the album is asked for.
    private final class Server: ServerFunctions, @unchecked Sendable {
        let server: DebugHostingServer
        let changed = Mutex<[String: Result<JSONValue, ServerError>]>([:])
        let whileTheAlbumIsAsked = Mutex<(@Sendable () async -> Void)?>(nil)
        init(_ server: DebugHostingServer) { self.server = server }
        func call(_ kind: FunctionKind, _ path: String, _ args: [String: JSONValue]) async throws(ServerError) -> JSONValue {
            if path == "reads:albumPage", let work = whileTheAlbumIsAsked.withLock({ $0 }) { await work() }
            if let answer = changed.withLock({ $0[path] }) { return try answer.get() }
            return try await server.call(kind, path, args)
        }
    }

    private let event = "event-revealed"
    private var base: URL!
    private var backend: DebugEventBackend!
    private var server: Server!
    private var signIn: DebugHostSignIn!
    private var defaults: UserDefaults!
    private let identities = MemoryGuestIdentityStore()
    private var hosting: HostingSession!
    private var groupFilms: GroupFilms!

    private var copies: URL { base.appending(path: "AlbumCopies", directoryHint: .isDirectory) }
    private var kept: Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: copies.appending(path: event).path)) ?? [])
    }

    override func setUp() async throws {
        base = FileManager.default.temporaryDirectory.appending(path: "AlbumCopies-\(UUID().uuidString)", directoryHint: .isDirectory)
        defaults = UserDefaults(suiteName: "AlbumCopies-\(UUID().uuidString)")!
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: base) }

    private func launch() throws {
        hosting = HostingSession(signIn: signIn, functions: server, defaults: defaults)
        groupFilms = try GroupFilmsSetup.make(hosting: hosting, folder: GroupFilmsFolder(url: base.appending(path: "Group"), isShared: false),
                                              identities: identities, joinHost: nil, supportAddress: nil, albumCopies: copies)
    }

    /// The revealed album opened by a guest, or by the Account that is signed in, with its three pictures shown.
    private func openAlbum(asGuest: Bool = true, isHost: Bool = false) async throws {
        let stand = DebugHostingServer(accountName: asGuest ? nil : "Maya")
        backend = DebugEventBackend()
        stand.events = backend
        server = Server(stand)
        signIn = DebugHostSignIn(server: stand, signedIn: !asGuest)
        try launch()
        await hosting.refresh()
        let summary = backend.seedRevealedEvent(guest: try identities.identity())
        groupFilms.adoptForTesting(LocalPlace(eventID: summary.eventId, summary: summary, isHost: isHost, asGuest: asGuest,
                                              place: .joined, guestName: "Jo", revealSeen: true))
        try await showAlbum()
        XCTAssertEqual(kept, ["picture-1", "picture-2", "picture-4"])
    }

    private func showAlbum() async throws {
        let album = AlbumPictures(eventID: event, copies: groupFilms.albumCopies) { [groupFilms, event] in
            try await groupFilms!.albumPage(event, after: $0, limit: $1)
        } askForAddresses: { [groupFilms, event] in
            try await groupFilms!.pictureAddresses(event, $0)
        }
        try await album.load()
        for case .picture(let picture) in album.album?.entries ?? [] {
            let image = await album.image(of: picture.pictureId)
            XCTAssertNotNil(image)
        }
    }

    private func assertCopiesGo(_ line: UInt = #line) async throws {
        for _ in 0..<1_000 where FileManager.default.fileExists(atPath: copies.appending(path: event).path) {
            try await Task.sleep(for: .milliseconds(5))
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: copies.appending(path: event).path), "copies left: \(kept)", line: line)
    }

    /// Does this and waits until the app has looked through the copies because of it, which takes away those of an event
    /// this phone does not hold: a copy still there then was meant to stay.
    private func whileTheCopiesAreLookedThrough(_ work: () async throws -> Void) async throws {
        let leftBehind = copies.appending(path: "event-left-behind", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: leftBehind, withIntermediateDirectories: true)
        try await work()
        for _ in 0..<1_000 where FileManager.default.fileExists(atPath: leftBehind.path) { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: copies.path), [event])
    }

    func testTheyGoWhenTheGuestLeavesAndNoneIsKeptAfterThat() async throws {
        try await openAlbum()
        await groupFilms.leave(event)
        try await assertCopiesGo()
        // Whoever left still sees the album (V2-FR-56).
        try await showAlbum()
        try await assertCopiesGo()
    }

    func testTheyGoWhenTheHostRemovesTheGuest() async throws {
        try await openAlbum()
        _ = try backend.call("hosting:removeGuest", ["membershipId": "member-jo"], signedIn: true, accountName: "Maya")
        await groupFilms.sync(event)
        XCTAssertEqual(groupFilms.place(event)?.place, .removed)
        try await assertCopiesGo()
    }

    func testTheyGoWhenTheHostDeletedTheEvent() async throws {
        try await openAlbum()
        _ = try backend.call("hosting:deleteEvent", ["eventId": .string(event)], signedIn: true, accountName: "Maya")
        await groupFilms.sync(event)
        XCTAssertNil(groupFilms.place(event))
        try await assertCopiesGo()
    }

    func testTheyGoWhenTheAlbumHasEnded() async throws {
        try await openAlbum()
        server.changed.withLock { $0["joining:standing"] = .success(["event": "gone", "place": "none", "endsAt": 1, "revealsAt": 1, "exposuresUsed": 0, "withdrawnThrough": 0]) }
        await groupFilms.sync(event)
        XCTAssertNil(groupFilms.place(event))
        try await assertCopiesGo()
    }

    func testTheyGoWhenTheHostDeletesTheEventOnThisPhone() async throws {
        try await openAlbum(asGuest: false, isHost: true)
        await groupFilms.deleteEvent(event)
        try await assertCopiesGo()
    }

    func testTheyGoWhenTheAccountIsNoLongerInTheEvent() async throws {
        try await openAlbum(asGuest: false)
        await groupFilms.sync(event)
        XCTAssertNil(groupFilms.place(event))
        try await assertCopiesGo()
    }

    func testTheyGoWhenTheAccountSignsOut() async throws {
        try await openAlbum(asGuest: false)
        await hosting.signOut()
        XCTAssertFalse(hosting.isSignedIn)
        try await assertCopiesGo()
    }

    func testTheyGoWhenTheAccountIsDeleted() async throws {
        try await openAlbum(asGuest: false)
        await hosting.deleteAccount()
        XCTAssertTrue(hosting.accountDeletedNotice)
        try await assertCopiesGo()
    }

    func testTheyGoWithTheGuestIdentity() async throws {
        try await openAlbum()
        await groupFilms.deleteGuestIdentity()
        XCTAssertNil(groupFilms.place(event))
        try await assertCopiesGo()
    }

    func testTheyGoWhenTheServerRefusesTheAlbum() async throws {
        try await openAlbum()
        server.changed.withLock { $0["reads:albumPage"] = .failure(.refused(.notAMember)) }
        do {
            _ = try await groupFilms.albumPage(event, after: nil, limit: 60)
            XCTFail("the refusal reaches the page")
        } catch {
            XCTAssertEqual(error as? ServerError, .refused(.notAMember))
        }
        try await assertCopiesGo()
    }

    /// New addresses are asked for without the album, so their answers take the copies too (V2-FR-53).
    func testTheyGoWhenTheServerGivesNoNewAddresses() async throws {
        try await openAlbum()
        server.changed.withLock { $0["reads:pictureAddresses"] = .success([]) }
        _ = try await groupFilms.pictureAddresses(event, ["picture-2"])
        XCTAssertEqual(kept, ["picture-1", "picture-4"], "a picture removed since")
        server.changed.withLock { $0["reads:pictureAddresses"] = .failure(.refused(.notAMember)) }
        do {
            _ = try await groupFilms.pictureAddresses(event, ["picture-1"])
            XCTFail("the refusal reaches the page")
        } catch {
            XCTAssertEqual(error as? ServerError, .refused(.notAMember))
        }
        try await assertCopiesGo()
    }

    func testAnAlbumThatArrivesAfterItsEventLeftIsNotKept() async throws {
        try await openAlbum()
        server.whileTheAlbumIsAsked.withLock { $0 = { [groupFilms, event] in await groupFilms!.leave(event) } }
        try await showAlbum()
        await groupFilms.albumCopies.trim()
        XCTAssertEqual(kept, [])
        try await assertCopiesGo()
    }

    /// Coming back to the app, or launching it again, keeps the copies of the events this phone still holds and deletes
    /// those of any other, which a stop before their deletion can leave behind.
    func testTheyStayWithTheEventAndALaunchDeletesWhatAStopLeftBehind() async throws {
        try await openAlbum()
        await groupFilms.refresh()
        try await whileTheCopiesAreLookedThrough { try launch() }
        await groupFilms.albumCopies.trim()
        XCTAssertEqual(kept, ["picture-1", "picture-2", "picture-4"])
    }

    /// A launch keeps the signed-in Host's copies too, before the sign-in service has answered.
    func testTheyStayWhenTheHostLaunchesTheAppAgain() async throws {
        try await openAlbum(asGuest: false, isHost: true)
        try await whileTheCopiesAreLookedThrough { try launch() }
        await groupFilms.albumCopies.trim()
        XCTAssertEqual(kept, ["picture-1", "picture-2", "picture-4"])
    }

    /// A guest's place is not the Account's: signing out takes nothing of it.
    func testAGuestsCopiesStayWhenTheAccountSignsOut() async throws {
        try await openAlbum(asGuest: false)
        var place = try XCTUnwrap(groupFilms.place(event))
        place.asGuest = true
        try await whileTheCopiesAreLookedThrough { groupFilms.adoptForTesting(place) }
        try await whileTheCopiesAreLookedThrough { await hosting.signOut() }
        await groupFilms.albumCopies.trim()
        XCTAssertEqual(kept, ["picture-1", "picture-2", "picture-4"])
    }
}
