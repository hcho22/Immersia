import SwiftUI

/// The privacy policy and terms of use on the product site (`Web/public`), which the app and the App Clip link to.
/// `Scripts/verify-privacy.py` holds each address to a page of the site.
enum LegalPage: String, CaseIterable {
    case privacy = "https://immersiacamera.app/privacy"
    case terms = "https://immersiacamera.app/terms"

    var url: URL { URL(string: rawValue)! }

    var title: String {
        switch self {
        case .privacy: "Privacy policy"
        case .terms: "Terms of use"
        }
    }
}

/// Both pages in one sentence, on the screens where a person first gives Immersia's server something: a Host signing in
/// and a guest joining. `action` is what they are about to do, such as "joining".
struct LegalAgreement: View {
    let action: String

    var body: some View {
        Text(words).orbitFont(.footnote).foregroundStyle(Orbit.label).tint(.white)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("legal-agreement")
    }

    private var words: AttributedString {
        AttributedString("By \(action), you agree to the ") + link(.terms) + AttributedString(". The ") + link(.privacy)
            + AttributedString(" says what Immersia keeps.")
    }

    private func link(_ page: LegalPage) -> AttributedString {
        var link = AttributedString(page.title.lowercased())
        link.link = page.url
        link.underlineStyle = .single
        return link
    }
}
