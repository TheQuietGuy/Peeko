import Foundation

/// Where you were when something pulled you away: the app, its window and, when the app says,
/// the document. Shown when you come back so you can carry on in one click.
public struct PickUpSpot: Equatable, Sendable {
    public var app: String
    public var bundleID: String
    /// The window's title, when Peeko may read it (Accessibility).
    public var title: String?
    /// The open document, when the app reports one.
    public var document: URL?
    /// What you said you were doing (a labelled stopwatch), if anything.
    public var intent: String?
    public var left: Date

    public init(app: String, bundleID: String, title: String? = nil, document: URL? = nil, intent: String? = nil, left: Date) {
        self.intent = intent
        self.app = app
        self.bundleID = bundleID
        self.title = title
        self.document = document
        self.left = left
    }

    /// The document's name, else the window's title, else nothing (the app name says enough).
    public var detail: String? {
        if let document { return document.deletingPathExtension().lastPathComponent }
        guard let title = title?.trimmingCharacters(in: .whitespaces), !title.isEmpty, title != app else { return nil }
        return title
    }
}

public enum PickUpPolicy {
    /// Shorter breaks don't lose the thread; after half a day it's a new day.
    public static let minimumAway: TimeInterval = 5 * 60
    public static let maximumAway: TimeInterval = 12 * 3600

    /// Apps that are never "what you were doing".
    static let ignored: Set<String> = ["com.apple.loginwindow", "com.apple.ScreenSaver.Engine", "com.apple.finder",
                                       "com.apple.systempreferences", "com.apple.dock"]

    public static func isWorthRemembering(bundleID: String?, ownBundleID: String?) -> Bool {
        guard let bundleID, !bundleID.isEmpty, bundleID != ownBundleID else { return false }
        return !ignored.contains(bundleID)
    }

    /// Offer to go back only after a real break, and only if that app isn't already in front.
    public static func shouldOffer(_ spot: PickUpSpot, now: Date, frontmostBundleID: String?) -> Bool {
        let away = now.timeIntervalSince(spot.left)
        return away >= minimumAway && away <= maximumAway && frontmostBundleID != spot.bundleID
    }

    /// "14 min ago", "2 h ago".
    public static func awayText(_ seconds: TimeInterval) -> String {
        let minutes = max(1, Int(seconds / 60))
        return minutes < 60 ? String(localized: "\(minutes) min ago") : String(localized: "\(minutes / 60) h ago")
    }
}
