import AppKit

/// Swallows every key press for a minute, so the keyboard can be wiped. The mouse and trackpad
/// keep working, and it always ends by itself. macOS keeps the power button (Touch ID) for itself.
@MainActor
final class KeyboardLock {
    nonisolated static let duration: TimeInterval = 60
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var timeout: Task<Void, Never>?

    /// False without Accessibility access.
    func lock() -> Bool {
        guard tap == nil else { return true }
        // Keys, modifiers, and 14: the media and brightness keys.
        let mask = [CGEventType.keyDown.rawValue, CGEventType.keyUp.rawValue, CGEventType.flagsChanged.rawValue, 14]
            .reduce(CGEventMask(0)) { $0 | (1 << CGEventMask($1)) }
        guard AXIsProcessTrusted(), let tap = Self.makeTap(mask) else { return false }
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        // The main thread owns it: if Peeko ever hung, macOS would switch the tap off itself.
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        self.tap = tap
        self.source = source
        // Its own deadline, whatever happens to the alert with the Unlock button.
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.duration))
            if !Task.isCancelled { self?.unlock() }
        }
        return true
    }

    func unlock() {
        timeout?.cancel()
        guard let tap else { return }
        CFMachPortInvalidate(tap)
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        self.tap = nil
        source = nil
    }

    nonisolated private static func makeTap(_ mask: CGEventMask) -> CFMachPort? {
        CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: { _, _, _, _ in
            // Keys go nowhere. If macOS times the tap out, the keyboard simply comes back.
            nil
        }, userInfo: nil)
    }
}
