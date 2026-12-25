import CryptoKit
import Foundation
import ImmersiaServer
import XCTest

final class ServerConfigurationTests: XCTestCase {
    /// A made-up publishable key in Clerk's shape: `pk_test_` and the base64 of `clerk.immersia.invalid$`.
    static let key = "pk_test_Y2xlcmsuaW1tZXJzZS5pbnZhbGlkJA"

    private func configuration(key: String) -> ServerConfiguration? {
        ServerConfiguration(infoDictionary: ["ImmersiaConvexURL": "https://a.convex.cloud", "ImmersiaClerkPublishableKey": key])
    }

    func testAbsentOrMalformedConfigurationMeansNoServer() {
        XCTAssertNil(ServerConfiguration(infoDictionary: [:]))
        XCTAssertNil(ServerConfiguration(infoDictionary: ["ImmersiaConvexURL": "", "ImmersiaClerkPublishableKey": ""]))
        XCTAssertNil(ServerConfiguration(infoDictionary: ["ImmersiaConvexURL": "https://a.convex.cloud", "ImmersiaClerkPublishableKey": ""]))
        XCTAssertNil(ServerConfiguration(infoDictionary: ["ImmersiaConvexURL": "https://a.convex.cloud", "ImmersiaClerkPublishableKey": "secret"]))
        XCTAssertNil(ServerConfiguration(infoDictionary: ["ImmersiaConvexURL": "http://a.convex.cloud", "ImmersiaClerkPublishableKey": Self.key]))
        // An unexpanded build setting, as a build without the local configuration file leaves it.
        XCTAssertNil(ServerConfiguration(infoDictionary: ["ImmersiaConvexURL": "$(IMMERSIA_CONVEX_URL)", "ImmersiaClerkPublishableKey": "$(IMMERSIA_CLERK_PUBLISHABLE_KEY)"]))
    }

    func testAnHTTPSDeploymentOrALocalBackendIsAccepted() {
        let cloud = configuration(key: Self.key)
        XCTAssertEqual(cloud?.convexURL.absoluteString, "https://a.convex.cloud")
        XCTAssertNotNil(ServerConfiguration(infoDictionary: ["ImmersiaConvexURL": "http://127.0.0.1:3210", "ImmersiaClerkPublishableKey": Self.key]))
    }

    /// Clerk decodes the key after `pk_test_` or `pk_live_` from base64 to a host with a `.` followed by one `$`, and stops
    /// a Debug build with an assertion on a key it cannot decode (clerk-ios 1.7.3, `ConfigurationManager`).
    func testAPublishableKeyClerkCanDecodeIsAccepted() {
        XCTAssertEqual(configuration(key: Self.key)?.clerkPublishableKey, Self.key)
        // Padded base64, a live key, and the newline a configuration file can leave, which Clerk trims too.
        XCTAssertNotNil(configuration(key: "pk_test_Y2xlcmsuaW1tZXJzZS5pbnZhbGlkJA=="))
        XCTAssertNotNil(configuration(key: "pk_live_Y2xlcmsuaW1tZXJzZS5pbnZhbGlkJA"))
        XCTAssertEqual(configuration(key: " \(Self.key)\n")?.clerkPublishableKey, Self.key)
    }

    func testAPublishableKeyClerkCannotDecodeMeansNoServer() {
        let keys = [
            "pk_test_xxx", // not base64 of a host
            "pk_test_REPLACE_ME", // the example configuration file's placeholder
            "pk_test_bG9jYWxob3N0JA", // localhost$: a host with no "."
            "pk_test_Y2xlcmsuaW1tZXJzZS5pbnZhbGlk", // clerk.immersia.invalid: no "$" after the host
            "pk_test_Y2xlcmsuaW1tZXJzZS5pbnZhbGlkJCQ", // clerk.immersia.invalid$$: more than one "$"
            "pk_test_Y2xlcmsuaW1tZXJzZS5pbnZhbGlkL3BhdGgk", // clerk.immersia.invalid/path$: more than a host
            "pk_test_Y2xlcmsuaW1tZXJzZS5pbnZhbGlkJA!!", // not base64
            "pk_test_", // nothing to decode
            "pk_other_Y2xlcmsuaW1tZXJzZS5pbnZhbGlkJA", // neither a test nor a live key
        ]
        for key in keys { XCTAssertNil(configuration(key: key), key) }
    }
}

