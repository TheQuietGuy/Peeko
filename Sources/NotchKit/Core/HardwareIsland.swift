import CoreGraphics
import Darwin

/// Recognises a screen with Apple's own Dynamic Island (the OLED MacBook Pro, Nov 2026). Apple
/// hasn't documented what NSScreen reports there, so this checks three things in order:
/// a manual override, known model identifiers, then the shape of the reported safe area.
public enum HardwareIsland {
    /// `defaults write com.sarhan.Perch display.systemIsland -bool YES` (or NO) settles it by hand.
    public static let overrideKey = "display.systemIsland"

    /// `hw.model` of Macs with a Dynamic Island. Empty until Apple's identifiers are confirmed on
    /// real hardware; add them here rather than guessing.
    static let models: Set<String> = []

    public static func detect(builtIn: Bool, model: String, topInset: CGFloat, hasSideAreas: Bool, override: Bool?) -> Bool {
        guard builtIn else { return false }
        if let override { return override }
        if models.contains(model) { return true }
        // A hole-punch camera: the system keeps a strip at the top but there's no notch with
        // areas either side of it.
        return topInset > 0 && !hasSideAreas
    }

    /// This Mac's model identifier, such as "Mac15,6".
    public static let model: String = {
        var size = 0
        guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var bytes = [CChar](repeating: 0, count: size)
        guard sysctlbyname("hw.model", &bytes, &size, nil, 0) == 0 else { return "" }
        return String(cString: bytes)
    }()
}
