import Foundation
@testable import ImmersiaServer
import NativeAdapters
import Synchronization
import XCTest
@testable import Immersia

/// The copies this phone keeps of an album's pictures (v2 PRD V2-FR-45) are other people's, so they go with the event or
/// with the person, whichever way either leaves: left, removed by the Host (V2-FR-53), deleted (V2-FR-55), ended,
/// signed out, Account deleted (V2-FR-05) or guest identity deleted (V2-FR-57). A person who stays keeps them for a week
/// after opening the album, while the iPhone has the space (DEC-12), which is what makes the second opening quick
/// (Evidence/NativeApp/album-pictures-kept-128.md).
@MainActor
final class AlbumCopiesOnThePhoneTests: XCTestCase {
    /// The stand-in server, with one answer changed, or something that happens while the album is asked for.
    private final class Server: ServerFunctions, @unchecked Sendable {
        let server: DebugHostingServer
        let changed = Mutex<[String: Result<JSONValue, ServerError>]>([:])
        let whileTheAlbumIsAsked = Mutex<(@Sendable () async -> Void)?>(nil)
        init(_ server: DebugHostingServer) { self.server = server }
        func call(_ kind: FunctionKind, _ path: String, _ args: [String: JSONValue]) async throws(ServerError) -> JSONValue {
            if path == "reads:album", let work = whileTheAlbumIsAsked.withLock({ $0 }) { await work() }
            if let answer = changed.withLock({ $0[path] }) { return try answer.get() }
            return try await server.call(kind, path, args)
        }
    }

    private final class FreeSpace: FreeSpaceReading, Sendable {
        let bytes = Mutex<Int64?>(64_000_000_000)
        func availableBytes() throws -> Int64 {
            guard let bytes = bytes.withLock({ $0 }) else { throw FreeSpaceError.noReading }
            return bytes
        }
    }

