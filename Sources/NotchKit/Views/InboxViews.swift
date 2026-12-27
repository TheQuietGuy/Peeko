import AppKit
import SwiftUI

/// Inbox: notifications you may have missed on the left, cards from your scripts on the right.
struct InboxPanelBody: View {
    let model: IslandModel
    @State private var isAsking = false
    @Environment(\.notchScale) private var s

    var body: some View {
        HStack(alignment: .top, spacing: NotchStyle.gap * s) {
            notifications
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            if model.settings.cardsEnabled {
                CardsColumn(cards: model.cards)
                    .frame(width: 196 * s)
                    .frame(maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .onAppear { model.inbox.markRead() }
        .onChange(of: model.inbox.unread) { model.inbox.markRead() }
    }

    @ViewBuilder private var notifications: some View {
        let inbox = model.inbox
        if !model.settings.inboxEnabled {
            ConnectPrompt(text: "Keep notifications here after their banner goes. They stay in memory on this Mac until you clear them or quit.",
                          button: "Turn On", tint: NotchColor.blue) {
                model.settings.inboxEnabled = true
            }
        } else if !NotificationInbox.hasAccess {
            ConnectPrompt(text: "To read banners, Peeko needs Accessibility access. Then open this page again.", button: "Allow…", tint: NotchColor.blue) {
                AccessibilityAccess.ask()
            }
        } else if inbox.items.isEmpty {
            Text("Nothing yet. New notifications stay here after their banner goes. Ones silenced by Focus never show a banner, so they aren't kept.")
                .notchFont(12 * s, weight: .medium)
                .foregroundStyle(NotchColor.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16 * s)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 6 * s) {
                HStack {
                    SectionHeader(symbol: "bell.fill", tint: NotchColor.red, title: "Notifications")
                    Spacer()
                    Button("Clear all") { withAnimation(.snappy(duration: 0.3).gentle) { inbox.clear() } }
                        .buttonStyle(QuickActionStyle(tint: .white, scale: s))
                }
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 6 * s) {
                        ForEach(inbox.items) { item in
                            InboxRow(item: item, open: { open(item) }, remove: { withAnimation(.snappy(duration: 0.3).gentle) { inbox.remove(item.id) } })
                        }
                    }
                }
            }
        }
    }

    private func open(_ item: InboxItem) {
        guard let url = AppIcons.url(named: item.app) else { NSSound.beep(); return }
        model.collapse()
        NSWorkspace.shared.open(url)
    }
}

enum AccessibilityAccess {
    /// macOS's own question the first time, and its settings page after that.
    @MainActor static func ask() {
        DocumentWindowDrag.requestAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(url) }
    }
}

/// Finds an app by the name a banner gives.
@MainActor
private enum AppIcons {
    private static var known: [String: URL?] = [:]

    static func url(named name: String) -> URL? {
        if let hit = known[name] { return hit }
        let found = NSWorkspace.shared.runningApplications.first { $0.localizedName == name }?.bundleURL ?? AskApp.installed().first { $0.name == name }?.url
        known[name] = .some(found)
        return found
    }
}

private struct InboxRow: View {
    let item: InboxItem
    let open: () -> Void
    let remove: () -> Void
    @State private var isHovering = false
    @Environment(\.notchScale) private var s
    @Environment(\.brutal) private var brutal

    var body: some View {
        HStack(alignment: .top, spacing: 9 * s) {
            AppIconView(icon: AppIcons.url(named: item.app).map { NSWorkspace.shared.icon(forFile: $0.path) }, symbol: "bell.fill", tint: .white, size: 22 * s)
            VStack(alignment: .leading, spacing: 1 * s) {
                HStack(spacing: 6 * s) {
                    Text(item.title).notchFont(12.5 * s, weight: .semibold).foregroundStyle(.white).lineLimit(1)
                    Spacer(minLength: 0)
                    if isHovering {
                        Button(action: remove) { Image(systemName: "xmark").notchFont(9 * s, weight: .bold).foregroundStyle(.white).frame(width: 16 * s, height: 16 * s) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text("Remove"))
                    } else {
                        Text(item.at, format: .dateTime.hour().minute()).notchFont(10 * s, weight: .medium).foregroundStyle(NotchColor.secondaryText)
                    }
                }
                if !item.body.isEmpty {
                    Text(item.body).notchFont(11.5 * s, weight: .regular).foregroundStyle(NotchColor.secondaryText).lineLimit(2)
                }
            }
        }
        .padding(8 * s)
        .notchCard(NotchStyle.card(s), brutal: brutal, fill: isHovering ? NotchStyle.cardHover : NotchStyle.cardFill, scale: s)
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
        .onHover { isHovering = $0 }
        .help("Open \(item.app)")
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: Text("Remove"), remove)
    }
}

