@testable import Immersia
import UIKit
import XCTest

/// The prints in hand beside the shown one, so that a swipe shows the next at once: each made once and one at a time,
/// never more than three held, none in a person's way, and none outliving what it was made from
/// (Evidence/NativeApp/prints-in-hand-140.md). A stand-in makes the prints; what each step begins is counted.
@MainActor
final class ReadyPrintsTests: XCTestCase {
    private let revision = UUID()

    func testEachNeighbourIsMadeOnceThenNothingRunsAndASwipeMakesOnePrint() async throws {
        let film = Film(of: 9)
        await film.show(5, revision)
        try await waitUntil { film.held == [4, 5, 6] }
        try await film.assertBegun([6, 4], "The next print first, then the one before, each once")
        XCTAssertEqual(film.madeByTheCaller, [5])

        await film.show(6, revision)
        try await waitUntil { film.held == [5, 6, 7] }
        try await film.assertBegun([6, 4, 7], "The print shown and the one left are in hand")
        await film.show(5, revision)
        try await waitUntil { film.held == [4, 5, 6] }
        try await film.assertBegun([6, 4, 7, 4], "The way back makes one print too")
        XCTAssertEqual(film.madeByTheCaller, [5], "No swipe waited for its own print to be made")
    }

    func testTheFirstTheLastAndAnOnlyPrintHaveNoNeighbourBeyondThem() async throws {
        let film = Film(of: 3)
        await film.show(1, revision)
        try await waitUntil { film.held == [1, 2] }
        try await film.assertBegun([2])
        await film.show(3, revision)
        try await waitUntil { film.held == [2, 3] }
        try await film.assertBegun([2])

        let only = Film(of: 1)
        await only.show(1, revision)
        try await only.assertBegun([])
        XCTAssertEqual(only.held, [1])
    }

    /// Every swipe comes before the prints beside the last one are made, or while one is.
    func testThirtyQuickSwipesAndBackShowTheirOwnPrintsAndNeverHoldMoreThanThree() async throws {
        let film = Film(of: 31)
        for (swipe, sequence) in (Array(1...31) + Array((1...30).reversed())).enumerated() {
            let shown = await film.show(sequence, revision)
            XCTAssertEqual(shown, "\(sequence)")
            for _ in 0..<(swipe % 7) { await Task.yield() }
            XCTAssertLessThanOrEqual(film.held.count, 3)
            XCTAssertTrue(film.held.allSatisfy { abs($0 - sequence) <= 1 }, "\(film.held) at print \(sequence)")
        }
        try await waitUntil { film.held == [1, 2] }
        XCTAssertEqual(film.mostAtOnce, 1, "Prints were made beside each other, each with a whole print in memory")
    }

    func testAPrintOnItsWayIsWaitedForAndNotBegunAgain() async throws {
        let film = Film(of: 9)
        film.holds = true
        await film.show(5, revision)
        try await waitUntil { film.begun == [6] }
        Task { await film.show(6, revision) }
        try await film.assertBegun([6])
        XCTAssertEqual(film.held, [5], "The swiped-to print is still on its way")
        film.finish()
        try await waitUntil { film.shown == "6" }
        XCTAssertEqual(film.madeByTheCaller, [5])
        try await film.assertBegun([6, 7], "The one print still missing beside it")
        film.finish()
    }

    /// A swipe back and on again, and the Darkroom opened and closed, each stop the print on its way, which still ends.
    func testAPrintOnItsWayThatWasStoppedIsWaitedForAndNotBegunAgain() async throws {
        for stopping in ["a swipe back", "the Darkroom"] {
            let film = Film(of: 9)
            film.holds = true
            await film.show(5, revision)
            try await waitUntil { film.begun == [6] }
            if stopping == "the Darkroom" {
                film.prints.waits = true
                film.prints.waits = false
            } else {
                try await showAtOnce(4, revision, on: film)
                try await showAtOnce(5, revision, on: film)
            }
            let before = film.madeByTheCaller
            Task { await film.show(6, revision) }
            try await film.assertBegun([6], stopping)
            film.finish()
            try await waitUntil { film.shown == "6" }
            XCTAssertEqual(film.madeByTheCaller, before, "Print 6 was begun a second time after \(stopping)")
            film.holds = false
            film.prints.letGo()
        }
    }