final class ConvexHTTPClientTests: XCTestCase {
    private let deployment = URL(string: "https://example.convex.cloud")!

    func testACallPostsThePathAndArgumentsWithTheSessionToken() async throws {
        let session = StubNetwork.session { _ in success(["state": "signedOut"]) }
        let client = ConvexHTTPClient(deploymentURL: deployment, session: session) { "session-token" }
        let reply = try await client.call(.query, "accounts:me", ["a": 1])
        XCTAssertEqual(reply["state"]?.string, "signedOut")
        let request = try XCTUnwrap(StubNetwork.recorded.first)
        XCTAssertEqual(request.method, "POST")
        XCTAssertEqual(request.url.absoluteString, "https://example.convex.cloud/api/query")
        XCTAssertEqual(request.headers["Authorization"], "Bearer session-token")
        let call = try XCTUnwrap(convexCall(request))
        XCTAssertEqual(call.path, "accounts:me")
        XCTAssertEqual(call.args["a"] as? Int, 1)
    }

    func testNoTokenMeansNoAuthorizationHeader() async throws {
        let session = StubNetwork.session { _ in success(NSNull()) }
        let client = ConvexHTTPClient(deploymentURL: deployment, session: session) { nil }
        _ = try await client.call(.mutation, "x:y", [:])
        XCTAssertNil(StubNetwork.recorded.first?.headers["Authorization"])
    }

    func testRefusalsCarryTheServersCode() async {
        let session = StubNetwork.session { _ in refusal("sealed") }
        let client = ConvexHTTPClient(deploymentURL: deployment, session: session) { nil }
        await assertThrows(.refused(.sealed)) { _ = try await client.call(.action, "reads:album", [:]) }
    }

    func testARejectedSessionTokenIsUnauthenticated() async {
        let session = StubNetwork.session { _ in (401, Data("Could not verify OIDC token claim".utf8)) }
        let client = ConvexHTTPClient(deploymentURL: deployment, session: session) { "expired" }
        await assertThrows(.refused(.unauthenticated)) { _ = try await client.call(.query, "accounts:me", [:]) }
    }

    func testNoNetworkIsUnreachableAndChangesNothing() async {
        let session = StubNetwork.session { _ in (0, Data()) }
        let client = ConvexHTTPClient(deploymentURL: deployment, session: session) { nil }
        await assertThrows(.unreachable) { _ = try await client.call(.query, "accounts:me", [:]) }
    }

    func testAServerErrorIsUnreachableAndAnUnknownErrorFails() async {
        var session = StubNetwork.session { _ in (503, Data()) }
        var client = ConvexHTTPClient(deploymentURL: deployment, session: session) { nil }
        await assertThrows(.unreachable) { _ = try await client.call(.query, "accounts:me", [:]) }
        // A function that failed: 200 from the local backend, and 560 as Convex's own clients expect it too. The album reads
        // it as a server from before the pages.
        for status in [200, 560] {
            session = StubNetwork.session { _ in (status, json(["status": "error", "errorMessage": "Server Error"])) }
            client = ConvexHTTPClient(deploymentURL: deployment, session: session) { nil }
            await assertThrows(.failed("Server Error")) { _ = try await client.call(.query, "accounts:me", [:]) }
        }
    }
}

final class AccountServerTests: XCTestCase {
    private func server(_ handler: @escaping StubNetwork.Handler) -> AccountServer {
        let session = StubNetwork.session(handler: handler)
        return AccountServer(functions: ConvexHTTPClient(deploymentURL: URL(string: "https://e.convex.cloud")!, session: session) { "t" })
    }

    func testStatesAreRead() async throws {
        let signedIn = server { _ in success(["state": "signedIn", "account": ["displayName": "Maya", "ageConfirmedAt": 1_795_000_000_000, "createdAt": 1]]) }
        let first = try await signedIn.state()
        XCTAssertEqual(first, .signedIn(Account(displayName: "Maya", ageConfirmedAt: Date(timeIntervalSince1970: 1_795_000_000))))
        let second = try await server { _ in success(["state": "noAccount"]) }.state()
        XCTAssertEqual(second, .noAccount)
        let third = try await server { _ in success(["state": "accountDeleted"]) }.state()
        XCTAssertEqual(third, .accountDeleted)
    }

