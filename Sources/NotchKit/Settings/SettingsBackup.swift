import AppKit
import UniformTypeIdentifiers

/// Settings as a file, to keep or move to another Mac. Only switches and choices: no notes,
/// clips, history, tokens or passwords, and nothing that adds hooks to other apps.
enum SettingsBackup {
    private static let prefixes = ["shape.", "behavior.", "general.", "activity.", "alert.", "alerts.", "home.", "nowPlaying.", "timer.", "clipboard.limit",
                                   "aiUsage.enabled", "aiUsage.showHomeWidget", "aiUsage.inNotch"]
    private static let left = ["activity.agentApprovals", "activity.agentApprovalKinds", "activity.lyrics.offsets", "activity.lyrics.hidden",
                               "nowPlaying.recentApps", "timer.focusLog"]

    static func isIncluded(_ key: String) -> Bool {
        prefixes.contains { key.hasPrefix($0) } && !left.contains(key)
    }

    static func export(from defaults: UserDefaults) throws -> Data {
        let values = defaults.dictionaryRepresentation().filter { isIncluded($0.key) }
        return try PropertyListSerialization.data(fromPropertyList: ["PeekoSettings": 1, "values": values], format: .xml, options: 0)
    }

    /// Takes the settings Peeko knows and ignores the rest. Odd values are harmless:
    /// `SettingsStore` checks every one as it reads it. False if this isn't a Peeko settings file.
    static func restore(_ data: Data, into defaults: UserDefaults) -> Bool {
        guard let file = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              file["PeekoSettings"] != nil, let values = file["values"] as? [String: Any] else { return false }
        for (key, value) in values where isIncluded(key) { defaults.set(value, forKey: key) }
        return true
    }

    @MainActor
    static func save(_ defaults: UserDefaults) throws {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Peeko Settings.plist"
        panel.allowedContentTypes = [.propertyList]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try export(from: defaults).write(to: url, options: .atomic)
    }

    /// Picks a file and, after asking, uses it and reopens Peeko. False if the file is no good.
    @MainActor
    static func open(into defaults: UserDefaults) throws -> Bool {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.propertyList]
        guard panel.runModal() == .OK, let url = panel.url else { return true }
        let data = try Data(contentsOf: url)
        let alert = NSAlert()
        alert.messageText = String(localized: "Use these settings?")
        alert.informativeText = String(localized: "They replace the ones you have now, and Peeko reopens. Notes, clips and files stay as they are.")
        alert.addButton(withTitle: String(localized: "Use and Reopen"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return true }
        guard restore(data, into: defaults) else { return false }
        AppRename.reopen(Bundle.main.bundleURL)
        return true
    }
}