    /// A print waiting for its turn is not made once nobody waits for it, so that it is in nobody's way.
    func testAPrintASwipeWaitsForStopsWhenThatSwipeIsLeft() async throws {
        let film = Film(of: 9)
        film.holds = true
        await film.show(5, revision)
        try await waitUntil { film.begun == [6] }
        Task { await film.prints.ready(6, beside: [7, 5], revision: revision) }
        try await film.assertBegun([6])
        XCTAssertEqual(film.stopped, [])
        try await showAtOnce(4, revision, on: film)
        film.finish()
        try await film.assertBegun([6, 3], "Print 6 has ended")
        XCTAssertEqual(film.stopped, [6])
        film.finish()
    }

    func testQuickSwipesMakeNothingBesideThePagesLeft() async throws {
        let film = Film(of: 9)
        film.holds = true
        await film.show(5, revision)
        try await waitUntil { film.begun == [6] }
        try await showAtOnce(4, revision, on: film)
        try await showAtOnce(3, revision, on: film)
        film.finish()
        try await film.assertBegun([6, 2], "Print 5 is beside a page already left")
        film.finish()
    }

    func testASwipeTheOtherWayDoesNotWaitForThePrintOnItsWayAndThatPrintIsNotKept() async throws {
        let film = Film(of: 9)
        film.holds = true
        await film.show(5, revision)
        try await waitUntil { film.begun == [6] }
        try await showAtOnce(4, revision, on: film)
        try await film.assertBegun([6], "The next is made only once the stopped one has ended")
        film.finish()
        try await film.assertBegun([6, 3])
        film.finish()
        try await waitUntil { film.held == [3, 4, 5] }
        XCTAssertEqual(film.mostAtOnce, 1)
    }

    /// A hidden Film, a Film being deleted, a memory warning, the background and the closed photo view all let go.
    func testLettingGoKeepsNothingNotEvenThePrintOnItsWayUntilTheNextIsAskedFor() async throws {
        let film = Film(of: 9)
        film.holds = true
        await film.show(5, revision)
        try await waitUntil { film.begun == [6] }
        film.prints.letGo()
        XCTAssertEqual(film.held, [])
        film.finish()
        try await film.assertBegun([6], "Nothing more is made")
        XCTAssertEqual(film.held, [])

        // Let go while the next print is on its way to the screen: that print is shown, and none is made beside it.
        try await showAtOnce(6, revision, on: film) { film.prints.letGo() }
        try await film.assertBegun([6])
        film.holds = false
        await film.show(7, revision)
        try await waitUntil { film.held == [6, 7, 8] }

        // Another Film's Development ends and changes the media, with the same print on screen.
        film.prints.letGo()
        let begun = film.begun
        await film.show(7, UUID())
        try await film.assertBegun(begun, "Nobody has asked for another print since")
        XCTAssertEqual(film.held, [7])
    }

    /// A Darkroom save, a reset, a toning, a Development and a removal each change the media's revision.
    func testAnotherRevisionMakesEveryPrintAgain() async throws {
        let film = Film(of: 9)
        await film.show(5, revision)
        try await waitUntil { film.held == [4, 5, 6] }
        let edited = UUID()
        await film.show(5, edited)
        XCTAssertEqual(film.madeByTheCaller, [5, 5])
        try await waitUntil { film.held == [4, 5, 6] }
        try await film.assertBegun([6, 4, 6, 4])

        // The print on its way when the media changes is the earlier version too.
        film.holds = true
        await film.show(6, edited)
        try await waitUntil { film.begun.last == 7 }
        try await showAtOnce(7, UUID(), on: film)
        XCTAssertEqual(film.madeByTheCaller, [5, 5, 7])
        film.finish()
        try await waitUntil { film.begun.last == 8 }
        XCTAssertEqual(film.held, [7])
        film.prints.letGo()
        film.finish()
    }

    func testNoPrintIsMadeBesideTheDarkroomAndTheRestAreMadeOnceItCloses() async throws {
        let film = Film(of: 9)
        film.holds = true
        await film.show(5, revision)
        try await waitUntil { film.begun == [6] }
        film.prints.waits = true
        film.finish()
        film.holds = false
        try await film.assertBegun([6], "Nothing more is made")
        XCTAssertEqual(film.held, [5, 6], "The one already begun is made to its end")

        // Save changes the revision, so the print is shown anew before the Darkroom closes.
        await film.show(5, UUID())
        try await film.assertBegun([6])
        film.prints.waits = false
        try await waitUntil { film.held == [4, 5, 6] }
        try await film.assertBegun([6, 6, 4])
    }

