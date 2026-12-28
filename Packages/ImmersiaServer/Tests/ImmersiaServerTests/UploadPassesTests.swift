import Foundation
@testable import ImmersiaServer
import Synchronization
import XCTest

/// A sender that keeps every picture on its way until the test says how it ends.
private final class HeldSender: QueuedPictureSending, @unchecked Sendable {
    private struct State {
        var sent: [Int] = []
        var held: [(exposure: Int, end: CheckedContinuation<SendOutcome, any Error>)] = []
    }
    private let state = Mutex(State())

    /// The exposures sent so far, one entry a copy.
    var sent: [Int] { state.withLock { $0.sent } }
    /// The exposures on their way now.
    var onTheirWay: [Int] { state.withLock { $0.held.map(\.exposure).sorted() } }

    func send(_ picture: QueuedPicture, file: URL, view: URL?) async throws -> SendOutcome {
        try await withCheckedThrowingContinuation { end in
            state.withLock {
                $0.sent.append(picture.exposureNumber)
                $0.held.append((picture.exposureNumber, end))
            }
        }
    }

    /// Ends the copy of an exposure that has been on its way longest.
    func end(_ exposure: Int, _ outcome: Result<SendOutcome, PictureUploader.UploadError> = .success(.stored),
             file: StaticString = #filePath, line: UInt = #line) throws {
        let end = state.withLock { state in
            state.held.firstIndex { $0.exposure == exposure }.map { state.held.remove(at: $0).end }
        }
        try XCTUnwrap(end, "Exposure \(exposure) is not on its way; sent \(sent)", file: file, line: line).resume(with: outcome.mapError { $0 })
    }
}

/// A clock the test moves. It counts its readings, so a test knows that a waiting pass has looked at it again.
private final class HandClock: Sendable {
    private let state = Mutex<(now: ContinuousClock.Instant, readings: Int)>((.now, 0))
    func read() -> ContinuousClock.Instant { state.withLock { $0.readings += 1; return $0.now } }
    func advance(_ seconds: Int) { state.withLock { $0.now += .seconds(seconds) } }
    var readings: Int { state.withLock { $0.readings } }
}

/// A pass of the queue: the exposures it reports as stored, once it has ended.
private final class Pass: Sendable {
    private let result = Mutex<[Int]?>(nil)
    var stored: [Int]? { result.withLock { $0 } }
    init(_ queue: UploadQueue, _ sender: HeldSender, each: @escaping @Sendable (UploadResult) async -> Void = { _ in }) {
        Task {
            let stored = await queue.run(using: sender, each: each).compactMap { if case .stored(let picture) = $0 { picture.exposureNumber } else { nil } }
            result.withLock { $0 = stored }
        }
    }
}

/// An app that takes until the test lets it go to deal with what it is told of.
private final class HeldDealing: Sendable {
    private let state = Mutex<(told: [Int], held: [CheckedContinuation<Void, Never>])>(([], []))
    /// The exposures it was told of, one entry each time.
    var told: [Int] { state.withLock { $0.told } }
    func deal(with result: UploadResult) async {
        let picture = switch result { case .stored(let picture), .refused(let picture, _): picture }
        await withCheckedContinuation { go in state.withLock { $0.told.append(picture.exposureNumber); $0.held.append(go) } }
    }
    func letGo() { state.withLock { let held = $0.held; $0.held = []; return held }.forEach { $0.resume() } }
}

