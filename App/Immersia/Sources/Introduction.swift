import FilmDomain
import Foundation
import SwiftUI

extension EnvironmentValues {
    /// The introduction, where the app has one; nil in the populated Journal harness, whose Settings has no way back to it.
    @Entry var introduction: Introduction? = nil
}

/// Whether the introduction shows (PRD 2.1 FR-02): once, on a first launch with no Films, and again from Settings.
/// It holds no Film, reads no Trial and asks for no permission.
@MainActor @Observable
final class Introduction {
    static let seenKey = "ImmersiaIntroductionSeen"

    private(set) var isShowing = false
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    /// Decides once the Journal has opened, before it draws. `hasFilms` is nil where the Films could not be read, which
    /// shows nothing and leaves the decision to the next launch. The first decision is the last one: a first launch that
    /// stops halfway through the introduction, has Films already or came from a join link never shows it later.
    func launched(hasFilms: Bool?, joining: Bool) {
        guard let hasFilms, !defaults.bool(forKey: Self.seenKey) else { return }
        defaults.set(true, forKey: Self.seenKey)
        isShowing = !hasFilms && !joining
    }

    func showAgain() { isShowing = true }
    func leave() { isShowing = false }
}

/// One look the introduction's print is shown in: a Camera, on one of its Film Stocks where it has a choice.
struct IntroductionLook: Identifiable, Hashable {
    /// Its picture's id in the Media Catalog.
    let id: String
    let camera: CameraID
    let name: String
    let description: String
    /// Its name under its picture in the strip, one or two lines.
    let caption: String

    /// The 6×6 comes first, since it is the Camera the practice picture is taken with.
    static let all = [
        IntroductionLook(id: "introduction-6x6-color", camera: .mediumFormat6x6, name: "6×6 in color",
                         description: "Natural, warm color, very fine grain and gentle contrast", caption: "6×6\nColor"),
        IntroductionLook(id: "introduction-6x6-black-and-white", camera: .mediumFormat6x6, name: "6×6 in black and white",
                         description: "High contrast and distinct grain", caption: "6×6\nB&W"),
        IntroductionLook(id: "introduction-disposable", camera: .disposable1990s, name: "Disposable",
                         description: "Warm, saturated color, heavy grain and soft edges", caption: "Disposable"),
        IntroductionLook(id: "introduction-instant", camera: .instant1970s, name: "Instant",
                         description: "Warm, faded color, soft contrast and soft detail", caption: "Instant"),
        IntroductionLook(id: "introduction-super-8", camera: .super8HomeMovie, name: "Super 8",
                         description: "Muted color, a warm glow, flicker, dust and hair", caption: "Super 8"),
        IntroductionLook(id: "introduction-16mm-color", camera: .cinema16mm, name: "16mm in color",
                         description: "Visible grain, a red highlight glow and soft dark edges", caption: "16mm\nColor"),
        IntroductionLook(id: "introduction-16mm-black-and-white", camera: .cinema16mm, name: "16mm in black and white",
                         description: "Visible grain, a neutral highlight glow and soft dark edges", caption: "16mm\nB&W"),
    ]
    static let scene = "introduction-scene"
}
