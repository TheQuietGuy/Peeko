import AppKit
@preconcurrency import ApplicationServices
import Observation

/// Moves the window in front through Accessibility. The notch never takes focus, so the app
/// you're using stays in front while you click.
@MainActor
@Observable
public final class WindowArranger {
    /// Where the last window was, to put it back.
    private var previous: (window: AXUIElement, frame: CGRect)?
    public private(set) var problem: String?

    public init() {}

    public static var hasAccess: Bool { AXIsProcessTrusted() }
    public var canUndo: Bool { previous != nil }

    public func arrange(_ spot: WindowSpot) {
        guard let window = window(), let now = frame(of: window) else { return }
        let areas = Self.areas()
        guard let home = WindowSpot.home(of: now, in: areas) else { return }
        move(window, from: now, to: spot.frame(in: areas[home]))
    }

    /// To the same place on the next screen.
    public func toNextScreen() {
        guard let window = window(), let now = frame(of: window) else { return }
        let areas = Self.areas()
        guard areas.count > 1, let home = WindowSpot.home(of: now, in: areas) else { return }
        let old = areas[home], new = areas[(home + 1) % areas.count]
        let size = CGSize(width: min(now.width, new.width), height: min(now.height, new.height))
        let x = new.minX + (now.minX - old.minX) / old.width * new.width, y = new.minY + (now.minY - old.minY) / old.height * new.height
        move(window, from: now, to: CGRect(origin: CGPoint(x: min(max(x, new.minX), new.maxX - size.width), y: min(max(y, new.minY), new.maxY - size.height)), size: size))
    }

    public func undo() {
        guard let previous else { return }
        set(previous.window, to: previous.frame)
        self.previous = nil
    }

    private func move(_ window: AXUIElement, from old: CGRect, to new: CGRect) {
        guard set(window, to: new) else {
            problem = String(localized: "This window can't be moved.")
            return
        }
        problem = nil
        previous = (window, old)
    }

    private func window() -> AXUIElement? {
        problem = nil
        guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != ProcessInfo.processInfo.processIdentifier else {
            problem = String(localized: "Click a window first, then pick a place for it.")
            return nil
        }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.5)
        guard let found = value(element, kAXFocusedWindowAttribute) ?? value(element, kAXMainWindowAttribute), CFGetTypeID(found) == AXUIElementGetTypeID() else {
            problem = String(localized: "\(app.localizedName ?? "This app") has no window to move.")
            return nil
        }
        let window = unsafeDowncast(found, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(window, 0.5)
        if value(window, "AXFullScreen") as? Bool == true {
            problem = String(localized: "This window is full screen.")
            return nil
        }
        return window
    }

    /// Each screen without its menu bar and Dock, measured from the top left as Accessibility does.
    private static func areas() -> [CGRect] {
        guard let main = NSScreen.screens.first else { return [] }
        return NSScreen.screens.map { screen in
            let area = screen.visibleFrame
            return CGRect(x: area.minX, y: main.frame.maxY - area.maxY, width: area.width, height: area.height)
        }
    }

    private func value(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success ? value : nil
    }

    private func frame(of window: AXUIElement) -> CGRect? {
        guard let position = value(window, kAXPositionAttribute), CFGetTypeID(position) == AXValueGetTypeID(),
              let size = value(window, kAXSizeAttribute), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var frame = CGRect.zero
        AXValueGetValue(unsafeDowncast(position, to: AXValue.self), .cgPoint, &frame.origin)
        AXValueGetValue(unsafeDowncast(size, to: AXValue.self), .cgSize, &frame.size)
        return frame
    }

    @discardableResult
    private func set(_ window: AXUIElement, to frame: CGRect) -> Bool {
        var origin = frame.origin, size = frame.size
        guard let position = AXValueCreate(.cgPoint, &origin), let extent = AXValueCreate(.cgSize, &size) else { return false }
        // Size twice: the first makes room to move, the second is right once it's on its new screen.
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, extent)
        let moved = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position)
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, extent)
        return moved == .success
    }
}
