import ImmersiaServer
import SwiftUI

/// The Account in Settings (V2-FR-05): who is signed in, Sign Out, and Delete Account, reached from Settings in one tap
/// and confirmed with a second (guideline 5.1.1(v)). Shown only where the app has a server and someone is signed in, or
/// to say the Account was just deleted; signed out, Settings has no Account heading, since sign-in is reached only from
/// Host a Group Film (V2-FR-02). Settings refreshes the session when it opens (`SettingsView`).
struct AccountSettingsSection: View {
    let hosting: HostingSession
    @Environment(\.groupFilms) private var groupFilms
    @Environment(\.rollShop) private var rollShop
    @State private var confirmDelete = false
    @State private var showingRolls = false

    static let deleteMessage = deleteMessage(removing: "Your Account, its sign-in, any Rolls")

    /// A blocked person's sign-in stays, or deleting the Account would end the block (V2-FR-58).
    static let blockedDeleteMessage = deleteMessage(removing: "Your Account, any Rolls")
        + " You are blocked from Group Films, so your sign-in and the block stay."

    private static func deleteMessage(removing account: String) -> String {
        "Every picture you took in any Group Film is removed for everyone, sealed or revealed, with your name. \(account) in your balance and your link to a subscription are removed too, and that subscription's free Rolls are not given again. Copies others already saved to Photos cannot be recalled. An Apple subscription keeps billing until you cancel it in iPhone Settings. Your personal Films stay on this iPhone."
    }

    var body: some View {
        if hosting.phase != .signedOut || hosting.accountDeletedNotice { section }
    }

    private var section: some View {
        VStack(alignment: .leading, spacing: 12) {
            OrbitSectionLabel("Account").padding(.leading, 4).padding(.top, 8)
            if hosting.accountDeletedNotice {
                OrbitNote(.info, "Your Account was deleted. Your personal Films are still here.", identifier: "account-deleted")
            }
            switch hosting.phase {
            case .signedOut:
                EmptyView()
            case .needsAccount, .signedIn, .blocked:
                if let reference = hosting.blockReference {
                    BlockedNotice(reference: reference, supportAddress: groupFilms?.supportAddress)
                }
                if case .signedIn(let name) = hosting.phase {
                    Text("Signed in as \(name)").orbitFont(.body, weight: .semibold).foregroundStyle(.white)
                        .orbitRow().accessibilityIdentifier("account-name")
                    if let rollShop {
                        // The balance and buying Rolls (V2-FR-60, V2-FR-61).
                        Button { showingRolls = true } label: {
                            HStack {
                                Text("Rolls").orbitFont(.body, weight: .semibold)
                                Spacer()
                                if let balance = rollShop.balance { Text("\(balance)").orbitFont(.headline).monospacedDigit() }
                                Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).foregroundStyle(Orbit.label)
                                    .accessibilityHidden(true)
                            }
                            .foregroundStyle(.white)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .orbitRow()
                        .accessibilityLabel(rollShop.balance.map { "Rolls, \($0) in your balance" } ?? "Rolls")
                        .accessibilityIdentifier("account-rolls")
                    }
                }
                Button("Sign Out") { Task { await hosting.signOut() } }
                    .buttonStyle(OrbitPillStyle(kind: .outline, minHeight: 56, fullWidth: true))
                    .accessibilityIdentifier("sign-out")
                Button("Delete Account") { confirmDelete = true }
                    .buttonStyle(OrbitPillStyle(kind: .outline, minHeight: 56, fullWidth: true))
                    .accessibilityIdentifier("delete-account")
                if hosting.busy { ProgressView().frame(maxWidth: .infinity) }
                if let problem = hosting.problem { OrbitNote(.error, problem, identifier: "account-problem") }
            }
        }
        .disabled(hosting.busy)
        .sheet(isPresented: $showingRolls) { RollsSheet() }
        .orbitConfirmation(isPresented: $confirmDelete, symbol: "person.crop.circle.badge.xmark", title: "Delete Account?",
                           message: hosting.blockReference == nil ? Self.deleteMessage : Self.blockedDeleteMessage,
                           confirm: "Delete Account", identifier: "confirm-delete-account") {
            Task { await hosting.deleteAccount() }
        }
    }
}