extension ScriptCard {
    static let fallbackSymbol = "bolt.fill"
    /// Its symbol, if macOS has one by that name.
    var symbolName: String { NSImage(systemSymbolName: symbol, accessibilityDescription: nil) == nil ? Self.fallbackSymbol : symbol }
}

private struct CardsColumn: View {
    let cards: ScriptCards
    @Environment(\.notchScale) private var s

    var body: some View {
        VStack(alignment: .leading, spacing: 6 * s) {
            SectionHeader(symbol: "bolt.fill", tint: NotchColor.blue, title: "Script cards")
                .frame(height: 26 * s)
            if cards.cards.isEmpty {
                Text("A script can show its progress here and beside the camera by writing a small JSON file.")
                    .notchFont(11.5 * s, weight: .medium)
                    .foregroundStyle(NotchColor.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6 * s) {
                    Button("Add example") { cards.addExample() }
                        .buttonStyle(QuickActionStyle(tint: NotchColor.blue, scale: s))
                    Button("Open folder") { NSWorkspace.shared.open(cards.folder) }
                        .buttonStyle(QuickActionStyle(tint: .white, scale: s))
                }
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 6 * s) { ForEach(cards.cards) { ScriptCardView(card: $0) { cards.remove($0) } } }
                }
            }
        }
    }
}

private struct ScriptCardView: View {
    let card: ScriptCard
    let remove: (ScriptCard) -> Void
    @State private var isHovering = false
    @Environment(\.notchScale) private var s
    @Environment(\.brutal) private var brutal

    var body: some View {
        let tint = card.outcome == .failed ? NotchColor.red : card.outcome == .done ? NotchColor.green : card.color?.color ?? NotchColor.blue
        TimelineView(.everyMinute) { context in
            VStack(alignment: .leading, spacing: 4 * s) {
                HStack(spacing: 6 * s) {
                    Image(systemName: card.outcome == .failed ? "exclamationmark.circle.fill" : card.outcome == .done ? "checkmark.circle.fill" : card.symbolName)
                        .foregroundStyle(tint)
                    Text(card.title).foregroundStyle(.white).lineLimit(1)
                    Spacer(minLength: 0)
                    if isHovering {
                        Button { remove(card) } label: { Image(systemName: "xmark").notchFont(9 * s, weight: .bold).foregroundStyle(.white).frame(width: 16 * s, height: 16 * s) }
                            .buttonStyle(.plain)
                            .help("Moves the card's file to the Trash")
                            .accessibilityLabel(Text("Remove"))
                    }
                }
                .notchFont(12 * s, weight: .semibold)
                if !card.detail.isEmpty {
                    Text(card.detail).notchFont(11 * s, weight: .regular).foregroundStyle(NotchColor.secondaryText).lineLimit(2)
                }
                if let progress = card.progress, card.outcome == nil {
                    Capsule().fill(Color.white.opacity(0.14)).frame(height: 4 * s)
                        .overlay(alignment: .leading) { GeometryReader { Capsule().fill(tint).frame(width: $0.size.width * progress) } }
                        .animation(.smooth(duration: 0.4).gentle, value: progress)
                        .accessibilityElement()
                        .accessibilityLabel(Text("Progress"))
                        .accessibilityValue(Text("\(Int((progress * 100).rounded())) percent"))
                }
            }
            .padding(9 * s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .notchCard(NotchStyle.card(s), brutal: brutal, fill: isHovering ? NotchStyle.cardHover : NotchStyle.cardFill, scale: s)
            .opacity(card.isStale(at: context.date) ? 0.55 : 1)
        }
        .contentShape(Rectangle())
        .onTapGesture { if let link = card.link { NSWorkspace.shared.open(link) } }
        .onHover { isHovering = $0 }
        .help(card.link.map { "Open \($0.host ?? "")" } ?? card.detail)
    }
}
