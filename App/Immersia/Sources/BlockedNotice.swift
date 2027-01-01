import SwiftUI

/// What a person support blocked from every Group Film sees (V2-FR-58), wherever they would have hosted, joined or opened
/// an event: what they can no longer do, what stays, and the block number support finds them by.
struct BlockedNotice: View {
    let reference: String
    let supportAddress: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("You are blocked from Group Films").orbitFont(.headline).accessibilityAddTraits(.isHeader)
            Text("You cannot host or join one, take pictures in one or open its album. Pictures you already took stay. Your personal Films work as before.")
                .orbitFont(.body).foregroundStyle(Orbit.body)
            Text(supportAddress.map { "If you think this is a mistake, write to \($0) with your block number." }
                ?? "If you think this is a mistake, write to Immersia's support with your block number.")
                .orbitFont(.body).foregroundStyle(Orbit.body)
            VStack(alignment: .leading, spacing: 2) {
                OrbitSectionLabel("Block number")
                Text(reference).orbitFont(.title).monospacedDigit().textSelection(.enabled)
                    .accessibilityLabel("Block number \(spokenReference)")
                    .accessibilityIdentifier("block-number")
            }
        }
        .foregroundStyle(.white)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(Orbit.surface, in: RoundedRectangle(cornerRadius: 24))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("blocked-notice")
    }

    /// One character at a time, as a code is read out over the phone.
    private var spokenReference: String { reference.filter { $0 != "-" }.map(String.init).joined(separator: " ") }
}
