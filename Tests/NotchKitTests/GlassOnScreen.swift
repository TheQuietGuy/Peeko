import AppKit
import SwiftUI
import Testing
@testable import NotchKit

/// Real glass only exists on screen: this shows the notch over a busy window for a few seconds and
/// photographs it. Off unless PEEKO_GLASS_DIR says where to save.
@MainActor
@Suite("Glass on screen", .enabled(if: ProcessInfo.processInfo.environment["PEEKO_GLASS_DIR"] != nil))
struct GlassOnScreen {
    @Test func photograph() async throws {
        let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["PEEKO_GLASS_DIR"]!)
        let defaults = UserDefaults(suiteName: "glass-\(UUID().uuidString)")!
        let model = IslandModel(settings: SettingsStore(defaults: defaults), tray: TrayStore(folder: nil, defaults: nil), notes: NotesStore(defaults: defaults))
        model.screen = .sample
        model.settings.appearance.theme = .glass
        let display = DisplayContext()
        display.id = model.activeDisplayID
        display.metrics = .sample
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main).frame
        let size = CGSize(width: 860, height: 340)
        let frame = NSRect(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2, width: size.width, height: size.height)
        func panel(_ view: some View, level: Int) -> NSPanel {
            let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.level = NSWindow.Level(rawValue: level)
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.isReleasedWhenClosed = false
            panel.contentView = NSHostingView(rootView: view)
            panel.orderFrontRegardless()
            return panel
        }
        // White page on the left half, colour on the right: the hardest and the prettiest case.
        let back = panel(HStack(spacing: 0) {
            Color.white.overlay(Text(String(repeating: "The quick brown fox jumps over the lazy dog. ", count: 40)).foregroundStyle(.black).padding())
            LinearGradient(colors: [.orange, .pink, .blue], startPoint: .top, endPoint: .bottom)
        }, level: 25)
        let canvas = model.layout(onDisplay: display.id, metrics: display.metrics).canvasSize
        let front = panel(IslandRootView(model: model, display: display).frame(width: canvas.width, height: canvas.height)
            .frame(width: size.width, height: size.height, alignment: .top).environment(\.colorScheme, .dark), level: 26)
        defer { back.close(); front.close() }
        let shots: [(String, () -> Void)] = [
            ("home", { model.showTab(.home) }), ("ask", { model.showTab(.ask); model.ask.query = "ca" }),
            ("tools", { model.showTab(.launcher) }), ("inbox", { model.showTab(.inbox) }), ("arrange", { model.showTab(.arrange) }),
        ]
        for (name, show) in shots {
            show()
            try await Task.sleep(for: .seconds(1.6))
            let camera = Process()
            camera.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            camera.arguments = ["-x", "-R\(Int(frame.minX)),\(Int(screen.maxY - frame.maxY)),\(Int(size.width)),\(Int(size.height))", folder.appendingPathComponent("glass-\(name).png").path]
            try camera.run()
            camera.waitUntilExit()
        }
    }
}
