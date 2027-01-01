import FilmDomain
import FilmPersistence
import FilmRuntime
import Foundation
import ImmersiaServer
import Network
import Observation
import SwiftUI
import UIKit
import UserNotifications

extension EnvironmentValues {
    /// Group Films, where the app has a server; nil everywhere else, which hides every part of them.
    @Entry var groupFilms: GroupFilms? = nil
}

/// One Group Film this iPhone takes part in, as it last learned it from the server (v2 PRD section 6): the event, this
/// phone's place in it, and the local Film of its Roll when it holds one. Kept on the phone so a guest can shoot offline
/// after joining (V2-FR-31).
struct LocalPlace: Codable, Equatable, Identifiable {
    var id: String { eventID }
    let eventID: String
    var summary: EventSummary
    /// The signed-in Host hosts it.
    var isHost: Bool
    /// The place is a guest identity's on this phone; otherwise it is the signed-in Account's.
    var asGuest: Bool
    /// Which guest identity holds it: the app's own, or the one the mini-app made before the full app was installed
    /// (V2-FR-19). Nil in what a phone kept before Stage 3, which is the app's own.
    var guestPublicID: String?
    /// Where this phone's person stands: in it with a Roll, left, removed, or no place (a Host who does not shoot).
    var place: EventPlace
    var rollFilmID: UUID?
    var guestName: String?
    var exposuresReported: Int = 0
    /// Withdraw Before Reveal made offline, up to this exposure, still to tell the server (V2-FR-50, section 7).
    var pendingWithdrawal: Int?
    /// The album's pictures saved to Photos, so saving the whole album resumes without duplicates (V2-FR-44).
    var savedPictures: Set<String> = []
    /// The reveal ritual has shown once (V2-FR-38).
    var revealSeen = false
    /// The Host's current Join Code and its generation, for the QR code and link.
    var joinCode: String?
    var joinCodeGeneration: Int?
    /// The number of the block support put on whoever holds the place, for as long as it stands (V2-FR-58).
    var blockReference: String?
    /// The exposures the picture check held back (`PictureCheck`), which are never sent. Nil in what a phone kept before it.
    var held: Set<Int>?

    var caller: EventCaller.Kind { asGuest ? .guest : .account }

    /// When the event next changes by the clock: it opens, its shooting ends or its album reveals. Nil once none of these
    /// is left, and where the Host removed this phone's person or support blocked them, who learn nothing more of the event.
    var nextTurn: Date? {
        guard place != .removed, blockReference == nil else { return nil }
        return switch summary.phase {
        case .scheduled: summary.opensAt
        case .open: summary.endsAt
        case .ended: summary.revealsAt
        case .revealed, .gone, .deleted: nil
        }
    }
}

extension EventCaller {
    enum Kind: String, Codable { case guest, account }
}

/// What an event left behind on this iPhone when it ended for the phone: removed, deleted, or gone at the album's end.
struct EventEnding: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let message: String
}

/// A Join Code's link opened in the app (V2-FR-19).
struct JoinRequest: Identifiable, Equatable {
    let code: String
    var id: String { code }
}

/// Group Films on this iPhone (v2 PRD Stage 2): hosting, joining by link or QR code, shooting the event's Camera offline,
/// Development of each picture on the phone, the upload queue, the album after the reveal and every member and Host
/// action. It exists only where the app has a server configuration, and nothing of personal Films, the Trial or the
/// subscription reads it or waits on it (V2-FR-02, V2-FR-07); its Rolls live in a store of their own (`rolls`).
@MainActor @Observable
final class GroupFilms {
    let server: EventServer
    let hosting: HostingSession
    /// The Group Films' own Journal: the local Films of the Rolls this phone shoots, apart from personal Films, with a
    /// Trial store that refuses every use, so a Roll can never start, use or block the Trial (V2-FR-07).
    let rolls: JournalModel
    let queue: UploadQueue
    /// The viewing copies of the albums opened on this phone. Nothing else keeps other people's pictures here.
    let albumCopies: AlbumCopies
    let joinHost: String?
    let supportAddress: String?
    /// Where `rolls` keeps its Films.
    let rollsRoot: URL
    private let identities: any GuestIdentityStoring
    /// The mini-app's guest identity, which the full app can read once it is installed (V2-FR-19), so a guest who joined
    /// in the mini-app keeps acting as the guest they were. Nil in the mini-app, whose own identity is `identities`.
    private let miniAppIdentities: (any GuestIdentityStoring)?
    /// The folder these Group Films are kept in, shared with the mini-app where the build has an App Group.
    let folder: GroupFilmsFolder
    private let placesURL: URL
    private let uploader: PictureUploader

