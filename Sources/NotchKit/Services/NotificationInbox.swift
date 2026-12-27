import AppKit
@preconcurrency import ApplicationServices
import Observation

/// Keeps the notifications you'd otherwise miss: it reads each banner as macOS shows it, through
/// Accessibility, and keeps the last ones in memory until you clear them or quit. It never
/// replies, dismisses or hides anything, and never saves or sends them.
@MainActor
@Observable
public final class NotificationInbox {
    /// Newest first.
    public private(set) var items: [InboxItem] = []
    public private(set) var unread = 0
    static let capacity = 50
    /// More banners at once than macOS ever pops up: Notification Center itself is open, showing old ones.
    static let mostBanners = 4

    @ObservationIgnored private var observer: AXObserver?
    @ObservationIgnored private var pid: pid_t = 0
    @ObservationIgnored private var scan: Task<Void, Never>?

    public init() {}

    public static var hasAccess: Bool { AXIsProcessTrusted() }

    /// Safe to call again: it only does something when macOS restarted its notification process.
    public func start() {
        guard Self.hasAccess, let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first,
              app.processIdentifier != pid || observer == nil else { return }
        stop()
        var made: AXObserver?
        guard AXObserverCreate(app.processIdentifier, { _, _, _, context in
            guard let context else { return }
            let inbox = Unmanaged<NotificationInbox>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { inbox.bannerMayHaveAppeared() }
        }, &made) == .success, let made else { return }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        // The model keeps the inbox for as long as the app runs, and `stop` removes the observer.
        let context = Unmanaged.passUnretained(self).toOpaque()
        for name in [kAXWindowCreatedNotification, kAXLayoutChangedNotification, kAXCreatedNotification] {
            AXObserverAddNotification(made, element, name as CFString, context)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(made), .commonModes)
        observer = made
        pid = app.processIdentifier
    }

    public func stop() {
        scan?.cancel()
        scan = nil
        if let observer { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes) }
        observer = nil
    }

    private func bannerMayHaveAppeared() {
        // One look for a burst of changes, once the text is in.
        guard scan == nil else { return }
        scan = Task { [weak self, pid] in
            try? await Task.sleep(for: .milliseconds(400))
            let found = await Task.detached(priority: .utility) { Self.banners(pid: pid) }.value
            guard !Task.isCancelled, let self else { return }
            self.scan = nil
            self.receive(found)
        }
    }

    func receive(_ found: [InboxItem]) {
        guard found.count <= Self.mostBanners else { return }
        let new = found.filter { item in !items.contains { $0.id == item.id } }
        guard !new.isEmpty else { return }
        items = Array((new + items).prefix(Self.capacity))
        unread = min(unread + new.count, items.count)
    }

    public func markRead() { if unread != 0 { unread = 0 } }
    public func remove(_ id: String) { items.removeAll { $0.id == id }; unread = min(unread, items.count) }
    public func clear() { items = []; unread = 0 }

    // MARK: Reading

    nonisolated private static func banners(pid: pid_t) -> [InboxItem] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        let windows = (value(app, kAXWindowsAttribute) as? [AXUIElement] ?? [])
        return windows.flatMap { find(in: $0, depth: 0) }
    }

    nonisolated private static func find(in element: AXUIElement, depth: Int) -> [InboxItem] {
        guard depth < 10 else { return [] }
        let children = value(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
        let subrole = value(element, kAXSubroleAttribute) as? String ?? ""
        guard subrole.hasPrefix("AXNotificationCenterBanner") || subrole.hasPrefix("AXNotificationCenterAlert") else {
            return children.flatMap { find(in: $0, depth: depth + 1) }
        }
        var texts: [String: String] = [:]
        for child in children {
            if let name = value(child, kAXIdentifierAttribute) as? String, let text = value(child, kAXValueAttribute) as? String { texts[name] = text }
        }
        return InboxItem(id: value(element, kAXIdentifierAttribute) as? String ?? "", description: value(element, kAXDescriptionAttribute) as? String ?? "",
                         title: texts["title"], subtitle: texts["subtitle"], body: texts["body"], at: Date()).map { [$0] } ?? []
    }

    nonisolated private static func value(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success ? value : nil
    }
}
