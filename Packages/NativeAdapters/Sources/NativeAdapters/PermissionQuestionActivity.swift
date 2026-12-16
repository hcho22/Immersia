import Foundation
import Synchronization

/// The app's activity around one iOS permission question, read from the app's resign-active and become-active
/// notifications. iOS 26 makes the app resign active while the question shows and become active again after the answer.
/// iOS 27 keeps the app active while it shows and sends the pair about 0.4 s after the answer instead (measured on the
/// iOS 27.2 simulator, `Evidence/NativeApp/permission-question-activity-093.md`), so whatever the app starts on the
/// answer, such as the camera, is paused by the question's own deactivation. The question has settled once the app has
/// resigned active and become active again since it was asked, whichever of the two orders iOS uses.
final class PermissionQuestionActivity: Sendable {
    /// How long after the answer `settled()` waits for the pair before going on without it, for an iOS that sends neither:
    /// more than four times the 0.42 s measured on the iOS 27.2 simulator and the 0.3 to 0.44 s others report on iOS 27.
    static let longestWait = Duration.seconds(2)

    private struct State {
        var resigned = false
        var settled = false
        /// The wait ran out before the pair came.
        var waitEnded = false
        var waiter: CheckedContinuation<Void, Never>?
    }

    private let state = Mutex(State())
    private let center: NotificationCenter
    private let observers: Mutex<[any NSObjectProtocol]>

    /// Starts watching before the question is asked, so a resign that comes while it shows is seen.
    init(center: NotificationCenter = .default, resignActive: Notification.Name, becomeActive: Notification.Name) {
        self.center = center
        observers = Mutex([])
        // A nil queue runs each block on the posting thread, so the state changes in the order the app's activity did.
        let resign = center.addObserver(forName: resignActive, object: nil, queue: nil) { [weak self] _ in
            self?.state.withLock { $0.resigned = true }
        }
        let active = center.addObserver(forName: becomeActive, object: nil, queue: nil) { [weak self] _ in
            self?.becameActive()
        }
        observers.withLock { $0 = [resign, active] }
    }

    deinit {
        let center = center
        observers.withLock { $0.forEach(center.removeObserver) }
    }

    /// Whether the app has resigned active and become active again since this watch began.
    var hasSettled: Bool { state.withLock { $0.settled } }

    /// Whether `settled()` is waiting for the pair, so a test can send it to a wait already under way.
    var isWaiting: Bool { state.withLock { $0.waiter != nil } }

    /// Returns once the question has settled, or `wait` after it is called if the pair has not come by then. Call it once,
    /// after the answer.
    func settled(within wait: Duration = longestWait) async {
        let bound = Task { [weak self] in
            guard (try? await Task.sleep(for: wait)) != nil else { return }
            self?.endWait()
        }
        defer { bound.cancel() }
        await withCheckedContinuation { continuation in
            let waiting = state.withLock { state -> Bool in
                guard !state.settled, !state.waitEnded else { return false }
                state.waiter = continuation
                return true
            }
            if !waiting { continuation.resume() }
        }
    }

    private func becameActive() {
        let waiter = state.withLock { state -> CheckedContinuation<Void, Never>? in
            // A become-active with no resign before it, such as the app's own launch, settles nothing.
            guard state.resigned, !state.settled else { return nil }
            state.settled = true
            defer { state.waiter = nil }
            return state.waiter
        }
        waiter?.resume()
    }

    private func endWait() {
        let waiter = state.withLock { state -> CheckedContinuation<Void, Never>? in
            state.waitEnded = true
            defer { state.waiter = nil }
            return state.waiter
        }
        waiter?.resume()
    }
}