    func testCreatingAnAccountSendsOnlyThatAgeWasConfirmedAndHow() async throws {
        try await server { _ in success(["created": true]) }.createAccount(displayName: "Maya", confirmedBy: .birthMonthAndYear)
        let call = try XCTUnwrap(convexCall(try XCTUnwrap(StubNetwork.recorded.first)))
        XCTAssertEqual(call.path, "accounts:createAccount")
        XCTAssertEqual(call.args["ageConfirmed"] as? Bool, true)
        XCTAssertEqual(call.args["ageConfirmation"] as? String, "birthMonthAndYear")
        XCTAssertEqual(Set(call.args.keys), ["displayName", "ageConfirmed", "ageConfirmation"])
    }

    func testAPushTokenIsSentAsLowercaseHex() async throws {
        try await server { _ in success(["registered": true]) }.registerPushToken(Data([0xAB, 0x01, 0xFF]), installationID: "inst", environment: .sandbox)
        let call = try XCTUnwrap(convexCall(try XCTUnwrap(StubNetwork.recorded.first)))
        XCTAssertEqual(call.args["token"] as? String, "ab01ff")
        XCTAssertEqual(call.args["environment"] as? String, "sandbox")
    }

    func testDeleteAccountCallsTheServersDeletion() async throws {
        try await server { _ in success(["deleted": true]) }.deleteAccount()
        XCTAssertEqual(convexCall(try XCTUnwrap(StubNetwork.recorded.first))?.path, "deletion:deleteAccount")
        XCTAssertEqual(StubNetwork.recorded.first?.url.lastPathComponent, "action")
    }
}

final class PictureUploaderTests: XCTestCase {
    private var file: URL!
    private let bytes = Data((0..<300_000).map { UInt8($0 % 251) })
    private let storage = "https://account.r2.cloudflarestorage.com/immersia-pictures/pictures/e/k?X-Amz-Expires=300"

