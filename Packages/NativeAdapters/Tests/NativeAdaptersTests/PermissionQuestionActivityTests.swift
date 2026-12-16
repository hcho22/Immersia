@testable import NativeAdapters
import XCTest

/// On the iOS 27.2 simulator, allowing the microphone at a new Super 8 or 16mm Film's first shooting-screen open left
/// "Camera paused" and Resume Camera: iOS sent the app's resign-active and become-active pair about 0.42 s after the
/// answer instead of while the question showed, and the pair paused the camera the answer had led on to
/// (`Evidence/NativeApp/permission-question-activity-093.md`). Each order below is one read there, on a private
/// notification center under UIKit's own notification names.
final class PermissionQuestionActivityTests: XCTestCase {
    private let resignActive = Notification.Name("UIApplicationWillResignActiveNotification")
    private let becomeActive = Notification.Name("UIApplicationDidBecomeActiveNotification")

    /// iOS 27, as on the iOS 27.2 simulator: the app stays active while the question shows, and the pair comes after the
    /// answer.
    func testAnAnswerWhileTheAppStayedActiveWaitsForThePairThatFollowsIt() async {
        let center = NotificationCenter()
        let activity = PermissionQuestionActivity(center: center, resignActive: resignActive, becomeActive: becomeActive)
        // The answer comes with nothing posted, and the wait starts.
        XCTAssertFalse(activity.hasSettled, "Nothing has settled the question at the answer")
        let started = ContinuousClock.now
        let wait = await startWaiting(activity)
        center.post(name: resignActive, object: nil)
        XCTAssertFalse(activity.hasSettled, "The app resigning active after the answer does not settle the question")
        XCTAssertTrue(activity.isWaiting, "The wait ended while the app was inactive")
        center.post(name: becomeActive, object: nil)
        XCTAssertTrue(activity.hasSettled, "The app becoming active again settles the question")
        await wait.value
        XCTAssertLessThan(ContinuousClock.now - started, Self.bound, "The pair, not the bound, ended the wait")
    }

    /// iOS 26: the app resigns active while the question shows and becomes active again after the answer.
    func testAnAnswerWhileTheAppWasInactiveWaitsForTheAppToBeActiveAgain() async {
        let center = NotificationCenter()
        let activity = PermissionQuestionActivity(center: center, resignActive: resignActive, becomeActive: becomeActive)
        center.post(name: resignActive, object: nil)
        XCTAssertFalse(activity.hasSettled, "The app resigning active while the question shows does not settle it")
        let started = ContinuousClock.now
        let wait = await startWaiting(activity)
        center.post(name: becomeActive, object: nil)
        XCTAssertTrue(activity.hasSettled, "The app becoming active after the answer settles the question")
        await wait.value
        XCTAssertLessThan(ContinuousClock.now - started, Self.bound,
                          "The app becoming active, not the bound, ended the wait")
    }

    /// An iOS that sends no pair at all still lets the answer through once the wait runs out.
    func testWithNoPairTheWaitEndsAtItsBound() async {
        let center = NotificationCenter()
        let activity = PermissionQuestionActivity(center: center, resignActive: resignActive, becomeActive: becomeActive)
        let wait = Duration.milliseconds(300)
        let waited = await ContinuousClock().measure { await activity.settled(within: wait) }
        XCTAssertGreaterThanOrEqual(waited, wait, "The wait ended before its bound with nothing posted")
        XCTAssertFalse(activity.hasSettled, "Running out of time is not the pair")
    }

    /// Long enough that a wait the pair ends is far inside it.
    private static let bound = Duration.seconds(60)

    /// Starts `settled()` and returns once it is waiting, failing if it is not waiting within 5 s, as when it returned at
    /// once. The task only calls `settled()`: Xcode 26.5's compiler could not check one that also captured a local
    /// `Mutex`, or one that read `Self` and timed the wait inside it.
    private func startWaiting(_ activity: PermissionQuestionActivity) async -> Task<Void, Never> {
        let bound = Self.bound
        let wait = Task { await activity.settled(within: bound) }
        let giveUp = ContinuousClock.now + .seconds(5)
        while !activity.isWaiting, ContinuousClock.now < giveUp { await Task.yield() }
        XCTAssertTrue(activity.isWaiting, "The wait returned before anything settled the question")
        return wait
    }
}
