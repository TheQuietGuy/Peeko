import Foundation
import Observation

/// What's typed in Ask, and the on-device model's answer as it's written.
@MainActor
@Observable
public final class AskSession {
    public var query = "" { didSet { if query != oldValue { if answer != nil { close() }; if notice != nil, !query.isEmpty { notice = nil } } } }
    /// The answer so far; nil when none was asked for.
    public private(set) var answer: String?
    public private(set) var isThinking = false
    /// The answer is an apology, not something to copy.
    public private(set) var failed = false
    /// What just happened, like "Added to Notes", until you type again.
    public private(set) var notice: String?
    /// Apps on this Mac, read when Ask opens.
    public private(set) var apps: [AskApp] = []
    @ObservationIgnored private var task: Task<Void, Never>?

    public init() {}

    public func ask(_ question: String) {
        let today = Date().formatted(date: .complete, time: .omitted)
        run(question, instructions: """
        You answer questions in a small panel on a Mac. Answer in one to three short sentences of plain text, no markdown. \
        Today is \(today). You have no internet and can't see the user's files. If you aren't sure, or it needs current information, say so.
        """)
    }

    public func help(_ kind: WritingHelp, with text: String) {
        run(String(text.prefix(OnDeviceAI.pieceLength)), instructions: kind.instructions)
    }

    private func run(_ prompt: String, instructions: String) {
        task?.cancel()
        failed = OnDeviceAI.problem != nil
        answer = OnDeviceAI.problem ?? ""
        guard !failed else { return }
        isThinking = true
        task = Task {
            do {
                for try await text in OnDeviceAI.stream(prompt, instructions: instructions) {
                    guard !Task.isCancelled else { return }
                    answer = text
                }
                guard !Task.isCancelled else { return }
                if answer?.isEmpty != false { throw CancellationError() }
            } catch {
                guard !Task.isCancelled else { return }
                failed = true
                answer = String(localized: "Apple's model couldn't answer that. Try wording it differently.")
            }
            isThinking = false
        }
    }

    /// Back from the answer to the list.
    public func close() {
        task?.cancel()
        task = nil
        answer = nil
        isThinking = false
        failed = false
    }

    public func reset() {
        query = ""
        notice = nil
        close()
    }

    /// Clears the bar and says what was done.
    func finish(_ message: String) {
        reset()
        notice = message
    }

    public func loadApps() {
        Task { apps = await Task.detached(priority: .userInitiated) { AskApp.installed() }.value }
    }
}

public struct AskApp: Equatable, Hashable, Sendable {
    public var name: String
    public var url: URL

    static func installed() -> [AskApp] {
        let folders = ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
                       NSHomeDirectory() + "/Applications"]
        return folders.flatMap { folder in
            (try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: folder), includingPropertiesForKeys: nil)) ?? []
        }
        .filter { $0.pathExtension == "app" }
        .map { AskApp(name: $0.deletingPathExtension().lastPathComponent, url: $0) }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
