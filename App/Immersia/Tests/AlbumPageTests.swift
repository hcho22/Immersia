@testable import ImmersiaServer
import SwiftUI
import Synchronization
import XCTest
@testable import Immersia

/// The album's page on a phone (v2 PRD V2-FR-45): the album opens with its first pictures and reads on as the person
/// scrolls (Evidence/NativeApp/album-pages-130.md). What the page makes of the replies is `AlbumPicturesTests`' to hold.
@MainActor
final class AlbumPageTests: XCTestCase {
    /// The stand-in server, counting the album's entries it gave.
    private final class Server: ServerFunctions, @unchecked Sendable {
        let server: DebugHostingServer
        let given = Mutex(0)
        init(_ server: DebugHostingServer) { self.server = server }
        func call(_ kind: FunctionKind, _ path: String, _ args: [String: JSONValue]) async throws(ServerError) -> JSONValue {
            let answer = try await server.call(kind, path, args)
            given.withLock { $0 += answer["entries"]?.array?.count ?? 0 }
            return answer
        }
    }

    private func wait(for what: String, until isSo: () -> Bool) async throws {
        for _ in 0..<2_000 where !isSo() { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertTrue(isSo(), what)
    }

    func testTheAlbumReadsOnAsThePersonScrolls() async throws {
        let base = FileManager.default.temporaryDirectory.appending(path: "AlbumPage-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: base) }
        let stand = DebugHostingServer(accountName: nil), backend = DebugEventBackend(), identities = MemoryGuestIdentityStore()
        stand.events = backend
        let server = Server(stand)
        let hosting = HostingSession(signIn: DebugHostSignIn(server: stand, signedIn: false), functions: server,
                                     defaults: try XCTUnwrap(UserDefaults(suiteName: "AlbumPage-\(UUID().uuidString)")))
        let groupFilms = try GroupFilmsSetup.make(hosting: hosting, folder: GroupFilmsFolder(url: base.appending(path: "Group"), isShared: false),
                                                  identities: identities, joinHost: nil, supportAddress: nil,
                                                  albumCopies: base.appending(path: "AlbumCopies", directoryHint: .isDirectory))
        let summary = backend.seedRevealedEvent(guest: try identities.identity(), pictures: 200)
        groupFilms.adoptForTesting(LocalPlace(eventID: summary.eventId, summary: summary, isHost: false, asGuest: true,
                                              place: .joined, guestName: "Jo", revealSeen: true))
        let page = UIHostingController(rootView: ScrollView { GroupAlbumSection(eventID: summary.eventId) }.environment(\.groupFilms, groupFilms))
        let window = UIWindow(windowScene: try await hostWindowScene())
        window.rootViewController = page
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        func scrollView(in view: UIView) -> UIScrollView? { view as? UIScrollView ?? view.subviews.lazy.compactMap(scrollView).first }
        page.view.layoutIfNeeded()
        let scroll = try XCTUnwrap(scrollView(in: page.view))
        // The first cells have drawn, so they have asked for what they ask for.
        try await wait(for: "the first picture is shown") {
            FileManager.default.fileExists(atPath: groupFilms.albumCopies.file("picture-1", eventID: summary.eventId).path)
        }
        // 200 places of at least 104 points, however many fit in a row. A cell asks for its picture before iOS has given
        // the page its new height.
        let row = floor((scroll.bounds.width + 6) / 110)
        try await wait(for: "the page is as long as the whole album from the start") { scroll.contentSize.height > 200 / row * 104 }
        XCTAssertEqual(server.given.withLock { $0 }, 60)
        scroll.setContentOffset(CGPoint(x: 0, y: scroll.contentSize.height - scroll.bounds.height), animated: false)
        try await wait(for: "the last picture is shown") {
            FileManager.default.fileExists(atPath: groupFilms.albumCopies.file("picture-200", eventID: summary.eventId).path)
        }
        XCTAssertEqual(server.given.withLock { $0 }, 200, "each entry once")
    }
}
