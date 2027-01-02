import EntitlementCore
import FilmPersistence
import Foundation
import ImmersiaServer
import NativeAdapters
import OSLog

/// A Trial store that refuses every use, for the Group Films' own Journal: a Roll taken in a Group Film never starts,
/// uses or blocks the Trial (v2 PRD V2-FR-07). Reading finds no record, so nothing about the Trial shows there.
struct NoTrialStore: DeviceTrialStoring {
    struct Refused: Error {}
    func read() throws -> DeviceTrialRecord? { nil }
    func ensureDeviceRecord() throws -> DeviceTrialRecord { throw Refused() }
    func consume(filmID: UUID, captureID: String?, savedAt: Date) throws { throw Refused() }
}

extension ServerServices {
    /// Debug builds read the development services' settings and Release builds the public ones' (`Config/Server.debug.xcconfig`
    /// and `Config/Server.release.xcconfig`).
    static var ofThisBuild: ServerServices {
        #if DEBUG
        .development
        #else
        .publicRelease
        #endif
    }
}

extension PhoneCheck {
    /// The check for this build, in the folder its Group Films are kept in; nil where that cannot be found.
    static func make(functions: any ServerFunctions) -> PhoneCheck? {
        #if DEBUG
        let environment = DeviceCheckEnvironment.development
        #else
        let environment = DeviceCheckEnvironment.production
        #endif
        guard let folder = try? GroupFilmsFolder.locate(appGroup: ServerConfiguration.appGroup(in: Bundle.main.infoDictionary ?? [:]),
                                                         services: .ofThisBuild)
        else { return nil }
        return PhoneCheck(functions: functions, folder: folder, environment: environment)
    }
}

@MainActor
enum GroupFilmsSetup {
    private static let albumCopies = URL.cachesDirectory.appending(path: "AlbumCopies", directoryHint: .isDirectory)

    #if !APPCLIP
    /// Group Films, where the app has a hosting session (a server configuration, or a Debug stand-in); nil otherwise.
    ///
    /// They are kept in the folder the mini-app shares (`GroupFilmsFolder`), so a guest who joined in the mini-app finds
    /// the same event, Roll and waiting pictures here, with the mini-app's guest identity read from the Keychain
    /// (V2-FR-19). The full app marks the folder as its own, so a mini-app still open hands over instead of writing.
    static func make(hosting: HostingSession?, in locateFolder: @MainActor () throws -> GroupFilmsFolder = locateFolder) -> GroupFilms? {
        guard let hosting else {
            deleteAlbumCopies()
            return nil
        }
        do {
            #if DEBUG
            if let debug = DebugGroupFilms.make(hosting: hosting) { return debug }
            #endif
            let configuration = ServerConfiguration.main
            let folder = try locateFolder()
            if folder.isShared { try folder.markTakenOverByFullApp() }
            return try make(hosting: hosting, folder: folder, identities: KeychainGuestIdentityStore(),
                            miniAppIdentities: KeychainGuestIdentityStore.miniApp, joinHost: configuration?.joinHost,
                            supportAddress: configuration?.supportAddress)
        } catch {
            logDidNotOpen(error)
            deleteAlbumCopies()
            return nil
        }
    }

    private static func locateFolder() throws -> GroupFilmsFolder {
        try GroupFilmsFolder.locate(appGroup: ServerConfiguration.appGroup(in: Bundle.main.infoDictionary ?? [:]), services: .ofThisBuild)
    }
    #endif

    /// Writes why Group Films did not open to the iPhone's own log, since nothing on the screen can say it.
    static func logDidNotOpen(_ error: any Error) {
        Logger(subsystem: Bundle.main.bundleIdentifier ?? "Immersia", category: "GroupFilms")
            .error("Group Films did not open: \(String(describing: error), privacy: .public)")
    }

    /// For a launch with no Group Films, in a version with no server or where their store does not open: nobody can open an
    /// album then, and nothing else would end the copies a launch before made.
    static func deleteAlbumCopies() {
        try? FileManager.default.removeItem(at: albumCopies)
        emptyWebCache()
    }

    /// The version before `AlbumCopies` showed albums through the system's web cache, where their pictures stayed when their
    /// event left. Nothing puts one there now. Emptying it takes several milliseconds, too long for a launch.
    static func emptyWebCache() {
        Task.detached(priority: .utility) { URLCache.shared.removeAllCachedResponses() }
    }

    static func make(hosting: HostingSession, folder: GroupFilmsFolder, identities: any GuestIdentityStoring,
                     miniAppIdentities: (any GuestIdentityStoring)? = nil, joinHost: String?, supportAddress: String?,
                     albumCopies: URL = albumCopies,
                     freeSpace: any FreeSpaceReading = VolumeFreeSpaceReader(url: .cachesDirectory)) throws -> GroupFilms {
        let rollsRoot = folder.url.appending(path: "Rolls", directoryHint: .isDirectory)
        let rolls = try JournalModel(root: rollsRoot, trialStore: NoTrialStore(), subscriptions: nil)
        let queue = try UploadQueue(directory: folder.url.appending(path: "Uploads", directoryHint: .isDirectory),
                                    check: PictureCheck.version)
        // Where the low-storage warning would show (DEC-12) nothing is kept, so a copy never takes the room a capture needs.
        // A reading that fails counts as low, which only means downloading again.
        let copies = AlbumCopies(directory: albumCopies) {
            (try? freeSpace.availableBytes()).map { !LowStorage.isLow(availableBytes: $0) } ?? false
        }
        return GroupFilms(server: EventServer(functions: hosting.functions), hosting: hosting, rolls: rolls, rollsRoot: rollsRoot,
                          queue: queue, albumCopies: copies, folder: folder,
                          identities: identities, miniAppIdentities: miniAppIdentities,
                          joinHost: joinHost, supportAddress: supportAddress, functions: hosting.functions)
    }
}
