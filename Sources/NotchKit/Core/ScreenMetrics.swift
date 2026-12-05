import CoreGraphics

/// The parts of a display the layout needs. All rects use a top-left origin, in points,
/// relative to the display itself.
public struct ScreenMetrics: Equatable, Sendable {
    public var size: CGSize
    /// The camera housing, if the display has one.
    public var notch: CGRect?
    public var menuBarHeight: CGFloat
    /// True on a screen with Apple's own Dynamic Island (the OLED MacBook Pro). The system owns
    /// the top centre there, so Peeko floats its pill below the menu bar instead.
    public var systemIsland: Bool

    public init(size: CGSize, notch: CGRect?, menuBarHeight: CGFloat, systemIsland: Bool = false) {
        self.size = size
        self.notch = systemIsland ? nil : notch
        self.menuBarHeight = menuBarHeight
        self.systemIsland = systemIsland
    }

    public var centerX: CGFloat { notch?.midX ?? size.width / 2 }

    /// A 14" MacBook-like display, used for previews and tests.
    public static let sample = ScreenMetrics(
        size: CGSize(width: 1512, height: 982),
        notch: CGRect(x: 666, y: 0, width: 180, height: 32),
        menuBarHeight: 33
    )
}