    override func setUpWithError() throws {
        file = FileManager.default.temporaryDirectory.appending(path: "picture-\(UUID().uuidString).jpg")
        try bytes.write(to: file)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: file)
    }

    private var sha256: String { Data(SHA256.hash(data: bytes)).base64EncodedString() }

    private func uploader(_ handler: @escaping StubNetwork.Handler) -> PictureUploader {
        let session = StubNetwork.session(handler: handler)
        return PictureUploader(functions: ConvexHTTPClient(deploymentURL: URL(string: "https://e.convex.cloud")!, session: session) { "t" },
                               session: session)
    }

    private func address() -> (status: Int, body: Data) {
        success(["status": "upload", "url": storage, "method": "PUT",
                 "headers": ["Content-Type": "image/jpeg", "x-amz-checksum-sha256": sha256], "expiresAt": 1])
    }

    private var picture: PictureToSend {
        PictureToSend(eventID: "event1", exposureNumber: 3, captureTime: Date(timeIntervalSince1970: 1_795_000_000.5), fileURL: file)
    }

    func testTheFingerprintIsTheSizeAndBase64SHA256() throws {
        let fingerprint = try PictureUploader.fingerprint(of: file)
        XCTAssertEqual(fingerprint.size, bytes.count)
        XCTAssertEqual(fingerprint.sha256, sha256)
    }

    func testAPictureIsAddressedSentWithTheSignedHeadersAndConfirmed() async throws {
        let address = address()
        let outcome = try await uploader { request in
            switch convexCall(request)?.path {
            case "pictures:requestUpload": return address
            case "pictures:confirmUpload": return success(["status": "stored"])
            default: return (200, Data())
            }
        }.send(picture)
        XCTAssertEqual(outcome, .stored)
        let recorded = StubNetwork.recorded
        XCTAssertEqual(recorded.count, 3)
        let request = try XCTUnwrap(convexCall(recorded[0]))
        XCTAssertEqual(request.args["size"] as? Int, bytes.count)
        XCTAssertEqual(request.args["sha256"] as? String, sha256)
        XCTAssertEqual(request.args["captureTime"] as? Double, 1_795_000_000_500)
        XCTAssertEqual(request.args["exposureNumber"] as? Int, 3)
        XCTAssertNil(request.args["guestToken"])
        XCTAssertEqual(recorded[1].method, "PUT")
        XCTAssertEqual(recorded[1].url.absoluteString, storage)
        XCTAssertEqual(recorded[1].headers["Content-Type"], "image/jpeg")
        XCTAssertEqual(recorded[1].headers["x-amz-checksum-sha256"], sha256)
        XCTAssertEqual(recorded[1].body, bytes)
        XCTAssertEqual(convexCall(recorded[2])?.path, "pictures:confirmUpload")
    }

    func testAPictureTheServerAlreadyHasIsNotSentAgain() async throws {
        let outcome = try await uploader { _ in success(["status": "stored"]) }.send(picture)
        XCTAssertEqual(outcome, .stored)
        XCTAssertEqual(StubNetwork.recorded.count, 1)
    }

    func testAnAddressStorageTurnsAwayIsReplacedWithAFreshOne() async throws {
        let address = address()
        let puts = Counter()
        let outcome = try await uploader { request in
            if request.method == "PUT" { return puts.next() == 1 ? (403, Data()) : (200, Data()) }
            return convexCall(request)?.path == "pictures:requestUpload" ? address : success(["status": "stored"])
        }.send(picture)
        XCTAssertEqual(outcome, .stored)
        XCTAssertEqual(StubNetwork.recorded.compactMap { convexCall($0)?.path }, ["pictures:requestUpload", "pictures:requestUpload", "pictures:confirmUpload"])
    }

    func testAMismatchSendsThePictureAgain() async throws {
        let address = address()
        let confirmations = Counter()
        let outcome = try await uploader { request in
            if request.method == "PUT" { return (200, Data()) }
            if convexCall(request)?.path == "pictures:requestUpload" { return address }
            return success(["status": confirmations.next() == 1 ? "mismatch" : "stored"])
        }.send(picture)
        XCTAssertEqual(outcome, .stored)
        XCTAssertEqual(StubNetwork.recorded.filter { $0.method == "PUT" }.count, 2)
    }

    func testAPictureNeverConfirmedStaysOnThePhone() async {
        let address = address()
        let uploader = uploader { request in
            if request.method == "PUT" { return (200, Data()) }
            return convexCall(request)?.path == "pictures:requestUpload" ? address : success(["status": "missing"])
        }
        do {
            _ = try await uploader.send(picture)
            XCTFail("expected the send to fail")
        } catch {
            XCTAssertEqual(error, .notConfirmed)
        }
    }

    func testARemovedPictureOrALateOneIsRefusedForGood() async throws {
        for code in ["pictureRemoved", "afterEndTime", "eventGone", "notAMember"] {
            let outcome = try await uploader { _ in refusal(code) }.send(picture)
            guard case .refused = outcome else { return XCTFail("\(code) should be refused for good") }
        }
    }

    func testLosingTheNetworkKeepsThePictureForLater() async {
        do {
            _ = try await uploader { _ in (0, Data()) }.send(picture)
            XCTFail("expected the send to fail")
        } catch {
            XCTAssertEqual(error, .server(.unreachable))
        }
    }

    func testAGuestSendsWithTheirToken() async throws {
        let guest = PictureToSend(eventID: "e", exposureNumber: 1, captureTime: .now, fileURL: file, guestToken: "guest-token")
        _ = try await uploader { _ in success(["status": "stored"]) }.send(guest)
        XCTAssertEqual(convexCall(try XCTUnwrap(StubNetwork.recorded.first))?.args["guestToken"] as? String, "guest-token")
    }
}

