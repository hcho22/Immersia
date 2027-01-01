/// Which of Immersia's two sets of services a build talks to (`Backend/SETUP.md`, step 11): the development ones, which the
/// beta ran on, or the public ones the App Store release runs on. An Account, an event or a Clerk session of one is
/// unknown to the other, so what an iPhone keeps for each stays apart. Read against the public server, a beta event would
/// count as deleted by its Host, and the pictures still waiting for it would be deleted from the iPhone.
public enum ServerServices: Sendable {
    case development
    case publicRelease

    /// The folder Group Films are kept in (`GroupFilmsFolder`).
    var groupFilmsFolderName: String {
        switch self {
        case .development: "GroupFilms"
        case .publicRelease: "GroupFilmsPublic"
        }
    }

    /// The Keychain service Clerk keeps its session under. The development one is Clerk's own default, the bundle
    /// identifier, which the beta's builds wrote.
    public func clerkKeychainService(bundleIdentifier: String) -> String {
        switch self {
        case .development: bundleIdentifier
        case .publicRelease: bundleIdentifier + ".public"
        }
    }
}
