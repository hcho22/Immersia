import DeviceCheck
import Foundation

/// Which of Apple's two DeviceCheck services knows the tokens this build makes: the development one for a build Xcode
/// installs, the production one for TestFlight and the App Store.
public enum DeviceCheckEnvironment: String, Sendable {
    case development, production
}

/// Whether this iPhone is a blocked person's (v2 PRD V2-FR-58). A block covers the iPhone its person used, so that a new
/// guest identity or a new Account on it is blocked too.
///
/// Apple keeps the mark, one yes or no that outlives the app, and only the server can read it, with a one-time token
/// this iPhone makes. The iPhone is asked about before its person joins a Group Film or makes an Account, and otherwise
/// only where the mark is out of step: its person is blocked and the mark is not known to be there, or nobody is and it
/// was. Nobody is stopped for want of an answer.
@MainActor
public final class PhoneCheck {
    private let functions: any ServerFunctions
    private let environment: DeviceCheckEnvironment
    private let token: @Sendable () async -> Data?
    /// The number of the block whose mark this iPhone carries, in the folder the mini-app and the full app share, so that
    /// lifting the block takes the mark off whichever of them asks next.
    private let file: URL
    private var underWay: Task<Bool?, Never>?
    /// While there was no word of the mark, the places are not each held up by asking again.
    private var quietUntil = ContinuousClock.now

    public init(functions: any ServerFunctions, folder: GroupFilmsFolder, environment: DeviceCheckEnvironment,
                token: @escaping @Sendable () async -> Data? = PhoneCheck.token) {
        self.functions = functions
        self.environment = environment
        self.token = token
        file = folder.url.appending(path: "block-mark")
    }

    /// The one-time token from Apple, or nil where there is none to have, as in the simulator.
    public static let token: @Sendable () async -> Data? = {
        guard DCDevice.current.isSupported else { return nil }
        return try? await DCDevice.current.generateToken()
    }

    /// Asked before someone joins or makes an Account: false when they are blocked, by support or for this iPhone.
    public func letsIn(_ caller: EventCaller) async -> Bool {
        await ask(caller) != true
    }

    /// Settles the mark with what the server has just said of `caller`: the number of their block, or nil for none.
    /// Returns whether that has changed since, which is for the server to say again.
    public func settles(_ caller: EventCaller, told reference: String?) async -> Bool {
        while let underWay { _ = await underWay.value }
        guard reference != held, ContinuousClock.now >= quietUntil, let blocked = await ask(caller) else { return false }
        return blocked != (reference != nil)
    }

    private var held: String? {
        get { try? String(contentsOf: file, encoding: .utf8) }
        set {
            guard let newValue else {
                try? FileManager.default.removeItem(at: file)
                return
            }
            // Where the number cannot be kept, the iPhone is a stranger to its block once it is lifted, and support lifts
            // the number it is shown then.
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? Data(newValue.utf8).write(to: file, options: .atomic)
        }
    }

    /// Asks the server, one question at a time, and keeps what it says of the mark. Returns whether `caller` is blocked, or
    /// nil with no answer.
    private func ask(_ caller: EventCaller) async -> Bool? {
        while let underWay { _ = await underWay.value }
        let question = Task { () -> Bool? in
            let blocked = await send(caller)
            underWay = nil
            return blocked
        }
        underWay = question
        return await question.value
    }

    private func send(_ caller: EventCaller) async -> Bool? {
        guard let token = await token() else { return nil }
        var args: [String: JSONValue] = ["token": .string(token.base64EncodedString()), "environment": .string(environment.rawValue)]
        if case .guest(let identity) = caller { args["guest"] = identity.json }
        if let held { args["reference"] = .string(held) }
        let reply = try? await functions.call(.action, "phones:check", args)
        if let marked = reply?["marked"]?.bool {
            held = marked ? reply?["reference"]?.string : nil
        } else {
            quietUntil = .now + .seconds(600)
        }
        return reply?["blocked"]?.bool
    }
}