    private let event = "event-revealed"
    private let freeSpace = FreeSpace()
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
                                              identities: identities, joinHost: nil, supportAddress: nil, albumCopies: copies, freeSpace: freeSpace)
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
        let album = AlbumPictures(eventID: event, copies: groupFilms.albumCopies) { [groupFilms, event] in try await groupFilms!.album(event) }
        for case .picture(let picture) in try await album.load().entries {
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

    /// Does the work and waits for the end of the deletion it starts, which takes a folder of an event this phone does not
    /// hold with it, as a stop before a deletion can leave one behind.
    private func throughADeletion(_ line: UInt = #line, _ work: () async throws -> Void) async throws {
        let leftBehind = copies.appending(path: "event-left-behind", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: leftBehind, withIntermediateDirectories: true)
        try await work()
        for _ in 0..<1_000 where FileManager.default.fileExists(atPath: leftBehind.path) { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertFalse(FileManager.default.fileExists(atPath: leftBehind.path), line: line)
        // The deletion may still have others to go through; this waits its turn after it.
        await groupFilms.albumCopies.remove(eventID: "event-left-behind")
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
        server.changed.withLock { $0["reads:album"] = .failure(.refused(.notAMember)) }
        do {
            _ = try await groupFilms.album(event)
            XCTFail("the refusal reaches the page")
        } catch {
            XCTAssertEqual(error as? ServerError, .refused(.notAMember))
        }
        try await assertCopiesGo()
    }

    /// A slower reply, asked for before the Host removed this person, arrives after the server has refused the album, and
    /// before this phone has asked where the person stands.
    func testAReplyAskedForBeforeARefusalKeepsNothing() async throws {
        try await openAlbum()
        let isRefused = Mutex(false)
        server.whileTheAlbumIsAsked.withLock { $0 = { [groupFilms, event, server] in
            guard isRefused.withLock({ was in defer { was = true }; return !was }) else { return }
            server!.changed.withLock { $0["reads:album"] = .failure(.refused(.removedFromEvent)) }
            _ = try? await groupFilms!.album(event)
            server!.changed.withLock { $0["reads:album"] = nil }
        } }
        try await showAlbum()
        XCTAssertEqual(groupFilms.place(event)?.place, .joined)
        try await assertCopiesGo()
    }

    func testAnAlbumThatArrivesAfterItsEventLeftIsNotKept() async throws {
        try await openAlbum()
        server.whileTheAlbumIsAsked.withLock { $0 = { [groupFilms, event] in await groupFilms!.leave(event) } }
        try await showAlbum()
        try await assertCopiesGo()
    }

    /// With no connection nothing tells this phone that the Host removed a picture, or the person.
    func testTheyGoAWeekAfterTheAlbumWasLastOpened() async throws {
        for opensAgain in [{ self.groupFilms.becameActive() }, { try self.launch() }] as [() throws -> Void] {
            try await openAlbum()
            try await throughADeletion { try opensAgain() }
            XCTAssertEqual(kept, ["picture-1", "picture-2", "picture-4"])
            try FileManager.default.setAttributes([.modificationDate: Date.now - 7.1 * 86_400], ofItemAtPath: copies.appending(path: event).path)
            try await throughADeletion { try opensAgain() }
            XCTAssertEqual(kept, [])
        }
    }

    /// Below 2 GB the space is a capture's (DEC-12), and a reading that fails may be below it.
    func testNoneIsKeptWhileTheIPhoneIsLowOnSpace() async throws {
        for low in [1_999_999_999, nil] as [Int64?] {
            freeSpace.bytes.withLock { $0 = 2_000_000_000 }
            try await openAlbum()
            freeSpace.bytes.withLock { $0 = low }
            try await throughADeletion { groupFilms.becameActive() }
            XCTAssertEqual(kept, [])
            try await showAlbum()
            XCTAssertEqual(kept, [])
        }
    }

    /// The version before kept them in the system's web cache, which nothing emptied when their event left.
    func testALaunchDeletesWhatTheVersionBeforeKeptInTheWebCache() async throws {
        try await openAlbum()
        let request = URLRequest(url: try XCTUnwrap(URL(string: "https://bucket.example/picture-1")))
        let response = try XCTUnwrap(HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Cache-Control": "max-age=60"]))
        URLCache.shared.storeCachedResponse(CachedURLResponse(response: response, data: Data(repeating: 1, count: 400_000)), for: request)
        XCTAssertNotNil(URLCache.shared.cachedResponse(for: request))
        try launch()
        for _ in 0..<1_000 where URLCache.shared.cachedResponse(for: request) != nil { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertNil(URLCache.shared.cachedResponse(for: request))
    }

    /// A version with no server, and a launch that cannot open the Group Films' store: nobody can open an album then.
    func testALaunchWithNoGroupFilmsDeletesThem() async throws {
        try await openAlbum()
        let copies = URL.cachesDirectory.appending(path: "AlbumCopies", directoryHint: .isDirectory)
        let damaged = GroupFilmsFolder(url: base.appending(path: "damaged"), isShared: false)
        try Data([1]).write(to: damaged.url)
        for launch in [{ GroupFilmsSetup.make(hosting: nil) }, { GroupFilmsSetup.make(hosting: self.hosting) { damaged } }] {
            try FileManager.default.createDirectory(at: copies.appending(path: event), withIntermediateDirectories: true)
            XCTAssertNil(launch())
            XCTAssertFalse(FileManager.default.fileExists(atPath: copies.path))
        }
    }

    /// Coming back to the app, or launching it again, keeps the copies of the events this phone still holds and deletes
    /// those of any other.
    func testTheyStayWithTheEventAndALaunchDeletesWhatAStopLeftBehind() async throws {
        try await openAlbum()
        await groupFilms.refresh()
        try await throughADeletion { try launch() }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: copies.path), [event])
        XCTAssertEqual(kept, ["picture-1", "picture-2", "picture-4"])
        // With no event left to keep copies of, reading the places back changes no answer, and the launch deletes them itself.
        await groupFilms.leave(event)
        try await throughADeletion { try launch() }
    }

    /// A launch keeps the signed-in Host's copies too, before the sign-in service has answered.
    func testTheyStayWhenTheHostLaunchesTheAppAgain() async throws {
        try await openAlbum(asGuest: false, isHost: true)
        try await throughADeletion { try launch() }
        XCTAssertEqual(kept, ["picture-1", "picture-2", "picture-4"])
    }

    func testTheyAreKeptAgainOnceTheHostSignsInAgain() async throws {
        try await openAlbum(asGuest: false, isHost: true)
        await hosting.signOut()
        try await assertCopiesGo()
        await hosting.signInWithGoogle(confirmedBy: .birthMonthAndYear)
        XCTAssertTrue(hosting.isSignedIn)
        try await showAlbum()
        XCTAssertEqual(kept, ["picture-1", "picture-2", "picture-4"])
    }

    /// A guest's place is not the Account's: signing out takes nothing of it.
    func testAGuestsCopiesStayWhenTheAccountSignsOut() async throws {
        try await openAlbum(asGuest: false)
        var place = try XCTUnwrap(groupFilms.place(event))
        place.asGuest = true
        groupFilms.adoptForTesting(place)
        try await throughADeletion { await hosting.signOut() }
        XCTAssertEqual(kept, ["picture-1", "picture-2", "picture-4"])
    }
}
