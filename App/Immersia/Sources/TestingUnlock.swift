#if DEBUG
import EntitlementCore
import FilmDomain
import Foundation
import Observation
import SwiftUI

/// Debug-only manual testing unlock: while enabled, Load Film treats the subscription as active,
/// so every Camera loads a subscription Film and this iPhone's Trial record is never read for
/// eligibility or written. StoreKit verification and `SubscriptionController.access` are unchanged.
/// The whole type is compiled out of Release, which therefore has no unlock path or copy;
/// `Scripts/verify-release-excludes-testing-unlock.sh` checks the Release binary.
@MainActor @Observable
final class TestingUnlock {
    static let defaultsKey = "ImmersiaDebugTestingUnlock"
    static let label = "Testing unlock - Debug build"

    private let defaults: UserDefaults?

    var enabled: Bool {
        didSet { defaults?.set(enabled, forKey: Self.defaultsKey) }
    }

    /// Reads the persisted switch, which starts on in a Debug build. Without defaults the
    /// switch is in memory only and starts off, as directly constructed Journals in tests expect.
    init(defaults: UserDefaults?) {
        self.defaults = defaults
        // `bool(forKey:)` also reads a `-ImmersiaDebugTestingUnlock NO` launch argument, as UI tests pass.
        enabled = defaults.map { $0.object(forKey: Self.defaultsKey) == nil || $0.bool(forKey: Self.defaultsKey) } ?? false
    }

    /// What loading a Film uses: the verified StoreKit access, or an active subscription while unlocked.
    func loadAccess(_ verified: SubscriptionAccess) -> SubscriptionAccess {
        enabled ? .active : verified
    }
}

/// A Film loaded at launch, for screen tests whose subject comes after Load Film: launching with
/// `-ImmersiaDebugLoadedFilm <Camera id>` on an empty Journal loads a Film in that Camera as the Load screen does, with
/// the title it suggests, after iOS's own Camera request. With a Film in the Journal it does nothing, so a test's later
/// launches add none. Compiled out of Release, which `Scripts/verify-release-excludes-testing-unlock.sh` checks.
enum DebugLoadedFilm {
    static let defaultsKey = "ImmersiaDebugLoadedFilm"

    @MainActor
    static func load(into model: JournalModel, defaults: UserDefaults) async {
        guard let id = defaults.string(forKey: defaultsKey), model.films.isEmpty,
              let camera = CameraCatalog.all.first(where: { $0.id.rawValue == id }) else { return }
        do {
            _ = try await model.load(camera: camera, title: camera.suggestedTitle(roll: 1), orientation: .portrait,
                                     filmStock: camera.defaultFilmStock)
        } catch { model.report(error) }
    }
}

/// Shown on the load and plan screens while the unlock is on, so testing and screenshots are
/// never mistaken for a real subscription.
struct TestingUnlockNotice: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(TestingUnlock.label).orbitFont(.body, weight: .bold).foregroundStyle(.white)
            Text("Every Camera loads without a subscription or this iPhone's Trial. Turn off Testing unlock in Settings to test the Trial and plans.")
                .orbitFont(.footnote).foregroundStyle(Orbit.label).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("testing-unlock-notice")
    }
}

#if !APPCLIP
/// The Debug-only switch in Settings. The mini-app has no Settings.
struct TestingUnlockSection: View {
    @Bindable var unlock: TestingUnlock

    var body: some View {
        OrbitSwitchRow(title: TestingUnlock.label, isOn: $unlock.enabled, identifier: "testing-unlock-switch",
                       note: "Debug builds only. While on, every Camera loads as a subscription Film and this iPhone's Trial is not used. Turn off to test the Trial, locked and plan screens. Films loaded while on stay usable.")
    }
}
#endif
#endif
