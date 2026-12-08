import CoreGraphics

/// Decides whether the app in front is full screen on a display, from the on-screen windows.
/// A full-screen window covers the whole display, menu bar strip included; a zoomed window
/// stops below the menu bar, so it doesn't count. On a notched display a full-screen app may
/// stop below the camera housing instead, the same size as a zoomed window; what tells them
/// apart is that full screen hides the menu bar.
public enum FullScreenDetector {
    /// One window as `CGWindowListCopyWindowInfo` reports it: top-left origin, global points.
    public struct Window: Equatable, Sendable {
        public var layer: Int
        public var bounds: CGRect

        public init(layer: Int, bounds: CGRect) {
            self.layer = layer
            self.bounds = bounds
        }
    }

    /// `windows` front to back, as the window list gives them; `display` in the same top-left
    /// coordinates; `cameraInset` is the height of the notch's camera housing
    /// (`NSScreen.safeAreaInsets.top`), 0 without a notch. Only the topmost normal window on the
    /// display counts. Not the frontmost app's: games run through Wine or CrossOver are owned by
    /// a helper process that macOS may not report as the app in front.
    public static func isFullScreen(windows: [Window], display: CGRect, cameraInset: CGFloat = 0) -> Bool {
        let menuBarShown = windows.contains { $0.layer == mainMenuLayer && $0.bounds.intersects(display) }
        var area = display
        if !menuBarShown { area.origin.y += cameraInset; area.size.height -= cameraInset }
        guard let top = windows.first(where: { $0.layer == 0 && $0.bounds.intersects(display) }) else { return false }
        return top.bounds.insetBy(dx: 1, dy: 1).contains(area.insetBy(dx: 2, dy: 2))
    }

    /// kCGMainMenuWindowLevel: the menu bar's own window.
    static let mainMenuLayer = 24

    /// Converts an AppKit screen frame (bottom-left origin) to window-list coordinates
    /// (top-left origin of the primary display).
    public static func windowListRect(forScreenFrame frame: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: frame.minX, y: primaryHeight - frame.maxY, width: frame.width, height: frame.height)
    }
}