    private(set) var places: [LocalPlace] = [] {
        didSet { if albumsToKeep(of: places) != albumsToKeep(of: oldValue) { keepAlbumCopies() } }
    }
    /// Pictures waiting to be sent, by event (V2-FR-35): those in the upload queue and those still to develop.
    private(set) var waiting: [String: Int] = [:]
    /// Pictures this iPhone could not develop or check, by event: they stay here and are not sent.
    private(set) var staying: [String: Int] = [:]
    /// Pictures of each event this phone sent since it was opened, for "12 sent".
    private(set) var sent: [String: Int] = [:]
    /// The Host's latest view of each event they host.
    private(set) var hostViews: [String: HostEventView] = [:]
    /// The Rolls the server last said the Account's balance holds; nil until it has said so, which is never 0 Rolls.
    private(set) var balance: Int?
    /// Whether the newest reading of the balance failed, so that `balance` may be out of date.
    private(set) var balanceReadFailed = false
    var joinRequest: JoinRequest?
    /// The event to show next, after Load Film, joining or a notification.
    var openEvent: String?
    var ending: EventEnding?
    /// A message for the person about the last action or what happened offline.
    var notice: String?
    private(set) var busy = false
    private var developing: Task<Void, Never>?
    /// Development was asked for during a pass, which may have read the Roll before its newest picture was saved.
    private var developAgain = false
    /// The Rolls' launch recovery, run once when Group Films start, as the personal Journal's is when it opens: until it
    /// ends every Roll reads as finishing a save, and a save cut off mid-way is carried on.
    private var recovering: Task<Void, Never>?
    private var uploading: Task<Void, Never>?
    /// A pass of the upload queue was asked for during one, which sends only what was queued as it began.
    private var uploadAgain = false
    /// How often each picture failed to develop or to be checked since the app was opened, by event and exposure. After the third time it is
    /// left alone until the app is opened again.
    private var developmentFailures: [String: [Int: Int]] = [:]
    private var pathMonitor: NWPathMonitor?
    private var timer: Task<Void, Never>?
    private var active = true
    /// The newest pass over every place (`refresh`); one it took over from asks about no further place.
    private var pass: Pass?
    /// How often places were asked about, and which of those times each place's news and each Host's view is from, so an
    /// answer that comes late never replaces one asked for after it.
    private var asks = 0
    private var newsFrom: [String: Int] = [:]
    private var hostViewFrom: [String: Int] = [:]
    /// Withdrawals on their way to the server (`tellWithdrawal`).
    private var telling: [String: Task<ServerError?, Never>] = [:]
    /// The Load Film request id, kept until it succeeds so a retried Load Film makes one event (V2-FR-81).
    private var loadRequestID: String?
    /// The event each opened link named, so joining through it acts as the person who already holds a place there.
    private var linkEvents: [String: String] = [:]
    /// The event whose shooting screen opens as soon as its page shows: in the mini-app, a guest who has just taken a Roll
    /// goes straight to the camera, with only the name and one tap (V2-FR-21).
    var shootOnArrival: String?
    /// How `askAtTheTurn` and `readBalance` wait; tests hold it. With no tolerance given, iOS may end a wait late by a tenth of
    /// its length, up to a minute.
    var pause: @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0, tolerance: .milliseconds(100)) }
    /// Makes the model that checks pictures, once for each pass of Development; tests put a stand-in here.
    var makePictureScorer: @Sendable () throws -> any PictureScoring = { try OpenNSFW() }

    init(server: EventServer, hosting: HostingSession, rolls: JournalModel, rollsRoot: URL, queue: UploadQueue,
         albumCopies: AlbumCopies, folder: GroupFilmsFolder, identities: any GuestIdentityStoring, miniAppIdentities: (any GuestIdentityStoring)? = nil,
         joinHost: String?, supportAddress: String?, functions: any ServerFunctions) {
        self.server = server
        self.hosting = hosting
        self.rolls = rolls
        self.rollsRoot = rollsRoot
        self.queue = queue
        self.albumCopies = albumCopies
        self.joinHost = joinHost
        self.supportAddress = supportAddress
        self.identities = identities
        self.miniAppIdentities = miniAppIdentities
        self.folder = folder
        self.placesURL = folder.url.appending(path: "places.json")
        self.uploader = PictureUploader(functions: functions)
        places = (try? JSONDecoder().decode([LocalPlace].self, from: Data(contentsOf: placesURL))) ?? []
        hosting.accountDeleted = { [weak self] in self?.accountDeleted() }
        hosting.accountChanged = { [weak self] in self?.keepAlbumCopies() }
        keepAlbumCopies()
        GroupFilmsSetup.emptyWebCache()
        recovering = Task { [rolls] in await rolls.recoverAtLaunch() }
    }

    // MARK: Places

    func place(_ eventID: String) -> LocalPlace? { places.first { $0.eventID == eventID } }

    /// The places shown now: the guest identity's always, the Account's while it is signed in.
    var visiblePlaces: [LocalPlace] {
        let signedIn = hosting.holdsAccount
        return places.filter { $0.asGuest || signedIn }
            .sorted { $0.summary.opensAt > $1.summary.opensAt }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: placesURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(places).write(to: placesURL, options: .atomic)
        } catch {
            notice = "Immersia could not save this iPhone's Group Films. Free space and try again."
        }
    }

    /// The events whose albums this phone may keep copies of: the Host's and a joined person's, as shown now. Whoever left
    /// an event still sees its album after the reveal (V2-FR-56), with nothing kept.
    private func albumsToKeep(of places: [LocalPlace]) -> Set<String> {
        let signedIn = hosting.holdsAccount
        return Set(places.filter { ($0.asGuest || signedIn) && ($0.isHost || $0.place == .joined) }.map(\.eventID))
    }

    /// Says which albums this phone may keep, which deletes the copies of any other. It runs at a launch, each time the app
    /// comes to the screen, whenever a change of the places changes the answer, and with every change of the Account, so no
    /// way out of an event has to remember them.
    private func keepAlbumCopies() {
        albumCopies.keepOnly(eventIDs: albumsToKeep(of: places))
    }

    /// Puts the event's place last, instead of the one it had: in one change, since without a place its album's copies go.
    private func replace(_ place: LocalPlace) {
        places = places.filter { $0.eventID != place.eventID } + [place]
    }

    private func update(_ eventID: String, _ change: (inout LocalPlace) -> Void) {
        guard let index = places.firstIndex(where: { $0.eventID == eventID }) else { return }
        change(&places[index])
        save()
    }

    /// Every guest identity this phone holds: the app's own and, in the full app, the one the mini-app made.
    private func heldIdentities() -> [GuestIdentity] {
        var held: [GuestIdentity] = []
        for store in [identities, miniAppIdentities] {
            if let identity = try? store?.read(), !held.contains(identity) { held.append(identity) }
        }
        return held
    }

    private func caller(for place: LocalPlace) throws -> EventCaller {
        guard place.asGuest else { return .account }
        guard let publicID = place.guestPublicID else { return .guest(try identities.identity()) }
        // A place is only ever acted on as the identity that holds it: a new identity in its stead would be a stranger
        // to the server, and its waiting pictures could not be sent.
        guard let identity = heldIdentities().first(where: { $0.publicId == publicID }) else { throw GuestIdentityStoreError.unreadable }
        return .guest(identity)
    }

    /// Who joins through a link: the signed-in Account, so the place follows it to any iPhone, or else a guest identity
    /// this phone already holds (the mini-app's, where the guest began there), or else a new one. Joining never asks
    /// anyone to sign in (V2-FR-02, V2-FR-21).
    private func joiningCaller() throws -> EventCaller {
        if hosting.holdsAccount { return .account }
        return .guest(try identities.read() ?? miniAppIdentities?.read() ?? identities.identity())
    }

    /// Who acts on a link that was opened: the person who already holds a place in its event on this phone, so a guest who
    /// joined in the mini-app, or before signing in, comes back to their own Roll (V2-FR-19); otherwise whoever joins now.
    private func caller(forLink code: String) throws -> EventCaller {
        if let eventID = linkEvents[code], let held = place(eventID), held.place != .none { return try caller(for: held) }
        return try joiningCaller()
    }

    /// Whether this phone holds a guest identity, for Delete Guest Identity in Settings (V2-FR-57).
    var hasGuestIdentity: Bool { !heldIdentities().isEmpty }
    /// Whether support blocked a guest identity of this phone, as far as its places say.
    var guestIsBlocked: Bool { places.contains { $0.asGuest && $0.blockReference != nil } }

    #if DEBUG
    /// Debug builds only: a place as a screen test's scenario sets it (`DebugGroupFilms`).
    func adoptForTesting(_ place: LocalPlace) {
        replace(place)
        save()
    }
    #endif

    // MARK: Hosting

    /// Reads the balance for a page that shows it, and again after 1, 2, 4 s and so on, at most every 30 s, until the server
    /// answers. The page runs this and ends it.
    func readBalance() async {
        var asked = 0
        while await !refreshBalance() {
            asked += 1
            guard (try? await pause(.seconds(Self.waitToAskAgain(after: asked)))) != nil else { return }
        }
    }

    /// Reads the balance once, and says whether the server answered.
    @discardableResult
    func refreshBalance() async -> Bool {
        do {
            keepBalance(try await server.balance())
            return true
        } catch {
            // A page that closed while it read says nothing of the server.
            if !Task.isCancelled { balanceReadFailed = true }
            return false
        }
    }

    /// Keeps a balance the server gave, here or to `RollShop`.
    func keepBalance(_ rolls: Int) {
        balance = rolls
        balanceReadFailed = false
    }

    /// Load Film (V2-FR-13): the event is made on the server, its Rolls set aside and its Join Code issued at once.
    func loadFilm(_ setup: EventSetup) async -> Bool {
        let requestID = loadRequestID ?? GuestIdentity.make().publicId
        loadRequestID = requestID
        return await run { [self] in
            let loaded = try await server.loadFilm(setup, requestID: requestID)
            loadRequestID = nil
            let view = try await server.hostView(eventID: loaded.eventId)
            hostViews[loaded.eventId] = view
            replace(LocalPlace(eventID: loaded.eventId, summary: view.summary, isHost: true, asGuest: false, place: .none,
                               joinCode: view.joinCode ?? loaded.joinCode, joinCodeGeneration: view.joinCodeGeneration))
            save()
            openEvent = loaded.eventId
            await refreshBalance()
            // Asked once the event's page is up, so the question never stands in the way of the event.
            Task { await askForTheAlert(as: .account) }
        }
    }

    /// Asks for the Host's view of an event they host. Returns why the server did not answer, or nil where it did.
    @discardableResult
    func refreshHostView(_ eventID: String) async -> ServerError? {
        guard let place = place(eventID), place.isHost else { return nil }
        asks += 1
        let ask = asks
        do {
            let view = try await server.hostView(eventID: eventID)
            guard ask > hostViewFrom[eventID, default: 0], isHeld(place) else { return nil }
            hostViewFrom[eventID] = ask
            hostViews[eventID] = view
            update(eventID) {
                if ask > newsFrom[eventID, default: 0] { $0.summary = view.summary }
                $0.joinCode = view.joinCode
                $0.joinCodeGeneration = view.joinCodeGeneration
            }
        } catch .refused(.notTheHost) {
            update(eventID) { $0.isHost = false }
        } catch {
            return error.isAnswer ? nil : error
        }
        return nil
    }

    /// The Host takes one Roll from their own event, like any guest (V2-FR-25).
    func takeHostRoll(_ eventID: String) async {
        guard let code = place(eventID)?.joinCode, case .signedIn(let name) = hosting.phase else { return }
        _ = await join(code: code, guestName: name)
    }

    func setJoiningPaused(_ eventID: String, _ paused: Bool) async {
        await hostAction(eventID) { try await self.server.setJoiningPaused(eventID: eventID, paused: paused) }
    }

    func replaceJoinCode(_ eventID: String) async {
        guard let generation = place(eventID)?.joinCodeGeneration else { return }
        await hostAction(eventID) { _ = try await self.server.replaceJoinCode(eventID: eventID, generation: generation) }
    }

    func addRolls(_ eventID: String, _ rolls: Int) async {
        let requestID = GuestIdentity.make().publicId
        await hostAction(eventID) { try await self.server.addRolls(eventID: eventID, rolls: rolls, requestID: requestID) }
        await refreshBalance()
    }

    func updateTimes(_ eventID: String, start: EventServer.StartChange?, endsAt: Date?, revealDelay: TimeInterval?) async -> Bool {
        await hostAction(eventID) {
            try await self.server.updateTimes(eventID: eventID, start: start, endsAt: endsAt, revealDelay: revealDelay)
        }
    }

    func endEarly(_ eventID: String) async {
        await hostAction(eventID) { try await self.server.endEarly(eventID: eventID) }
        await refreshBalance()
    }

    func rename(_ eventID: String, _ title: String) async -> Bool {
        await hostAction(eventID) { try await self.server.rename(eventID: eventID, title: title) }
    }

    func removeGuest(_ eventID: String, membershipID: String) async {
        await hostAction(eventID) { try await self.server.removeGuest(eventID: eventID, membershipID: membershipID) }
    }

    func removePictureAsHost(_ eventID: String, pictureID: String) async -> Bool {
        await hostAction(eventID) { try await self.server.removePictureAsHost(eventID: eventID, pictureID: pictureID) }
    }

    /// The Host switches the view-only web album on, after the reveal, or off (V2-FR-47).
    func setWebAlbum(_ eventID: String, _ on: Bool) async {
        await hostAction(eventID) { try await self.server.setWebAlbum(eventID: eventID, on: on) }
    }

    /// The Host deletes the whole event (V2-FR-55); this phone's own waiting pictures and prints for it go too.
    func deleteEvent(_ eventID: String) async {
        let deleted = await run { try await self.server.deleteEvent(eventID: eventID) }
        guard deleted else { return }
        await forget(eventID)
        await refreshBalance()
    }

    @discardableResult
    private func hostAction(_ eventID: String, _ work: @escaping @MainActor () async throws -> Void) async -> Bool {
        let done = await run(work)
        await refreshHostView(eventID)
        return done
    }

    // MARK: Joining

    func handle(url: URL) -> Bool {
        guard let joinHost, let code = JoinLink.code(in: url, host: joinHost) else { return false }
        joinRequest = JoinRequest(code: code)
        return true
    }

    func link(for place: LocalPlace) -> URL? {
        guard let joinHost, let code = place.joinCode else { return nil }
        return JoinLink.url(code: code, host: joinHost)
    }

    func preview(code: String) async throws(ServerError) -> JoinPreview {
        let first: EventCaller
        do { first = try caller(forLink: code) } catch { throw .failed("The guest identity is unavailable") }
        let preview = try await settledPreview(code: code, as: first)
        guard let eventID = preview.event?.eventId else { return preview }
        linkEvents[code] = eventID
        // The link names an event this phone already holds a place in, as someone else than first asked.
        if let held = try? caller(forLink: code), held != first { return try await settledPreview(code: code, as: held) }
        return preview
    }

    private func settledPreview(code: String, as caller: EventCaller) async throws(ServerError) -> JoinPreview {
        let preview = try await server.preview(code: code, as: caller)
        // A link to no event is answered before anyone asks who opened it.
        guard let phone = hosting.phone, preview.event != nil || preview.status == .blocked,
              await phone.settles(caller, told: preview.blockReference) else { return preview }
        return try await server.preview(code: code, as: caller)
    }

    /// Opens an event the server says this person is in. Where its place is not on this iPhone, after a reinstall or once
    /// iOS has cleared the mini-app's data, the server gives it back first: joining again returns the same place.
    func openAsMember(code: String, eventID: String) async -> Bool {
        if let held = place(eventID), held.place != .none {
            joinRequest = nil
            openEvent = eventID
            return true
        }
        return await join(code: code, guestName: "")
    }

    /// Joins, or rejoins, with only a Guest Name (V2-FR-21): the Roll's local Film is made so the guest can shoot offline.
    func join(code: String, guestName: String) async -> Bool {
        await run { [self] in
            let caller = try caller(forLink: code)
            if let phone = hosting.phone, await !phone.letsIn(caller) {
                if caller == .account { await hosting.refresh() }
                throw ServerError.refused(.blocked)
            }
            let joined = try await server.join(code: code, guestName: guestName, as: caller)
            let eventID = joined.event.eventId
            #if APPCLIP
            let newcomer = self.place(eventID).map { $0.place == .none } ?? true
            #endif
            var place = self.place(eventID) ?? LocalPlace(eventID: eventID, summary: joined.event, isHost: false,
                                                           asGuest: caller != .account, place: .joined)
            place.summary = joined.event
            place.place = .joined
            place.guestName = joined.guestName
            place.asGuest = caller != .account
            if case .guest(let identity) = caller { place.guestPublicID = identity.publicId } else { place.guestPublicID = nil }
            if place.rollFilmID == nil || rolls.film(place.rollFilmID!) == nil {
                let film = try rolls.loadEventRoll(eventID: eventID, camera: Self.package(for: joined.event.camera),
                                                   title: joined.event.title, filmStock: Self.filmStock(joined.event.filmStock),
                                                   exposuresUsed: max(joined.exposuresUsed, joined.withdrawnThrough))
                place.rollFilmID = film.id
            }
            replace(place)
            save()
            joinRequest = nil
            #if APPCLIP
            // Having just taken a Roll in the mini-app, the guest goes straight to the camera: from the link to the
            // shooting screen is the name and one tap (V2-FR-21).
            if newcomer, joined.event.phase == .open, joined.exposuresUsed < joined.event.exposuresPerRoll { shootOnArrival = eventID }
            #endif
            openEvent = eventID
            Task { await askForTheAlert(as: caller) }
        }
    }

    static func package(for camera: EventCamera) -> CameraPackage {
        switch camera {
        case .disposable: CameraCatalog.disposable1990s
        case .sixBySix: CameraCatalog.mediumFormat6x6
        case .instant: CameraCatalog.instant1970s
        }
    }

    static func filmStock(_ stock: EventFilmStock?) -> FilmStock? {
        switch stock {
        case .color: .color
        case .blackAndWhite: .blackAndWhite
        case nil: nil
        }
    }

    // MARK: The member

    func leave(_ eventID: String) async {
        guard let place = place(eventID) else { return }
        let left = await run { try await self.server.leave(eventID: eventID, as: try self.caller(for: place)) }
        if left { ownChange(eventID) { $0.place = .left } }
    }

    func setGuestName(_ eventID: String, _ name: String) async -> Bool {
        guard let place = place(eventID) else { return false }
        let done = await run { try await self.server.setGuestName(eventID: eventID, name: name, as: try self.caller(for: place)) }
        if done { ownChange(eventID) { $0.guestName = name.trimmingCharacters(in: .whitespacesAndNewlines) } }
        return done
    }

    /// A change the person made and the server has taken: a member's view asked for before it knows nothing of it.
    private func ownChange(_ eventID: String, _ change: (inout LocalPlace) -> Void) {
        asks += 1
        newsFrom[eventID] = asks
        update(eventID, change)
    }

    /// Withdraw Before Reveal (V2-FR-50): every picture of the guest's goes for good. What waits on this phone, and its
    /// Instant prints, are deleted at once, offline included; the server is told now or when the phone is next online.
    func withdraw(_ eventID: String) async {
        guard let place = place(eventID), let filmID = place.rollFilmID else { return }
        let used = rolls.film(filmID)?.captures.count ?? 0
        await retireLocally(place, throughExposure: used)
        update(eventID) { $0.pendingWithdrawal = max($0.pendingWithdrawal ?? 0, used) }
        await tellWithdrawal(eventID)
    }

    /// Tells the server the withdrawal an event is still owed, if any; nil once none is. The server then takes every
    /// picture it has of the guest, so nothing of theirs is sent while one is owed or on its way (`QueueSender`), and only
    /// one is on its way at a time: a second that came late would take a picture sent after the first.
    @discardableResult
    fileprivate func tellWithdrawal(_ eventID: String) async -> ServerError? {
        while let telling = telling[eventID] {
            if let error = await telling.value { return error }
        }
        guard let place = place(eventID), let through = place.pendingWithdrawal else { return nil }
        let task = Task { () -> ServerError? in
            defer { telling[eventID] = nil }
            return await tellWithdrawal(place, throughExposure: through)
        }
        telling[eventID] = task
        return await task.value
    }

    private func tellWithdrawal(_ place: LocalPlace, throughExposure through: Int) async -> ServerError? {
        guard let caller = try? caller(for: place) else { return .failed("The guest identity is unavailable") }
        do {
            try await server.withdraw(eventID: place.eventID, throughExposure: through, as: caller)
        } catch .refused(.alreadyRevealed) {
            notice = "The album had already revealed, so your pictures there were not withdrawn. You can remove them one at a time."
        } catch .refused(let code) where code == .eventGone || code == .removedFromEvent || code == .guestTokenRefused {
            // Nothing of the guest's is left to withdraw.
        } catch {
            // Unreachable or refused for a moment: told on the next sync, or before the next picture is sent.
            return error
        }
        // One made meanwhile reaches further, and is still owed.
        update(place.eventID) { if $0.pendingWithdrawal == through { $0.pendingWithdrawal = nil } }
        return nil
    }

    func removeMyPicture(_ eventID: String, exposureNumber: Int) async -> Bool {
        guard let place = place(eventID) else { return false }
        return await run {
            try await self.server.removeMyPicture(eventID: eventID, exposureNumber: exposureNumber, as: try self.caller(for: place))
        }
    }

    func report(_ eventID: String, pictureID: String, reason: ReportReason) async -> Bool {
        guard let place = place(eventID) else { return false }
        let done = await run {
            try await self.server.report(eventID: eventID, pictureID: pictureID, reason: reason, as: try self.caller(for: place))
        }
        if done { notice = "Thank you. The Host and Immersia's support have the report." }
        return done
    }

    func album(_ eventID: String) async throws -> Album {
        guard let place = place(eventID) else { throw ServerError.refused(.notAMember) }
        let caller = try caller(for: place), asked = ContinuousClock.now
        do {
            let album = try await server.album(eventID: eventID, as: caller)
            await albumCopies.list(album, eventID: eventID, asked: asked)
            return album
        } catch ServerError.refused(let reason) {
            await albumCopies.remove(eventID: eventID)
            throw ServerError.refused(reason)
        }
    }

    func markRevealSeen(_ eventID: String) {
        update(eventID) { $0.revealSeen = true }
    }

    func markSaved(_ eventID: String, pictureID: String) {
        update(eventID) { $0.savedPictures.insert(pictureID) }
    }

    /// Claim Guest Identity (V2-FR-04): the places of the phone's guest identity move to the signed-in Account, and follow
    /// it to any iPhone it signs in on.
    func claimGuestPlaces() async {
        let held = heldIdentities()
        guard hosting.isSignedIn, !held.isEmpty else { return }
        let done = await run { [self] in
            var keptPlaces = 0
            for identity in held {
                let (moved, kept) = try await server.claim(identity)
                for eventID in moved {
                    update(eventID) {
                        $0.asGuest = false
                        $0.guestPublicID = nil
                    }
                }
                keptPlaces += kept.count
            }
            if keptPlaces > 0 {
                notice = "Your Account already had a place in \(keptPlaces == 1 ? "one of these Group Films" : "some of these Group Films"), so both places stay as they were, each with its own Roll."
            }
        }
        if done { await refresh() }
    }

    /// Delete Guest Identity (V2-FR-57): every picture of the phone's guest identity goes from every event it joined, its
    /// waiting pictures never upload, and its Instant prints on this phone go too. A blocked guest's identity stays on the phone, since the block stays with it.
    func deleteGuestIdentity() async {
        let held = heldIdentities()
        guard !held.isEmpty else { return }
        var blocked = false
        let done = await run {
            for identity in held where try await self.server.deleteGuestIdentity(identity) { blocked = true }
        }
        guard done else { return }
        for place in places where place.asGuest { await forget(place.eventID) }
        if blocked {
            notice = "Your guest identity's pictures were deleted. The block stays."
            return
        }
        try? identities.delete()
        try? miniAppIdentities?.delete()
        notice = "Your guest identity and its pictures were deleted."
    }

    /// Delete Account removed the person's pictures everywhere (V2-FR-05): what waits on this phone for the Account's
    /// places, and their Instant prints, go too.
    private func accountDeleted() {
        Task {
            for place in places where !place.asGuest { await forget(place.eventID) }
        }
    }

    // MARK: Syncing with the server

    /// One pass over every place (`refresh`).
    @MainActor
    private final class Pass {
        /// The places the server did not answer for.
        var unanswered: Set<String> = []
        /// Places are asked about one at a time from now on: the connection dropped, or the server has too much to do.
        var inTurn = false

        func ended(_ eventID: String, unanswered error: ServerError?) {
            guard let error else { return }
            unanswered.insert(eventID)
            // The one refusal that is no answer is for want of a sign-in token, which says nothing of server or connection.
            if case .refused = error { return }
            inTurn = true
        }
    }

    /// Learns what changed while the phone was away, for every place: a moved End Time, the reveal, a removal or a
    /// deleted event (V2-FR-31, V2-FR-53, V2-FR-55), and sends what it owes the server.
    func refresh() async {
        let pass = Pass()
        self.pass = pass
        await recovering?.value
        await sync(places.filter { $0.asGuest || hosting.holdsAccount }.map(\.eventID), in: pass)
        if self.pass === pass, hosting.isSignedIn { await adoptAccountPlaces(in: pass) }
        guard self.pass === pass else { return }
        // Last, so a removal is acted on and a withdrawal told before any of the place's pictures is developed or sent.
        startDevelopment()
        startUploads()
        // A place the server did not answer for is asked about once more, but only now: no picture waits for it, and so none
        // waits longer than when each place was asked about once, one after another, whatever fails and however late.
        await sync(places.map(\.eventID).filter(pass.unanswered.contains), in: pass)
    }

    /// Syncs places side by side, five at a time: with two questions each that is 10 of the 16 queries Convex's smallest
    /// deployment runs at once. Once the server does not answer for one, because the connection dropped or the server has
    /// too much to do, the rest follow one at a time.
    private func sync(_ eventIDs: [String], in pass: Pass) async {
        var left = eventIDs[...]
        await withTaskGroup(of: Void.self) { group in
            var underWay = 0
            while self.pass === pass, !pass.inTurn, let eventID = left.first {
                guard underWay < 5 else {
                    await group.next()
                    underWay -= 1
                    continue
                }
                left.removeFirst()
                underWay += 1
                let session = Task { await startSession(eventID) }
                group.addTask { await pass.ended(eventID, unanswered: self.sync(eventID, together: true, after: session)) }
                // One at a time: each start reads all of its guest identity's sessions on the server, so two side by side
                // conflict there and one can fail.
                if await session.value != nil { break }
            }
        }
        await syncInTurn(left, in: pass)
    }

    /// Syncs places one at a time, and asks one question after another until a place is answered for.
    private func syncInTurn(_ eventIDs: some Sequence<String>, in pass: Pass) async {
        var together = false
        for eventID in eventIDs {
            guard self.pass === pass else { return }
            let unanswered = await sync(eventID, together: together)
            pass.ended(eventID, unanswered: unanswered)
            together = unanswered == nil
        }
    }

    /// Starts the guest session a place's member's view needs, where it holds none. Returns why the server did not
    /// answer, or nil where it did.
    private func startSession(_ eventID: String) async -> ServerError? {
        guard let place = place(eventID), place.place == .joined || place.place == .left, let caller = try? caller(for: place) else { return nil }
        do {
            _ = try await server.guestToken(eventID: eventID, as: caller)
            return nil
        } catch {
            return error.isAnswer ? nil : error
        }
    }

    /// Brings in the events the signed-in Account hosts or joined on another iPhone (V2-FR-04, V2-FR-61).
    private func adoptAccountPlaces(in pass: Pass) async {
        if let hosted = try? await server.hostedEvents() {
            for summary in hosted where place(summary.eventId) == nil {
                places.append(LocalPlace(eventID: summary.eventId, summary: summary, isHost: true, asGuest: false, place: .none))
            }
        }
        if let joined = try? await server.joinedEvents() {
            for entry in joined {
                if let existing = place(entry.event.eventId), existing.place != .none || existing.asGuest { continue }
                var place = place(entry.event.eventId)
                    ?? LocalPlace(eventID: entry.event.eventId, summary: entry.event, isHost: entry.isHost, asGuest: false, place: entry.status)
                place.place = entry.status
                place.guestName = entry.guestName
                replace(place)
            }
        }
        save()
        await sync(places.filter { !$0.asGuest && $0.place != .none && $0.rollFilmID == nil }.map(\.eventID), in: pass)
    }

    func sync(_ eventID: String) async { await sync(eventID, together: true) }

    /// Syncs one place, its two questions together where they can be. A pass has the place's guest session on its way
    /// already. Returns why the server did not answer, when nothing or only a part of the place's news was learned, or nil
    /// where it did.
    @discardableResult
    private func sync(_ eventID: String, together: Bool, after session: Task<ServerError?, Never>? = nil) async -> ServerError? {
        guard let place = place(eventID), let caller = try? caller(for: place) else { return nil }
        asks += 1
        var ask = asks
        // A Host's own view, or anyone else's view as a member, is asked for beside the standing, which saves a round trip,
        // but after it where a withdrawal is still to be told, or a guest session to be started that is not on its way. The
        // standing is acted on before a member's view, and returning before that is used cancels it.
        let together = together && place.pendingWithdrawal == nil
        async let hosted = together && place.isHost ? refreshHostView(eventID) : nil
        let asksAsMember = if together, !place.isHost, place.place == .joined || place.place == .left {
            if session != nil { true } else { await server.canAskAsMember(eventID: eventID, as: caller) }
        } else { false }
        async let early = asksAsMember ? memberView(eventID, as: caller, after: session) : nil
        // A place whose standing has no answer, or says it is over, is waited for no longer than its standing.
        defer { session?.cancel() }
        var standing: EventStanding
        do {
            standing = try await server.standing(eventID: eventID, as: caller)
            // An event that is over is answered before anyone asks who wants to know.
            if let phone = hosting.phone, standing.event != .deleted, standing.event != .gone,
               await phone.settles(caller, told: standing.blockReference) {
                standing = try await server.standing(eventID: eventID, as: caller)
            }
        } catch {
            return error.isAnswer ? nil : error
        }
        guard isHeld(place) else { return nil }
        if standing.blockReference != place.blockReference { update(eventID) { $0.blockReference = standing.blockReference } }
        switch standing.event {
        case .deleted:
            await end(place, message: "\(place.summary.title) was deleted by its Host. Its pictures are gone for everyone.")
            return nil
        case .gone:
            await end(place, message: "The album of \(place.summary.title) has ended.")
            return nil
        default:
            break
        }
        if standing.place == .removed {
            await retireLocally(place, throughExposure: .max)
            newsFrom[eventID] = ask
            update(eventID) { $0.place = .removed }
            return nil
        }
        // A blocked person is told nothing more of the event; what they took waits here for the block to be lifted.
        if standing.blockReference != nil { return nil }
        if let error = await session?.value { return error }
        var unanswered = await tellWithdrawal(eventID)
        if unanswered?.isAnswer == true { unanswered = nil }
        // Before the view as a member is asked for, whose word on the event is then the newer one.
        if place.isHost, let error = together ? await hosted : await refreshHostView(eventID) { unanswered = error }
        var view: MemberView?
        if standing.place == .joined || standing.place == .left {
            do {
                if asksAsMember {
                    view = try await early
                } else {
                    // The session first: the view is as new as its own question.
                    _ = try await server.guestToken(eventID: eventID, as: caller)
                    asks += 1
                    ask = asks
                    view = try await server.memberView(eventID: eventID, as: caller)
                }
            } catch let error as ServerError where error.isAnswer {
            } catch {
                unanswered = error as? ServerError ?? .unreachable
            }
        }
        guard isHeld(place) else { return unanswered }
        if let view, ask > newsFrom[eventID, default: 0] {
            newsFrom[eventID] = ask
            update(eventID) {
                if ask > hostViewFrom[eventID, default: 0] { $0.summary = view.event }
                $0.place = view.status
                $0.guestName = view.guestName
            }
            // A Roll joined on another iPhone, or before this phone kept its Film, gets its local Film to shoot on.
            if self.place(eventID)?.rollFilmID == nil, view.status == .joined, view.event.phase == .open || view.event.phase == .scheduled {
                if let film = try? rolls.loadEventRoll(eventID: eventID, camera: Self.package(for: view.event.camera),
                                                       title: view.event.title, filmStock: Self.filmStock(view.event.filmStock),
                                                       exposuresUsed: max(view.exposuresUsed, view.withdrawnThrough)) {
                    update(eventID) { $0.rollFilmID = film.id }
                }
            }
        }
        guard let view else {
            if !place.isHost, standing.place == .none, !place.asGuest {
                places.removeAll { $0.eventID == eventID }
                save()
            }
            return unanswered
        }
        if let filmID = self.place(eventID)?.rollFilmID, let film = rolls.film(filmID) {
            let used = film.captures.count
            if used > (self.place(eventID)?.exposuresReported ?? 0) {
                if (try? await server.reportExposures(eventID: eventID, used: used, as: caller)) != nil {
                    update(eventID) { $0.exposuresReported = used }
                }
            }
            if view.event.phase == .revealed { retireRevealedInstantPrints(film: film, eventID: eventID) }
        }
        return unanswered
    }

    private func memberView(_ eventID: String, as caller: EventCaller, after session: Task<ServerError?, Never>?) async throws(ServerError) -> MemberView {
        if let error = await session?.value { throw error }
        return try await server.memberView(eventID: eventID, as: caller)
    }

    /// Whether this phone still holds a place as the person who was asked about: an answer for one that has left it
    /// meanwhile, or that someone else took since, has nothing left to act on.
    private func isHeld(_ place: LocalPlace) -> Bool {
        guard let held = self.place(place.eventID) else { return false }
        return held.asGuest == place.asGuest && held.guestPublicID == place.guestPublicID
    }

    /// At the reveal the shooter's own Instant prints leave the phone, once each has reached the server, and the shooter
    /// sees them in the album like everyone else (V2-FR-32).
    private func retireRevealedInstantPrints(film: Film, eventID: String) {
        guard film.camera.revealRule == .instantPerExposure else { return }
        Task {
            for capture in film.captures where !capture.isDiscarded {
                guard await !queue.contains(eventID: eventID, exposureNumber: capture.sequenceNumber),
                      (try? rolls.repository.mediaAsset(filmID: film.id, sequenceNumber: capture.sequenceNumber, kind: .source)) == nil
                else { continue }
                try? rolls.repository.retireEventCapture(filmID: film.id, sequenceNumber: capture.sequenceNumber)
            }
            rolls.refresh()
        }
    }

    /// Asks the server about an event when its next turn comes, and again until the answer has turned. The server alone
    /// decides the phase, so a phone whose clock runs ahead, or that gets no answer, shows nothing early and asks again
    /// after 1, 2, 4 s and so on, at most every 30 s. The first question comes 0.2 to 2 s after the turn, at random, so
    /// that an event's guests do not all ask in one instant. The event's page runs this, and ends it
    /// (`GroupFilmEventView.awaitedTurn`).
    func askAtTheTurn(_ turn: Date, of eventID: String) async {
        var wait = max(0, turn.timeIntervalSinceNow) + .random(in: 0.2...2), asked = 0
        while place(eventID)?.nextTurn == turn, (try? await pause(.seconds(wait))) != nil {
            // A task of its own: the first of the answers can already end the page's task, which would cut off the rest.
            await Task<Void, Never> { await sync(eventID) }.value
            asked += 1
            wait = Self.waitToAskAgain(after: asked)
        }
    }

    /// How long an open page waits before it asks again, in seconds, once it has asked this many times in vain.
    static func waitToAskAgain(after asked: Int) -> Double { min(pow(2, Double(asked - 1)), 30) }

    /// Deletes what this phone keeps for an event up to an exposure: its waiting pictures, which never upload, and its
    /// local captures and Instant prints (V2-FR-50, V2-FR-53, V2-FR-55).
    private func retireLocally(_ place: LocalPlace, throughExposure: Int) async {
        _ = try? await queue.removeAll(eventID: place.eventID, throughExposure: throughExposure)
        if let filmID = place.rollFilmID, let film = rolls.film(filmID) {
            for capture in film.captures where capture.sequenceNumber <= throughExposure {
                try? rolls.repository.retireEventCapture(filmID: filmID, sequenceNumber: capture.sequenceNumber)
            }
        }
        if self.place(place.eventID)?.held != nil { update(place.eventID) { $0.held = $0.held?.filter { $0 > throughExposure } } }
        // Once more, for a picture whose Development ended before its capture was retired.
        _ = try? await queue.removeAll(eventID: place.eventID, throughExposure: throughExposure)
        rolls.refresh()
        await countWaiting()
    }

    /// The event is over for this phone: deleted by its Host, or its album ended. Everything kept for it goes.
    private func end(_ place: LocalPlace, message: String) async {
        await forget(place.eventID)
        ending = EventEnding(title: place.summary.title, message: message)
    }

    private func forget(_ eventID: String) async {
        guard let place = place(eventID) else { return }
        _ = try? await queue.removeAll(eventID: eventID)
        if let filmID = place.rollFilmID, rolls.film(filmID) != nil {
            try? await rolls.trial.deleteFilm(filmID: filmID, processor: rolls.processor)
        }
        // Once more, for a picture whose Development ended before the Film went.
        _ = try? await queue.removeAll(eventID: eventID)
        places.removeAll { $0.eventID == eventID }
        hostViews[eventID] = nil
        save()
        rolls.refresh()
        await countWaiting()
    }

    // MARK: Development and the upload queue

    /// Develops and checks every saved picture not yet queued, or whose queued copy has changed or passed no such check, one
    /// at a time, while the app is on the screen (V2-FR-33): a Disposable or 6×6 picture unseen, an Instant print from the
    /// one developed at the camera. Only a picture that passed the check is queued.
    func startDevelopment() {
        // Not while the camera is open: developing heats an older iPhone and slows its camera (RK-V2-12).
        guard active, !rolls.capture.presented else { return }
        guard developing == nil else { return developAgain = true }
        developAgain = false
        developing = Task { [weak self] in
            await self?.developPending()
            self?.developing = nil
            self?.startUploads()
            if self?.developAgain == true { self?.startDevelopment() }
        }
    }

    func developPending() async {
        let checker = PictureChecker(makePictureScorer)
        for place in places {
            guard let filmID = place.rollFilmID, let film = rolls.film(filmID), place.place != .removed else { continue }
            await unqueueLeftovers(of: place.eventID, filmID: filmID)
            let instant = film.camera.revealRule == .instantPerExposure
            for capture in film.captures where !capture.isDiscarded {
                guard active, !rolls.capture.presented, !Task.isCancelled else { return }
                let sequence = capture.sequenceNumber
                guard !couldNotSend(place.eventID, sequence), self.place(place.eventID)?.held?.contains(sequence) != true,
                      await !queue.contains(eventID: place.eventID, exposureNumber: sequence),
                      let original = (try? rolls.repository.mediaAsset(filmID: filmID, sequenceNumber: sequence, kind: .source))?.url
                else { continue }
                // An Instant print uploads once it has developed at the camera.
                if instant, capture.revealState != .revealed { continue }
                let root = rollsRoot
                let result = await Task.detached(priority: .utility) { () -> Developed in
                    guard let developed = try? EventPictureDevelopment.developed(root: root, filmID: filmID, sequenceNumber: sequence),
                          let view = try? EventPictureDevelopment.viewingCopy(of: developed) else { return .notDeveloped }
                    do {
                        return try await checker.holds(original: original, developed: view, onCard: instant) ? .held : .passed(developed, view: view)
                    } catch {
                        return .notChecked
                    }
                }.value
                switch result {
                case .passed(let developed, let view):
                    try? await queue.enqueue(eventID: place.eventID, exposureNumber: sequence, captureTime: capture.savedAt,
                                             developed: developed, view: view, check: PictureCheck.version)
                    // Withdrawn, removed or deleted while it developed: its original has gone, and so must this.
                    if (try? rolls.repository.mediaAsset(filmID: filmID, sequenceNumber: sequence, kind: .source)) == nil {
                        await unqueue(place.eventID, sequence)
                    }
                case .held:
                    // A copy queued before the check goes first, so none is left should the app stop here.
                    await unqueue(place.eventID, sequence)
                    // Nothing is held of a picture withdrawn, removed or deleted while it was checked.
                    guard (try? rolls.repository.mediaAsset(filmID: filmID, sequenceNumber: sequence, kind: .source)) != nil else { continue }
                    update(place.eventID) { $0.held = ($0.held ?? []).union([sequence]) }
                case .notDeveloped, .notChecked:
                    developmentFailures[place.eventID, default: [:]][sequence, default: 0] += 1
                    if couldNotSend(place.eventID, sequence) {
                        // First, so the page never says beside the notice that the picture waits to be sent.
                        await countWaiting()
                        notice = if case .notChecked = result {
                            "This iPhone could not check a picture of \(place.summary.title). It stays on this iPhone and is not sent unchecked."
                        } else {
                            "This iPhone could not develop a picture of \(place.summary.title). It stays on this iPhone and is not sent undeveloped."
                        }
                    }
                }
            }
        }
        await countWaiting()
    }

    /// What became of one picture in a pass of Development.
    private enum Developed: Sendable { case passed(Data, view: Data), held, notDeveloped, notChecked }

    private func unqueue(_ eventID: String, _ exposure: Int) async {
        for picture in await queue.pending(eventID: eventID) where picture.exposureNumber == exposure { try? await queue.remove(picture) }
    }

    /// Takes out of the queue each copy that may not be sent and cannot be made again, its original being gone. An original
    /// goes only once the server has its picture, or with the picture, so nothing is lost, and the copy would wait for ever.
    private func unqueueLeftovers(of eventID: String, filmID: UUID) async {
        for picture in await queue.pending(eventID: eventID) {
            guard await !queue.contains(eventID: eventID, exposureNumber: picture.exposureNumber) else { continue }
            // Only where the store says so: one that cannot be read says nothing of the original.
            guard case .success(nil) = Result(catching: {
                try rolls.repository.mediaAsset(filmID: filmID, sequenceNumber: picture.exposureNumber, kind: .source)
            }) else { continue }
            try? await queue.remove(picture)
        }
    }

    // MARK: Pictures held back

    /// The exposures of this iPhone's pictures the check held back, in the order they were taken. Only the person who took
    /// them learns of it, here.
    func heldBack(_ eventID: String) -> [Int] {
        guard let place = place(eventID), let held = place.held, let film = place.rollFilmID.flatMap(rolls.film) else { return [] }
        return film.captures.filter { !$0.isDiscarded && held.contains($0.sequenceNumber) }.map(\.sequenceNumber)
    }

    /// A held picture, developed again from its original: no developed copy of it is kept. Nil where it cannot be developed.
    func heldPicture(_ eventID: String, exposureNumber: Int) async -> Data? {
        guard let filmID = place(eventID)?.rollFilmID else { return nil }
        let root = rollsRoot
        return await Task.detached(priority: .userInitiated) {
            try? EventPictureDevelopment.developed(root: root, filmID: filmID, sequenceNumber: exposureNumber)
        }.value
    }

    /// Deletes a held picture for good; its exposure stays used. False where it could not be deleted.
    func deleteHeld(_ eventID: String, exposureNumber: Int) async -> Bool {
        guard let filmID = place(eventID)?.rollFilmID else { return false }
        do { try rolls.repository.retireEventCapture(filmID: filmID, sequenceNumber: exposureNumber) } catch { return false }
        update(eventID) { $0.held?.remove(exposureNumber) }
        rolls.refresh()
        await countWaiting()
        return true
    }

    /// One pass of the upload queue, retried on its own until the album ends (V2-FR-35).
    func startUploads() {
        guard uploading == nil else { return uploadAgain = true }
        uploadAgain = false
        uploading = Task { [weak self] in
            await self?.uploadPass()
            self?.uploading = nil
            if self?.uploadAgain == true { self?.startUploads() }
        }
    }

    func uploadPass() async {
        let results = await queue.run(using: QueueSender(owner: self)) { await self.finished($0) }
        if !results.isEmpty { rolls.refresh() }
        await countWaiting()
    }

    /// Deals with one picture as soon as the server has answered for it, so a long pass leaves no stored picture to be
    /// developed, asked for and counted again.
    private func finished(_ result: UploadResult) async {
        switch result {
        case .stored(let picture):
            if let filmID = place(picture.eventID)?.rollFilmID {
                // Its original goes once the server has it whole (V2-FR-36).
                try? rolls.repository.removeEventOriginal(filmID: filmID, sequenceNumber: picture.exposureNumber)
            }
            await countWaiting()
            // Only once the other number is read, so the two change together and no picture shows in both.
            sent[picture.eventID, default: 0] += 1
        case .refused(let picture, let code):
            await refused(picture, code: code)
        }
    }

    private func refused(_ picture: QueuedPicture, code: RefusalCode) async {
        guard let place = place(picture.eventID) else { return }
        if let filmID = place.rollFilmID {
            try? rolls.repository.retireEventCapture(filmID: filmID, sequenceNumber: picture.exposureNumber)
            // Its Instant print is deleted, and the page lists prints from here.
            rolls.refresh()
        }
        await countWaiting()
        switch code {
        case .afterEndTime:
            notice = "A picture taken after shooting ended in \(place.summary.title) was not added to the album."
        case .removedFromEvent, .notAMember, .eventGone:
            await sync(picture.eventID)
        default:
            break
        }
    }

    private func couldNotSend(_ eventID: String, _ exposure: Int) -> Bool {
        (developmentFailures[eventID]?[exposure] ?? 0) >= 3
    }

    /// Counts the pictures this iPhone still holds unsent. The queue alone does not know them all: a picture is not in it
    /// before it has developed, and never if it cannot.
    func countWaiting() async {
        var unsent: [String: Set<Int>] = [:]
        for picture in await queue.pending() { unsent[picture.eventID, default: []].insert(picture.exposureNumber) }
        for place in places {
            guard let filmID = place.rollFilmID, let film = rolls.film(filmID) else { continue }
            defer { unsent[place.eventID]?.subtract(place.held ?? []) }
            let queued = unsent[place.eventID] ?? []
            for capture in film.captures where !capture.isDiscarded && !queued.contains(capture.sequenceNumber) {
                // Its original goes only once the server has the picture (V2-FR-36).
                guard (try? rolls.repository.mediaAsset(filmID: filmID, sequenceNumber: capture.sequenceNumber, kind: .source)) != nil
                else { continue }
                unsent[place.eventID, default: []].insert(capture.sequenceNumber)
            }
        }
        waiting = Dictionary(uniqueKeysWithValues: unsent.map { event, exposures in (event, exposures.count { !couldNotSend(event, $0) }) })
        staying = Dictionary(uniqueKeysWithValues: unsent.map { event, exposures in (event, exposures.count { couldNotSend(event, $0) }) })
    }

    /// What the event's page says of the pictures taken on this iPhone; nil while there is none to speak of.
    func uploadCount(_ eventID: String) -> String? {
        GroupFilmsCopy.uploadCount(waiting: waiting[eventID] ?? 0, sent: sent[eventID] ?? 0, staying: staying[eventID] ?? 0,
                                   held: heldBack(eventID).count)
    }

    /// The token or session a queued picture is sent with.
    fileprivate func sendingCaller(_ eventID: String) async throws -> String? {
        guard let place = place(eventID) else { throw ServerError.refused(.eventGone) }
        guard place.blockReference == nil else { throw ServerError.refused(.blocked) }
        return try await server.guestToken(eventID: eventID, as: caller(for: place))
    }

    fileprivate var pictureUploader: PictureUploader { uploader }

    // MARK: The app's lifecycle

    /// The app came to the screen: Development resumes, the queue runs, and it runs again whenever the network returns
    /// and every half minute while pictures wait.
    func becameActive() {
        active = true
        keepAlbumCopies()
        Task { await refresh() }
        if pathMonitor == nil {
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { [weak self] path in
                guard path.status == .satisfied else { return }
                Task { @MainActor in self?.startUploads() }
            }
            monitor.start(queue: DispatchQueue(label: "GroupFilms.network"))
            pathMonitor = monitor
        }
        timer?.cancel()
        timer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard let self else { return }
                guard self.active else { continue }
                if self.waiting.values.contains(where: { $0 > 0 }) { self.startUploads() }
                self.startDevelopment()
            }
        }
    }

    /// The app left the screen: Development pauses, as v1's does (V2-FR-33), and the queue gets the time iOS allows an
    /// app that leaves the screen to send what waits (V2-FR-35). The rest goes when the app is next opened. The mini-app
    /// gets no such time: an App Clip cannot work in the background, so it sends only while it is open (V2-FR-35).
    func enteredBackground() {
        active = false
        developing?.cancel()
        developing = nil
        timer?.cancel()
        #if !APPCLIP
        let time = BackgroundTime()
        time.identifier = UIApplication.shared.beginBackgroundTask(withName: "Group Film uploads") {
            MainActor.assumeIsolated { time.end() }
        }
        Task {
            await uploadPass()
            time.end()
        }
        #endif
    }

    // MARK: The alert

    /// Asks once to allow notifications, so the reveal's "Your Film is ready" can arrive (V2-FR-70), and registers this
    /// installation's token for the Account or the guest identity. Declining blocks nothing.
    private func askForTheAlert(as caller: EventCaller) async {
        // The mini-app asks for nothing and gets no alert: its guests come back through the same link (V2-FR-71).
        #if !APPCLIP
        guard (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) == true else { return }
        guard let token = try? await PushRegistration.shared.register() else { return }
        let installation = HostingSession.installationID()
        switch caller {
        case .account:
            try? await AccountServer(functions: hosting.functions)
                .registerPushToken(token, installationID: installation, environment: PushRegistration.environment)
        case .guest(let identity):
            try? await server.registerGuestPushToken(token, installationID: installation,
                                                     environment: PushRegistration.environment, identity: identity)
        }
        #endif
    }

    /// A tap on "Your Film is ready": the event opens once the server has said the person may still see it (V2-FR-70).
    func openFromAlert(eventID: String) async {
        guard place(eventID) != nil else { return }
        await sync(eventID)
        if place(eventID).map({ $0.place != .removed }) == true { openEvent = eventID }
    }

    // MARK: Helpers

    @discardableResult
    func run(_ work: @escaping @MainActor () async throws -> Void) async -> Bool {
        busy = true
        defer { busy = false }
        do {
            try await work()
            return true
        } catch is CancellationError {
            return false
        } catch {
            notice = GroupFilmsCopy.words(for: error)
            return false
        }
    }
}