    /// The Darkroom opened and closed while the print swiped to is still on its way to the screen.
    func testTheDarkroomClosingMakesNoPrintUntilTheOneSwipedToIsShown() async throws {
        let film = Film(of: 12)
        await film.show(5, revision)
        try await waitUntil { film.held == [4, 5, 6] }
        _ = await film.prints.ready(8, beside: [9, 7], revision: revision)
        film.prints.waits = true
        film.prints.waits = false
        try await film.assertBegun([6, 4])
    }

    func testAPrintThatCannotBeMadeIsLeftForTheSwipeToIt() async throws {
        let film = Film(of: 9)
        film.unmakeable = [6]
        await film.show(5, revision)
        try await waitUntil { film.held == [4, 5] }
        try await film.assertBegun([6, 4], "It is not tried again while another print is shown")
        await film.show(6, revision)
        XCTAssertEqual(film.madeByTheCaller, [5, 6])
    }

    /// The photo view's part, with the prints made by a stand-in that can hold each and, as a render, cannot be interrupted.
    @MainActor private final class Film {
        let prints = ReadyPrints()
        private let count: Int
        private(set) var begun: [Int] = []
        /// The prints begun that nobody wanted any more when they ended.
        private(set) var stopped: [Int] = []
        private(set) var madeByTheCaller: [Int] = []
        private(set) var mostAtOnce = 0
        private(set) var shown: String?
        private var running: [CheckedContinuation<Void, Never>?] = []
        var holds = false
        var unmakeable: Set<Int> = []

        init(of count: Int) { self.count = count }

        var held: [Int] { prints.prints.keys.sorted() }

        @discardableResult
        func show(_ sequence: Int, _ revision: UUID, asked: () -> Void = {}) async -> String {
            let beside = [sequence + 1, sequence - 1].filter { (1...count).contains($0) }
            var print = await prints.ready(sequence, beside: beside, revision: revision)
            asked()
            if print == nil {
                madeByTheCaller.append(sequence)
                print = made(sequence)
            }
            prints.keep(print!, at: sequence) { await self.make($0) }
            shown = String(decoding: print!.data, as: UTF8.self)
            return shown!
        }

        func finish() { running.removeFirst()?.resume() }

        func assertBegun(_ expected: [Int], _ message: String = "", line: UInt = #line) async throws {
            let deadline = ContinuousClock.now + .seconds(60)
            while begun.count < expected.count, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(5)) }
            // Long enough for one more to begin, were one to.
            try await Task.sleep(for: .milliseconds(100))
            XCTAssertEqual(begun, expected, message, line: line)
        }

        private func make(_ sequence: Int) async -> ReadyPrints.Print? {
            begun.append(sequence)
            mostAtOnce = max(mostAtOnce, running.count + 1)
            if holds { await withCheckedContinuation { running.append($0) } } else {
                running.append(nil)
                await Task.yield()
                running.removeLast()
            }
            if Task.isCancelled { stopped.append(sequence) }
            return unmakeable.contains(sequence) ? nil : made(sequence)
        }

        private func made(_ sequence: Int) -> ReadyPrints.Print {
            ReadyPrints.Print(data: Data("\(sequence)".utf8), image: UIImage(), size: .zero)
        }
    }

    /// Shows a print while another is held, and fails where it waits for the held one.
    private func showAtOnce(_ sequence: Int, _ revision: UUID, on film: Film, asked: @escaping @MainActor () -> Void = {},
                            line: UInt = #line) async throws {
        Task { await film.show(sequence, revision, asked: asked) }
        try await waitUntil(line: line) { film.shown == "\(sequence)" }
    }

    private func waitUntil(line: UInt = #line, _ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(60)
        while !condition() {
            guard ContinuousClock.now < deadline else {
                XCTFail("Timed out", line: line)
                throw CancellationError()
            }
            try await Task.sleep(for: .milliseconds(5))
        }
    }
}