/// Passes of the upload queue side by side, as leaving the app begins them (V2-FR-35). Each used to send every picture
/// that waited, so all of them left the phone once more for each time the app was left
/// (Evidence/NativeApp/pictures-sent-once-135.md).
final class UploadPassesTests: XCTestCase {
    private var directory: URL!
    private var queue: UploadQueue!
    private let clock = HandClock()
    private let sender = HeldSender()

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appending(path: "upload-passes-\(UUID().uuidString)")
        queue = try UploadQueue(directory: directory, now: { [clock] in clock.read() })
    }

    override func tearDown() { try? FileManager.default.removeItem(at: directory) }

    private func enqueue(_ exposures: ClosedRange<Int>) async throws {
        for exposure in exposures {
            try await queue.enqueue(eventID: "e", exposureNumber: exposure, captureTime: Date(timeIntervalSince1970: Double(exposure)),
                                    developed: Data("picture \(exposure)".utf8), view: nil)
        }
    }

    private func pass() -> Pass { Pass(queue, sender) }

    private func waitUntil(_ condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
        let deadline = ContinuousClock.now + .seconds(30)
        while !condition() {
            guard ContinuousClock.now < deadline else {
                XCTFail("Sent \(sender.sent), on their way \(sender.onTheirWay)", file: file, line: line)
                throw CancellationError()
            }
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    /// Lets every waiting pass decide again.
    private func passesHaveLookedAgain() async throws {
        let readings = clock.readings
        try await waitUntil { clock.readings > readings + 8 }
    }

    func testPassesSideBySideSendEachPictureOnceAndTwoAtATime() async throws {
        try await enqueue(1...5)
        let running = pass()
        try await waitUntil { sender.onTheirWay == [1] }
        let begunOnLeaving = [pass(), pass(), pass()]
        try await waitUntil { sender.onTheirWay == [1, 2] }
        try await passesHaveLookedAgain()
        XCTAssertEqual(sender.onTheirWay, [1, 2])
        for exposure in 1...5 {
            try await waitUntil { sender.onTheirWay.contains(exposure) }
            XCTAssertLessThanOrEqual(sender.onTheirWay.count, 2)
            try sender.end(exposure)
        }
        let passes = [running] + begunOnLeaving
        try await waitUntil { passes.allSatisfy { $0.stored != nil } }
        XCTAssertEqual(sender.sent, [1, 2, 3, 4, 5])
        XCTAssertEqual(passes.flatMap { $0.stored! }.sorted(), [1, 2, 3, 4, 5], "Each picture is reported by one pass")
        let waiting = await queue.pending()
        XCTAssertEqual(waiting, [])
    }

    /// A pass holds the time iOS gives, so it may not end while a picture it left to another is still on its way.
    func testAPassEndsOnlyOnceWhatAnotherHasOnItsWayHasArrived() async throws {
        try await enqueue(1...2)
        let running = pass()
        try await waitUntil { sender.onTheirWay == [1] }
        let begunOnLeaving = pass()
        try await waitUntil { sender.onTheirWay == [1, 2] }
        try sender.end(2)
        try await waitUntil { sender.onTheirWay == [1] }
        try await passesHaveLookedAgain()
        XCTAssertNil(begunOnLeaving.stored)
        try sender.end(1)
        try await waitUntil { running.stored == [1] && begunOnLeaving.stored == [2] }
    }

    /// A picture queued after the running pass has read the queue goes at once in the pass begun on leaving, and so in the
    /// time iOS gives. The running pass ends without it.
    func testAPictureQueuedWhileAPassRunsGoesInThePassBegunOnLeaving() async throws {
        try await enqueue(1...1)
        let running = pass()
        try await waitUntil { sender.onTheirWay == [1] }
        try await enqueue(2...3)
        let begunOnLeaving = pass()
        try await waitUntil { sender.onTheirWay == [1, 2] }
        try sender.end(1)
        try await waitUntil { running.stored == [1] }
        for exposure in 2...3 {
            try await waitUntil { sender.onTheirWay == [exposure] }
            try sender.end(exposure)
        }
        try await waitUntil { begunOnLeaving.stored == [2, 3] }
    }

    /// A connection that hung as the app was left held up every picture behind it, and its own, until the app was next
    /// opened. The pass begun on leaving sends the others at once and then the one that hangs, 15 seconds after it left.
    func testAPictureWhoseConnectionHangsHoldsUpNoOtherAndGoesOnceMore() async throws {
        try await enqueue(1...3)
        let hanging = pass()
        try await waitUntil { sender.onTheirWay == [1] }
        let begunOnLeaving = pass()
        for exposure in 2...3 {
            try await waitUntil { sender.onTheirWay == [1, exposure] }
            try sender.end(exposure)
        }
        while await queue.pending().map(\.exposureNumber) != [1] { await Task.yield() }
        clock.advance(14)
        try await passesHaveLookedAgain()
        XCTAssertEqual(sender.sent, [1, 2, 3], "It may still move")
        clock.advance(1)
        try await waitUntil { sender.sent == [1, 2, 3, 1] }
        // URLSession ends the copy that hangs, or it wakes up: neither counts any more.
        try sender.end(1, .failure(.server(.unreachable)))
        try await waitUntil { hanging.stored == [] }
        try sender.end(1)
        try await waitUntil { begunOnLeaving.stored == [2, 3, 1] }
        let waiting = await queue.pending()
        XCTAssertEqual(waiting, [])
    }

    /// Two connections hang, those of the pass that ran and of the one begun on leaving: the one begun the next time the
    /// app is left goes round both.
    func testAPassGoesRoundTwoPicturesThatHang() async throws {
        try await enqueue(1...3)
        let hanging = [pass(), pass()]
        try await waitUntil { sender.onTheirWay == [1, 2] }
        clock.advance(15)
        let begunOnLeaving = pass()
        for exposure in [3, 1, 2] {
            try await waitUntil { sender.sent.last == exposure && sender.sent.count > 2 }
            if exposure != 3 { try sender.end(exposure, .failure(.server(.unreachable))) }
            try sender.end(exposure)
        }
        try await waitUntil { begunOnLeaving.stored == [3, 1, 2] && hanging.allSatisfy { $0.stored == [] } }
    }

    func testAPictureSentTwiceIsReportedOnce() async throws {
        try await enqueue(1...1)
        let hanging = pass()
        try await waitUntil { sender.onTheirWay == [1] }
        clock.advance(15)
        let begunOnLeaving = pass()
        try await waitUntil { sender.onTheirWay == [1, 1] }
        try sender.end(1)
        try sender.end(1)
        try await waitUntil { hanging.stored != nil && begunOnLeaving.stored != nil }
        XCTAssertEqual(hanging.stored! + begunOnLeaving.stored!, [1])
    }

    /// The app counts a sent picture and deletes its original when it is told of the answer, so it is told once of a picture
    /// that went twice. Until it has dealt with it the picture is still in the queue, or Development would take it up again,
    /// but no pass sends it a third time or waits for it (V2-FR-36, Evidence/NativeApp/upload-pass-141.md).
    func testAPictureSentTwiceIsDealtWithOnceAndStaysQueuedMeanwhile() async throws {
        try await enqueue(1...1)
        let dealing = HeldDealing()
        let hanging = Pass(queue, sender) { await dealing.deal(with: $0) }
        try await waitUntil { sender.onTheirWay == [1] }
        clock.advance(15)
        let begunOnLeaving = Pass(queue, sender) { await dealing.deal(with: $0) }
        try await waitUntil { sender.onTheirWay == [1, 1] }
        let looking = pass()
        try await passesHaveLookedAgain()
        try sender.end(1)
        try await waitUntil { dealing.told.count == 1 && looking.stored == [] }
        try sender.end(1, .success(.refused(.eventGone)))
        try await waitUntil { hanging.stored == [] || begunOnLeaving.stored == [] }
        let meanwhile = pass()
        try await waitUntil { meanwhile.stored == [] }
        XCTAssertEqual(sender.sent, [1, 1])
        let queued = await queue.contains(eventID: "e", exposureNumber: 1), waiting = await queue.pending()
        XCTAssertTrue(queued)
        XCTAssertEqual(waiting, [], "It no longer waits to be sent")
        dealing.letGo()
        try await waitUntil { hanging.stored != nil && begunOnLeaving.stored != nil }
        XCTAssertEqual(dealing.told, [1])
        XCTAssertEqual(hanging.stored! + begunOnLeaving.stored!, [1])
        let stillQueued = await queue.contains(eventID: "e", exposureNumber: 1)
        XCTAssertFalse(stillQueued)
    }

    /// An event deleted, or a withdrawal, clears a picture the app is still dealing with too, or closing the app then would
    /// keep it on the phone (V2-FR-50, V2-FR-55).
    func testClearingAnEventDeletesThePictureBeingDealtWith() async throws {
        try await enqueue(1...1)
        let dealing = HeldDealing()
        let running = Pass(queue, sender) { await dealing.deal(with: $0) }
        try await waitUntil { sender.onTheirWay == [1] }
        try sender.end(1, .success(.refused(.eventGone)))
        try await waitUntil { dealing.told == [1] }
        let removed = try await queue.removeAll(eventID: "e").map(\.exposureNumber)
        let queued = await queue.contains(eventID: "e", exposureNumber: 1)
        dealing.letGo()
        try await waitUntil { running.stored == [] }
        XCTAssertEqual(removed, [1])
        XCTAssertFalse(queued)
    }

    /// At 1 Mbit/s a picture takes 35 seconds and more: slow is not hanging.
    func testAPictureThatTakesAsLongAsTheOneBeforeItIsNotSentAgain() async throws {
        try await enqueue(1...2)
        let running = pass()
        try await waitUntil { sender.onTheirWay == [1] }
        clock.advance(40)
        try sender.end(1)
        try await waitUntil { sender.onTheirWay == [2] }
        let begunOnLeaving = pass()
        clock.advance(79)
        try await passesHaveLookedAgain()
        XCTAssertEqual(sender.sent, [1, 2])
        clock.advance(1)
        try await waitUntil { sender.sent == [1, 2, 2] }
        try sender.end(2)
        try sender.end(2)
        try await waitUntil { running.stored != nil && begunOnLeaving.stored != nil }
    }

    /// The connection of one pass breaks; the other one still sends what it left.
    func testWhatOnePassLostTheOtherSends() async throws {
        try await enqueue(1...2)
        let running = pass()
        try await waitUntil { sender.onTheirWay == [1] }
        let begunOnLeaving = pass()
        try await waitUntil { sender.onTheirWay == [1, 2] }
        try sender.end(1, .failure(.server(.unreachable)))
        try await waitUntil { running.stored == [] }
        try sender.end(2)
        try await waitUntil { sender.sent == [1, 2, 1] }
        try sender.end(1)
        try await waitUntil { begunOnLeaving.stored == [2, 1] }
    }
}
