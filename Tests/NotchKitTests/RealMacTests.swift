import AppKit
import Testing
@testable import NotchKit

/// Things only a real Mac can show. Each is off unless its variable is set.
@MainActor
@Suite("On this Mac", .serialized)
struct RealMacTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["PEEKO_AI"] != nil))
    func answersAndSummarises() async throws {
        try #require(OnDeviceAI.problem == nil)
        let ask = AskSession()
        ask.ask("What is the capital of Japan?")
        for _ in 0..<150 where ask.isThinking { try await Task.sleep(for: .milliseconds(100)) }
        #expect(ask.answer?.contains("Tokyo") == true && !ask.failed, "\(ask.answer ?? "")")
        ask.help(.fix, with: "i has two apple")
        for _ in 0..<150 where ask.isThinking { try await Task.sleep(for: .milliseconds(100)) }
        #expect(ask.answer?.lowercased().contains("apples") == true, "\(ask.answer ?? "")")
        let talk = (0..<40).map { "Speaker \($0 % 3): we went over budget line number \($0), and nothing changed there since last month." }.joined(separator: "\n")
        let summary = await OnDeviceAI.summary(of: talk + "\nThe launch moves to the ninth of March.\n" + talk)
        #expect(summary?.contains("March") == true, "\(summary ?? "nothing")")
    }

    /// PEEKO_WINDOW is a small app with one window. Only ever moves that app's window.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["PEEKO_WINDOW"] != nil))
    func movesAWindowAndPutsItBack() async throws {
        try #require(WindowArranger.hasAccess)
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: ProcessInfo.processInfo.environment["PEEKO_WINDOW"]!)
        try helper.run()
        defer { helper.terminate() }
        func bounds() -> CGRect? {
            let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
            let mine = windows.first { $0[kCGWindowOwnerPID as String] as? pid_t == helper.processIdentifier && $0[kCGWindowLayer as String] as? Int == 0 }
            return (mine?[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) }
        }
        try await Task.sleep(for: .seconds(2))
        let arranger = WindowArranger()
        let screen = try #require(NSScreen.screens.first)
        let area = CGRect(x: screen.visibleFrame.minX, y: screen.frame.maxY - screen.visibleFrame.maxY, width: screen.visibleFrame.width, height: screen.visibleFrame.height)
        for spot in [WindowSpot.left, .bottomRight, .full] {
            try #require(NSWorkspace.shared.frontmostApplication?.processIdentifier == helper.processIdentifier, "another app is in front: leave it alone")
            arranger.arrange(spot)
            try await Task.sleep(for: .milliseconds(500))
            let now = try #require(bounds()), wanted = spot.frame(in: area)
            #expect(abs(now.minX - wanted.minX) < 3 && abs(now.minY - wanted.minY) < 3 && abs(now.width - wanted.width) < 3 && abs(now.height - wanted.height) < 3, "\(spot): \(now) wanted \(wanted) \(arranger.problem ?? "")")
        }
        arranger.undo()
        try await Task.sleep(for: .milliseconds(500))
        // Put back undoes the last move only.
        #expect(bounds() == WindowSpot.bottomRight.frame(in: area))
    }
}
