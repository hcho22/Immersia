import UIKit
import XCTest

/// The scene the hosted tests put their windows in.
///
/// XCTest starts running tests as soon as its runner is ready, and the simulator's SpringBoard hands the app its
/// scene on its own time: usually half a second before the first test, but on CI run 39098085159 five seconds after
/// it, because SpringBoard answered the app's FrontBoard handshake seven seconds late
/// (Evidence/NativeApp/main-ci-flakes-071.md). A test that needs a window waits here for the scene to connect,
/// never reads `connectedScenes` once at its first line.
@MainActor
func hostWindowScene() async throws -> UIWindowScene {
    let timeout: Duration = .seconds(60)
    func connected() -> UIWindowScene? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    }
    if let scene = connected() { return scene }
    let clock = ContinuousClock()
    let start = clock.now
    let deadline = start.advanced(by: timeout)
    while true {
        // The main run loop has to turn for the scene to connect, so wait for it here instead of holding the thread.
        try await Task.sleep(for: .milliseconds(20))
        if let scene = connected() {
            // In the test's output, so a result bundle shows which tests had to wait and for how long.
            print("hostWindowScene: the scene connected \(start.duration(to: clock.now)) after the test asked for it")
            return scene
        }
        guard clock.now < deadline else { throw HostWindowSceneError(waited: timeout) }
    }
}

struct HostWindowSceneError: Error, CustomStringConvertible {
    let waited: Duration

    var description: String {
        "No window scene connected to the hosting app within \(waited): the app never received its scene from SpringBoard."
    }
}

/// Waits until a hosted screen has finished changing: `ready` holds and `reading`, where the screen put its parts, is the
/// same on `stillFrames` drawn frames in a row.
///
/// Frames are counted instead of seconds, so a busy simulator that draws late is waited for and a quick one is not
/// (Evidence/NativeApp/hosted-screen-waits-116.md). SwiftUI answers a change on the next frame, and a layout that reads
/// its own geometry takes a frame or two more, so a screen that is still for `stillFrames` has nothing left to do.
@MainActor
func waitUntilStill<Reading: Equatable>(
    _ screen: String, ready: () -> Bool = { true }, reading: () -> Reading
) async throws {
    let limit: Duration = .seconds(30)
    let frames = DrawnFrames()
    defer { frames.stop() }
    let deadline = ContinuousClock.now + limit
    var last: Reading?
    var still = 0
    while still < stillFrames {
        await frames.next()
        guard ContinuousClock.now < deadline else { throw ScreenNeverStillError(screen: screen, waited: limit, ready: ready()) }
        let now = reading()
        still = ready() && now == last ? still + 1 : 0
        last = now
    }
}

private let stillFrames = 6

struct ScreenNeverStillError: Error, CustomStringConvertible {
    let screen: String
    let waited: Duration
    let ready: Bool

    var description: String { "\(screen) \(ready ? "kept changing" : "never showed what the test waits for") for \(waited)." }
}

/// The frames the simulator draws, one at a time.
@MainActor
private final class DrawnFrames: NSObject {
    private var link: CADisplayLink?
    private var waiting: CheckedContinuation<Void, Never>?

    override init() {
        super.init()
        let link = CADisplayLink(target: self, selector: #selector(drew))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func next() async { await withCheckedContinuation { waiting = $0 } }

    /// The link keeps its target alive until it is invalidated.
    func stop() { link?.invalidate() }

    @objc private func drew() {
        waiting?.resume()
        waiting = nil
    }
}

/// Holds a StoreKit test class until its simulator has been up for eleven minutes, called from the class's `setUp`,
/// which no test's time allowance counts.
///
/// In a new simulator's first minutes trustd installs the trust data it has just downloaded, and on CI it answered no
/// trust check until about ten minutes after the boot, while StoreKit's test server cannot sign a purchase without one
/// (Evidence/NativeApp/main-ci-flakes-066.md). Validation boots that simulator before the app's builds, so this waits
/// only when the builds and the tests before it were quick.
func waitForANewSimulatorsTrustData() {
    guard let booted = simulatorBootDate() else { return }
    let settled = booted.addingTimeInterval(11 * 60)
    guard settled > .now else { return }
    print("waitForANewSimulatorsTrustData: \(Int(settled.timeIntervalSinceNow)) s until this simulator has been up 11 minutes")
    RunLoop.current.run(until: settled)
}

/// When this simulator booted: the start of its launchd, `launchd_sim`, which is above every process in it.
func simulatorBootDate() -> Date? {
    var process = getppid()
    while process > 1 {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, process]
        guard sysctl(&name, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
        let command = withUnsafeBytes(of: info.kp_proc.p_comm) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        if command == "launchd_sim" {
            let start = info.kp_proc.p_starttime
            return Date(timeIntervalSince1970: Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000)
        }
        process = info.kp_eproc.e_ppid
    }
    return nil
}

final class HostedWaitsTests: XCTestCase {
    /// The shooting screen's tests measure a screen after drawing its picture, which lays it out, so on a quick simulator
    /// they pass even when the wait before it returns at once.
    @MainActor
    func testTheWaitLastsUntilNothingChangesAnyMore() async throws {
        var place = 0
        try await waitUntilStill("A place that changes on 20 frames", reading: {
            place = min(place + 1, 20)
            return place
        })
        XCTAssertEqual(place, 20)
    }

    /// `waitForANewSimulatorsTrustData` holds nothing where the boot cannot be read, so that would pass unseen.
    func testTheTrustDataWaitCanReadWhenThisSimulatorBooted() throws {
        let booted = try XCTUnwrap(simulatorBootDate(), "No launchd_sim is above this process")
        XCTAssertLessThan(booted, .now)
    }
}
