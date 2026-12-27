import Foundation

/// A notification banner macOS showed, as Peeko read it.
public struct InboxItem: Equatable, Sendable, Identifiable {
    /// The banner's own id, so the same one isn't kept twice.
    public var id: String
    public var app: String
    public var title: String
    public var body: String
    public var at: Date

    /// `description` is what VoiceOver would say: "App, Title, Subtitle, Body". The app's name is
    /// only there, so it's what comes before the title.
    public init?(id: String, description: String, title: String?, subtitle: String?, body: String?, at: Date) {
        let title = title ?? "", body = [subtitle, body].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        guard !id.isEmpty, !(title.isEmpty && body.isEmpty) else { return nil }
        let start = [title, subtitle ?? "", body].first { !$0.isEmpty } ?? ""
        let app = description.range(of: ", " + start).map { String(description[..<$0.lowerBound]) }
            ?? description.components(separatedBy: ", ").first ?? ""
        self.id = id
        self.app = app
        self.title = title.isEmpty ? app : title
        self.body = String(body.prefix(500))
        self.at = at
    }
}
