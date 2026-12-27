import UIKit

/// The prints the photo view has in hand: the one shown and, made while a person looks at it, the one before and the one
/// after, so that a swipe does not wait for a print to be read, made and decoded. Never more than these three.
///
/// The two beside the shown one are made one at a time, each once, and then nothing runs. One that could not be made is
/// only not in hand: a swipe to it makes it as the shown print, whose failure shows.
@MainActor
final class ReadyPrints {
    struct Print: Sendable {
        let data: Data
        /// Decoded to the screen's size.
        let image: UIImage
        /// The print's own size in pixels.
        let size: CGSize
    }

    private(set) var prints: [Int: Print] = [:]
    /// The media the prints were made from. An edit or a Development can change any print, so each is made again after one.
    private var revision: UUID?
    private var beside: [Int] = []
    private var make: (@Sendable (Int) async -> Print?)?
    private var neighbours: Task<Void, Never>?
    private var making: (sequence: Int, print: Task<Print?, Never>)?

    /// Set while the Darkroom is open, so that no print is made beside its own.
    var waits = false { didSet { waits ? stop() : makeNeighbours() } }

    /// The print at `sequence` for a person who asks for it now: at once where it is in hand, when it is done where it is
    /// on its way, and nil where the caller has to make it. Any other print on its way stops, so that none is in the
    /// caller's way, and every print that is not beside this one goes.
    func ready(_ sequence: Int, beside: [Int], revision: UUID) async -> Print? {
        if revision != self.revision { letGo() }
        self.revision = revision
        self.beside = beside
        make = nil
        prints = prints.filter { $0.key == sequence || beside.contains($0.key) }
        guard let making, making.sequence == sequence else {
            stop()
            return prints[sequence]
        }
        // From here on it is the caller's, and only the caller stops it.
        self.making = nil
        stop()
        return await withTaskCancellationHandler { await making.print.value } onCancel: { making.print.cancel() }
    }

    /// Keeps the print now shown, then makes those beside it that are not in hand, in the order they were given.
    func keep(_ print: Print, at sequence: Int, make: @escaping @Sendable (Int) async -> Print?) {
        prints[sequence] = print
        self.make = make
        makeNeighbours()
    }

    /// Lets every print go. None is made again until a person asks for the next one.
    func letGo() {
        stop()
        beside = []
        prints = [:]
    }

    private func makeNeighbours() {
        guard !waits, let make else { return }
        neighbours = Task { [beside, stopped = neighbours] in
            // A print being made cannot be interrupted. Waiting for one that was stopped keeps fast swipes from making
            // several at once, each with a whole print in memory.
            await stopped?.value
            for neighbour in beside where !Task.isCancelled && prints[neighbour] == nil {
                let print = Task { await make(neighbour) }
                making = (neighbour, print)
                let made = await print.value
                guard !Task.isCancelled else { return }
                making = nil
                prints[neighbour] = made
            }
        }
    }

    private func stop() {
        neighbours?.cancel()
        making?.print.cancel()
        making = nil
    }

    /// The print decoded off the main actor, which a screen-sized decode would hold up on every swipe. Nil where it cannot
    /// be decoded, or where nobody waits for it any more.
    static func decoded(_ data: Data) async -> Print? {
        guard !Task.isCancelled else { return nil }
        let pixels = DisplayPhoto.fullScreenPixels
        return await Task.detached(priority: .userInitiated) {
            guard let image = DisplayPhoto.image(data, maximumPixels: pixels), let size = DisplayPhoto.pixelSize(data)
            else { return nil }
            return Print(data: data, image: image, size: size)
        }.value
    }
}
