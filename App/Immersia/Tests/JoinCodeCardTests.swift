import StoreKit
import XCTest
@testable import Immersia

/// The Host's sentence under a Group Film's QR code. Apple shows the App Clip card for a scan or a link only once a
/// version is released on the App Store, so a TestFlight beta must not tell the Host that guests need nothing installed
/// (the operator's choice of the TestFlight link for the beta's join page).
@MainActor
final class JoinCodeCardTests: XCTestCase {
    func testOnlyAnAppStoreInstallPromisesGuestsNothingToInstall() {
        XCTAssertEqual(
            JoinCodeCard.howGuestsJoin(.production),
            "Guests join by scanning the code or opening the link on an iPhone, with nothing to install. It stays the same for the event's whole life.")
        let beta = "Guests join by scanning the code or opening the link on an iPhone. It stays the same for the event's whole life."
        XCTAssertEqual(JoinCodeCard.howGuestsJoin(.sandbox), beta, "TestFlight and an Xcode install")
        XCTAssertEqual(JoinCodeCard.howGuestsJoin(.xcode), beta, "An install under a StoreKit configuration file")
        XCTAssertEqual(JoinCodeCard.howGuestsJoin(nil), beta, "An install StoreKit could not place")
    }
}
