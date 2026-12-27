import Foundation
import Observation

/// Watches the cards folder. Reads at most 16 small files, never follows links, never runs anything.
@MainActor
@Observable
public final class ScriptCards {
    /// Newest first.
    public private(set) var cards: [ScriptCard] = []
    /// The newest card still going, for beside the camera. Worked out at each look, so a card nobody updates leaves on time.
    public private(set) var running: ScriptCard?
    /// A card's state just turned to done or failed.
    @ObservationIgnored public var onFinish: ((ScriptCard) -> Void)?
    @ObservationIgnored public let folder: URL
    @ObservationIgnored private var source: (any DispatchSourceFileSystemObject)?
    @ObservationIgnored private var poll: Task<Void, Never>?
    @ObservationIgnored private var isFirstRead = true

    nonisolated public static var defaultFolder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Peeko/Cards", isDirectory: true)
    }

    public init(folder: URL = ScriptCards.defaultFolder) { self.folder = folder }

    public func start() {
        guard source == nil else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let descriptor = open(folder.path, O_EVTONLY)
        guard descriptor >= 0 else { return }
        // Files coming and going; a file written over in place needs the slow look below.
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.read() } }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        self.source = source
        isFirstRead = true
        read()
    }

    public func stop() {
        source?.cancel()
        source = nil
        poll?.cancel()
        poll = nil
        cards = []
        running = nil
    }

    private func findRunning() {
        let now = Date(), found = cards.first { $0.isRunning(at: now) }
        if found != running { running = found }
    }

    func read() {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)) ?? []
        let known = files.filter { $0.pathExtension == "json" }.compactMap { url -> (URL, Date)? in
            var url = url
            url.removeAllCachedResourceValues()
            guard let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true, values.isSymbolicLink != true,
                  (values.fileSize ?? .max) <= ScriptCard.maximumBytes else { return nil }
            return (url, values.contentModificationDate ?? .distantPast)
        }
        .sorted { $0.1 > $1.1 }.prefix(ScriptCard.maximumCards)
        let old = Dictionary(uniqueKeysWithValues: cards.map { ($0.id, $0) })
        let new = known.compactMap { url, date -> ScriptCard? in
            let id = url.lastPathComponent
            if let same = old[id], same.updated == date { return same }
            // Half-written: keep what was there until the next look.
            return (try? Data(contentsOf: url)).flatMap { ScriptCard(id: id, json: $0, updated: date) } ?? old[id]
        }
        if new != cards { cards = new }
        findRunning()
        // Cards already finished when Peeko starts are old news.
        if !isFirstRead { for card in new where card.outcome != nil && old[card.id]?.outcome != card.outcome { onFinish?(card) } }
        isFirstRead = false
        if new.isEmpty {
            poll?.cancel()
            poll = nil
        } else if poll == nil, source != nil {
            poll = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(2), tolerance: .seconds(0.5))
                    guard !Task.isCancelled, let self else { return }
                    self.read()
                }
            }
        }
    }

    /// The card's cross: its file goes to the Trash, not gone for good.
    public func remove(_ card: ScriptCard) {
        try? FileManager.default.trashItem(at: folder.appendingPathComponent(card.id), resultingItemURL: nil)
        read()
    }

    /// Writes an example, so there's something to look at and copy.
    public func addExample() {
        let json = ##"{"title": "Hello from a script", "detail": "Edit this file to change the card", "progress": 0.4, "symbol": "wand.and.stars", "color": "#0A84FF"}"##
        try? Data(json.utf8).write(to: folder.appendingPathComponent("example.json"), options: .atomic)
        read()
    }

    #if DEBUG
    func pretend(_ cards: [ScriptCard]) { self.cards = cards; findRunning() }
    #endif
}
