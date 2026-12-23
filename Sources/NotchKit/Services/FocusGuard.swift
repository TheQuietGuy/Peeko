import AppKit

/// During a focus session, hides the apps you picked as soon as they come forward. Nothing is
/// quit, and "Open anyway" lets one through until the session ends.
@MainActor
final class FocusGuard {
    /// The apps to keep hidden right now; empty outside a focus session.
    var hidden: () -> [String] = { [] }
    var onHide: ((_ name: String, _ id: String) -> Void)?
    private(set) var allowed: Set<String> = []
    private var observer: NSObjectProtocol?

    func start() {
        guard observer == nil else { return }
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let pid = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
            MainActor.assumeIsolated {
                if let pid, let app = NSRunningApplication(processIdentifier: pid) { self?.check(app) }
            }
        }
    }

    func stop() {
        if let observer { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        observer = nil
    }

    /// A new session: nothing is let through yet, and an app already in front counts.
    func sessionStarted() {
        allowed = []
        if let app = NSWorkspace.shared.frontmostApplication { check(app) }
    }

    func allow(_ id: String) {
        allowed.insert(id)
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    func shouldHide(_ id: String?) -> Bool {
        guard let id, id != Bundle.main.bundleIdentifier else { return false }
        return hidden().contains(id) && !allowed.contains(id)
    }

    private func check(_ app: NSRunningApplication) {
        guard shouldHide(app.bundleIdentifier), let id = app.bundleIdentifier else { return }
        app.hide()
        onHide?(app.localizedName ?? id, id)
        // An app that's still launching can ignore the first request.
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            if app.isActive, self?.shouldHide(id) == true { app.hide() }
        }
    }
}