final class AgeGateTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    func testSixteenCountsFromTheMonthAfterTheSixteenthBirthdayMonth() {
        let today = date(2026, 11, 23)
        XCTAssertTrue(AgeGate.isOldEnough(birthYear: 2010, birthMonth: 10, on: today, calendar: calendar), "Just 16")
        XCTAssertFalse(AgeGate.isOldEnough(birthYear: 2010, birthMonth: 11, on: today, calendar: calendar), "The birthday month")
        XCTAssertFalse(AgeGate.isOldEnough(birthYear: 2010, birthMonth: 12, on: today, calendar: calendar), "15")
        XCTAssertFalse(AgeGate.isOldEnough(birthYear: 2011, birthMonth: 1, on: today, calendar: calendar), "15")
        XCTAssertFalse(AgeGate.isOldEnough(birthYear: 2013, birthMonth: 1, on: today, calendar: calendar), "13 is no longer enough")
        XCTAssertFalse(AgeGate.isOldEnough(birthYear: 2026, birthMonth: 12, on: today, calendar: calendar), "Not yet born")
        XCTAssertTrue(AgeGate.isOldEnough(birthYear: 1970, birthMonth: 6, on: today, calendar: calendar))
    }

    func testTheLastDayOfTheBirthdayMonthIsFifteenAndTheNextDaySixteen() {
        for (year, month, lastDay, nextYear, nextMonth) in [(2026, 11, 30, 2026, 12), (2026, 12, 31, 2027, 1), (2028, 2, 29, 2028, 3)] {
            XCTAssertFalse(AgeGate.isOldEnough(birthYear: year - 16, birthMonth: month, on: date(year, month, lastDay), calendar: calendar))
            XCTAssertTrue(AgeGate.isOldEnough(birthYear: year - 16, birthMonth: month, on: date(nextYear, nextMonth, 1), calendar: calendar))
        }
    }

    func testSixteenYearsAreGregorianWhateverTheIPhonesCalendar() {
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = calendar.timeZone
        XCTAssertTrue(AgeGate.isOldEnough(birthYear: 2553, birthMonth: 10, on: date(2026, 11, 23), calendar: buddhist))
        XCTAssertFalse(AgeGate.isOldEnough(birthYear: 2553, birthMonth: 11, on: date(2026, 11, 23), calendar: buddhist))
        // Sixteen lunar years are about fifteen and a half Gregorian ones.
        var islamic = Calendar(identifier: .islamicUmmAlQura)
        islamic.timeZone = calendar.timeZone
        let today = date(2026, 11, 23)
        let now = islamic.dateComponents([.year, .month], from: today)
        XCTAssertFalse(AgeGate.isOldEnough(birthYear: now.year! - 16, birthMonth: 1, on: today, calendar: islamic))
        XCTAssertTrue(AgeGate.isOldEnough(birthYear: now.year! - 17, birthMonth: 1, on: today, calendar: islamic))
    }

    func testApplesAgeRangeNeedsALowerBoundOfSixteen() {
        XCTAssertEqual(AgeGate.minimumAge, 16)
        for young in [nil, 0, 13, 15] as [Int?] { XCTAssertFalse(AgeGate.isOldEnough(sharedLowerBound: young)) }
        for old in [16, 17, 18] { XCTAssertTrue(AgeGate.isOldEnough(sharedLowerBound: old)) }
    }

    func testAMonthOutsideTheYearIsRefused() {
        XCTAssertFalse(AgeGate.isOldEnough(birthYear: 1990, birthMonth: 0, calendar: calendar))
        XCTAssertFalse(AgeGate.isOldEnough(birthYear: 1990, birthMonth: 13, calendar: calendar))
    }

    func testTheYearsOfferedRunBackFromThisYear() {
        let years = AgeGate.selectableYears(on: date(2026, 11, 23), calendar: calendar)
        XCTAssertEqual(years.first, 2026)
        XCTAssertEqual(years.last, 1906)
    }
}

final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func next() -> Int { lock.lock(); defer { lock.unlock() }; value += 1; return value }
}

func assertThrows(_ expected: ServerError, file: StaticString = #filePath, line: UInt = #line,
                  _ body: () async throws -> Void) async {
    do {
        try await body()
        XCTFail("expected \(expected)", file: file, line: line)
    } catch let error as ServerError {
        XCTAssertEqual(error, expected, file: file, line: line)
    } catch {
        XCTFail("unexpected \(error)", file: file, line: line)
    }
}
