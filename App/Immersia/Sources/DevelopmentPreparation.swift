import Combine
import Foundation
import NativeAdapters
#if DEBUG
import Observation
#endif

/// Prepares the captures of the Roll or Movie Film opened last, so Develop Film has little left to do (ADR 0038): one at a
/// time in the order they were saved, after each save and as its Film screen opens. Nothing of it shows, and what it does
/// not reach, Development develops as it always has.
///
/// It gives way to the camera: while one opens, records, or takes or saves a capture, a clip being prepared stops, to
/// start again later, and a photo is finished. It waits while the iPhone is hot, in Low Power Mode or short of free space.
/// `FilmProcessor` starts no capture beside a Development, a removal or an export, or away from the screen.
///
/// Free space is the person's first: a reading under the low-storage warning's line gives back what is prepared, for every
/// Film. The Journal reads it as the app comes to the screen and after each save, one that failed too.
@MainActor
final class DevelopmentPreparation {
    /// The free space a capture is prepared with: half a gigabyte over the warning's line, more than all the captures of
    /// a Film and what is prepared from them take together. So a Film being prepared does not bring the warning, and what
    /// was given back is not prepared again at once.
    private static let roomNeeded = LowStorage.thresholdBytes + 500_000_000

    private weak var model: JournalModel?
    /// The cameras it gives way to.
    private var cameras: [CaptureController] = []
    private let isStrained: @MainActor () -> Bool
    private var strainChanges: Set<AnyCancellable> = []
    private var filmID: UUID?
    private var pass: Task<Void, Never>?
    /// `update` was called while a pass ran, which may have been too late for the pass to see why.
    private var changedDuringPass = false

    /// - Parameter isStrained: whether the iPhone is hot or saving power; tests set it.
    init(isStrained: @escaping @MainActor () -> Bool = {
        let phone = ProcessInfo.processInfo
        return phone.isLowPowerModeEnabled || phone.thermalState == .serious || phone.thermalState == .critical
    }) {
        self.isStrained = isStrained
    }

    func start(for model: JournalModel) {
        self.model = model
        giveWay(to: model)
        // iOS reports thermal changes only to an app that has read the thermal state before it subscribes.
        _ = isStrained()
        for name in [ProcessInfo.thermalStateDidChangeNotification, .NSProcessInfoPowerStateDidChange] {
            NotificationCenter.default.publisher(for: name).receive(on: DispatchQueue.main)
                .sink { [weak self] _ in MainActor.assumeIsolated { self?.update() } }
                .store(in: &strainChanges)
        }
    }

    /// Gives way to a Journal's camera, and to its readings of free space: its own, or the Group Films', whose Films and
    /// camera are apart and which has nothing of its own to prepare.
    func giveWay(to journal: JournalModel) {
        cameras.append(journal.capture)
        journal.capture.restChanged = { [weak self] in self?.update() }
        journal.storage.foundLow = { [weak self] in await self?.model?.processor.removePreparedCaptures() }
    }

    func filmOpened(_ id: UUID) {
        filmID = id
        update()
    }

    /// Goes on with the Film or stops, as things now stand. Called whenever something it depends on may have changed.
    func update() {
        guard mayPrepare else { pass?.cancel(); return }
        guard pass == nil else { changedDuringPass = true; return }
        changedDuringPass = false
        // Swift lifts work to the priority of whoever waits for it, and a plain task started here has the main thread's.
        pass = Task(priority: .utility) {
            while await prepareNextCapture() {}
            pass = nil
            if changedDuringPass { update() }
        }
    }

    private var mayPrepare: Bool { cameras.allSatisfy(\.isAtRest) && !isStrained() }

    private func prepareNextCapture() async -> Bool {
        guard let model, let filmID else { return false }
        #if DEBUG
        // Develop at once develops each saved capture too, so the two take turns.
        for await areDone in Observations({ model.developedPreviews.waiting.isEmpty }) where areDone { break }
        #endif
        await model.storage.refresh()
        guard mayPrepare, (model.storage.availableBytes ?? 0) >= Self.roomNeeded else { return false }
        return await model.processor.prepareNextCapture(filmID: filmID)
    }
}