#if !APPCLIP
/// The time iOS gives an app that leaves the screen, ended once, by the work finishing or by iOS.
@MainActor
private final class BackgroundTime {
    var identifier = UIBackgroundTaskIdentifier.invalid

    func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
#endif

/// Sends a queued picture through the upload path, with the guest's token for its event, or the Account's session.
private struct QueueSender: QueuedPictureSending {
    let owner: GroupFilms

    func send(_ picture: QueuedPicture, file: URL, view: URL?) async throws -> SendOutcome {
        // Here, which every picture passes, whatever starts the upload: nothing goes that has not passed the check, and one
        // that has not is developed and checked again.
        guard picture.check == PictureCheck.version else { throw PictureUploader.UploadError.notAsQueued }
        if let error = await owner.tellWithdrawal(picture.eventID) { throw PictureUploader.UploadError.server(error) }
        let token = try await owner.sendingCaller(picture.eventID)
        let uploader = await owner.pictureUploader
        do {
            return try await uploader.send(PictureToSend(picture, file: file, view: view, guestToken: token))
        } catch .server(.refused(.guestTokenRefused)) where token != nil {
            // The token ran out or the place changed: one fresh token, then the server's word stands.
            if let token { await owner.server.sessions.forget(token, eventID: picture.eventID) }
            let fresh = try await owner.sendingCaller(picture.eventID)
            return try await uploader.send(PictureToSend(picture, file: file, view: view, guestToken: fresh))
        }
    }
}

/// Opens the event a tap on "Your Film is ready" names, once the server has said the person may still see it (V2-FR-70).
@MainActor
final class GroupFilmAlertRouter {
    static let shared = GroupFilmAlertRouter()
    weak var groupFilms: GroupFilms?

    func open(eventID: String) {
        guard let groupFilms else { return }
        Task { await groupFilms.openFromAlert(eventID: eventID) }
    }
}
