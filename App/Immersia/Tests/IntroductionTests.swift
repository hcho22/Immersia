import FilmDomain
import MediaCatalog
import XCTest
@testable import Immersia

/// When the introduction shows, and the pictures it is made of (the captain's choice of 2026-12-13; PRD 2.1 FR-02).
@MainActor
final class IntroductionTests: XCTestCase {
    private func freshDefaults() -> UserDefaults {
        let name = "IntroductionTests-\(UUID())"
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: name) }
        return UserDefaults(suiteName: name)!
    }

    func testItShowsOnAFirstLaunchWithNoFilmsAndNeverOnTheNext() {
        let defaults = freshDefaults()
        let first = Introduction(defaults: defaults)
        XCTAssertFalse(first.isShowing)
        first.launched(hasFilms: false, joining: false)
        XCTAssertTrue(first.isShowing)
        // The app was closed on its first step: nothing was left or finished.
        let second = Introduction(defaults: defaults)
        second.launched(hasFilms: false, joining: false)
        XCTAssertFalse(second.isShowing)
    }

    func testFilmsOrAJoinLinkKeepItAwayForGood() {
        for (hasFilms, joining) in [(true, false), (false, true)] {
            let defaults = freshDefaults()
            let first = Introduction(defaults: defaults)
            first.launched(hasFilms: hasFilms, joining: joining)
            XCTAssertFalse(first.isShowing, "Films \(hasFilms), joining \(joining)")
            // Later with no Films, as after the person deletes their only one.
            let second = Introduction(defaults: defaults)
            second.launched(hasFilms: false, joining: false)
            XCTAssertFalse(second.isShowing, "Films \(hasFilms), joining \(joining)")
        }
    }

    func testFilmsThatCannotBeReadLeaveTheDecisionToTheNextLaunch() {
        let defaults = freshDefaults()
        let first = Introduction(defaults: defaults)
        first.launched(hasFilms: nil, joining: false)
        XCTAssertFalse(first.isShowing)
        let second = Introduction(defaults: defaults)
        second.launched(hasFilms: false, joining: false)
        XCTAssertTrue(second.isShowing)
    }

    func testSettingsShowsItAgainUntilItIsLeft() {
        let introduction = Introduction(defaults: freshDefaults())
        introduction.launched(hasFilms: true, joining: false)
        introduction.showAgain()
        XCTAssertTrue(introduction.isShowing)
        introduction.leave()
        XCTAssertFalse(introduction.isShowing)
    }

    /// The app's own manifest: every look has a picture of its own Camera that decodes at its Camera's shape, and no
    /// picture is a Camera sample, which would put a Camera samples button on Load Film.
    func testEveryLookHasItsPictureAndNoneIsACameraSample() throws {
        let resources = try XCTUnwrap(Bundle.main.resourceURL)
        let manifest = try Data(contentsOf: XCTUnwrap(Bundle.main.url(forResource: "MediaCatalog", withExtension: "json")))
        let catalog = try BundleMediaCatalog(rootURL: resources, manifestData: manifest)
        let shapes: [CameraID: CGFloat] = [.disposable1990s: 2 / 3, .instant1970s: 1317 / 1600, .mediumFormat6x6: 1,
                                           .super8HomeMovie: 4 / 3, .cinema16mm: 4 / 3]
        XCTAssertEqual(Set(IntroductionLook.all.map(\.camera)), Set(CameraCatalog.all.map(\.id)))
        for look in IntroductionLook.all {
            XCTAssertTrue(catalog.assets(for: look.camera, purpose: .introduction).contains { $0.id == look.id }, look.name)
            let picture = try XCTUnwrap(DisplayPhoto.image(catalog.resolve(id: look.id).data()), look.name)
            XCTAssertEqual(picture.size.width / picture.size.height, try XCTUnwrap(shapes[look.camera]), accuracy: 0.01, look.name)
        }
        XCTAssertNotNil(DisplayPhoto.image(try catalog.resolve(id: IntroductionLook.scene).data()))
        for camera in CameraCatalog.all { XCTAssertEqual(catalog.assets(for: camera.id, purpose: .cameraSample), []) }
    }
}
