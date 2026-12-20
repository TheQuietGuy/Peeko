import AppKit
@preconcurrency import ApplicationServices

/// Notes what you were doing when the screen locks, the display sleeps or a call starts, and
/// offers it back when you return. Reads only the front app (and, with Accessibility already
/// granted, its window title and document); never asks for permission, stores nothing on disk.
@MainActor
final class PickUpService {
    /// What's in front: the bundle ID, name and pid. Injectable for tests.
    struct FrontApp: Equatable {
        var bundleID: String
        var name: String
        var pid: pid_t
    }

    var onReturn: ((PickUpSpot) -> Void)?
    var frontApp: () -> FrontApp? = {
        NSWorkspace.shared.frontmostApplication.flatMap { app in
            app.bundleIdentifier.map { FrontApp(bundleID: $0, name: app.localizedName ?? $0, pid: app.processIdentifier) }
        }
    }
    var now: () -> Date = Date.init
    var windowOf: (pid_t) -> (title: String?, document: URL?) = PickUpService.focusedWindow
    /// What you said you're doing, from the labelled stopwatch.
    var intent: () -> String? = { nil }
    var isLocked: () -> Bool = { (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false }

    private var spot: PickUpSpot?
    /// The app in front before the current one: a call app usually just came forward.
    private var previous: FrontApp?
    private var current: FrontApp?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private(set) var isRunning = false

    func start() {
        guard !isRunning else { return }
        isRunning = true
        let workspace = NSWorkspace.shared.notificationCenter
        let distributed = DistributedNotificationCenter.default()
        add(workspace, NSWorkspace.screensDidSleepNotification) { $0.leave() }
        add(distributed, .init("com.apple.screenIsLocked")) { $0.leave() }
        add(distributed, .init("com.apple.screenIsUnlocked")) { $0.come() }
        add(workspace, NSWorkspace.screensDidWakeNotification) { $0.woke() }
        add(workspace, NSWorkspace.didActivateApplicationNotification) { $0.appActivated() }
        current = frontApp()
    }

    func stop() {
        for (center, token) in observers { center.removeObserver(token) }
        observers = []
        isRunning = false
        spot = nil
    }

    /// A call is starting or ending: the same as stepping away and back. `app` is the call's own
    /// app, which is never what you were doing.
    func callChanged(active: Bool, app: String? = nil) {
        guard isRunning else { return }
        active ? leave(skipping: app) : come()
    }

    private func add(_ center: NotificationCenter, _ name: Notification.Name, _ action: @escaping @Sendable @MainActor (PickUpService) -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { action(self) } }
        }
        observers.append((center, token))
    }

    func appActivated() {
        let front = frontApp()
        guard front != current else { return }
        previous = current
        current = front
    }

    func leave(skipping callApp: String? = nil) {
        // The first thing that pulled you away counts; locking after the display slept doesn't move it.
        guard spot == nil, var app = frontApp() else { return }
        if app.bundleID == callApp, let previous { app = previous }
        guard app.bundleID != callApp,
              PickUpPolicy.isWorthRemembering(bundleID: app.bundleID, ownBundleID: Bundle.main.bundleIdentifier) else { return }
        let window = windowOf(app.pid)
        spot = PickUpSpot(app: app.name, bundleID: app.bundleID, title: window.title, document: window.document,
                          intent: intent(), left: now())
    }

    /// Waking onto the lock screen isn't coming back yet; unlocking is.
    func woke() {
        if !isLocked() { come() }
    }

    func come() {
        guard let spot else { return }
        self.spot = nil
        if PickUpPolicy.shouldOffer(spot, now: now(), frontmostBundleID: frontApp()?.bundleID) {
            onReturn?(spot)
        }
    }

    /// Back to it: the document if there was one, else the app.
    static func resume(_ spot: PickUpSpot) {
        let workspace = NSWorkspace.shared
        guard let appURL = workspace.urlForApplication(withBundleIdentifier: spot.bundleID) else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        if let document = spot.document, FileManager.default.fileExists(atPath: document.path) {
            workspace.open([document], withApplicationAt: appURL, configuration: configuration)
        } else {
            workspace.openApplication(at: appURL, configuration: configuration)
        }
    }

    nonisolated static func focusedWindow(of pid: pid_t) -> (title: String?, document: URL?) {
        guard AXIsProcessTrusted() else { return (nil, nil) }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.1)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return (nil, nil) }
        let window = unsafeDowncast(value, to: AXUIElement.self)
        func string(_ attribute: String) -> String? {
            var result: CFTypeRef?
            return AXUIElementCopyAttributeValue(window, attribute as CFString, &result) == .success ? result as? String : nil
        }
        let document = string(kAXDocumentAttribute).flatMap(URL.init(string:)).flatMap { $0.isFileURL ? $0 : nil }
        return (string(kAXTitleAttribute), document)
    }
}
