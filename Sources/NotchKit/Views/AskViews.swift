import SwiftUI

/// Ask: type anything. What Peeko can do with it is listed as you type; Return does the first.
struct AskPanelBody: View {
    let model: IslandModel
    @State private var picked = 0
    @FocusState private var focused: Bool
    @Environment(\.notchScale) private var s
    @Environment(\.brutal) private var brutal

    var body: some View {
        let ask = model.ask
        let offers = AskEngine.offers(for: ask.query, tools: model.launcherItems.filter { $0 != .ask }, apps: ask.apps,
                                      clips: model.settings.clipboardEnabled ? model.clipboard.history.entries : [],
                                      files: model.settings.trayEnabled ? model.tray.files.map { URL(fileURLWithPath: $0.path) } : [])
        VStack(spacing: NotchStyle.gap * s) {
            bar(offers)
            if let answer = ask.answer {
                AnswerCard(model: model, text: answer)
            } else if offers.isEmpty {
                AskStart(model: model)
            } else {
                VStack(spacing: 2 * s) {
                    ForEach(Array(offers.enumerated()), id: \.offset) { index, offer in
                        OfferRow(offer: offer, isPicked: index == min(picked, offers.count - 1)) { model.run(offer) }
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .onAppear { focused = true }
        .onDisappear { ask.close() }
        .onChange(of: ask.query) { picked = 0 }
    }

    private func bar(_ offers: [AskOffer]) -> some View {
        @Bindable var ask = model.ask
        return HStack(spacing: 8 * s) {
            Image(systemName: "sparkle.magnifyingglass")
                .notchFont(14 * s, weight: .medium)
                .foregroundStyle(NotchColor.secondaryText)
            TextField("Ask", text: $ask.query, prompt: Text("A sum, 10 min timer, 5 km in miles, an app, a question…"))
                .textFieldStyle(.plain)
                .notchFont(14 * s, weight: .medium)
                .foregroundStyle(.white)
                .focused($focused)
                .onSubmit {
                    if !offers.isEmpty, ask.answer == nil { model.run(offers[min(picked, offers.count - 1)]) }
                    focused = true
                }
                .onKeyPress(.downArrow) { picked = min(picked + 1, max(offers.count - 1, 0)); return .handled }
                .onKeyPress(.upArrow) { picked = max(min(picked, offers.count - 1) - 1, 0); return .handled }
                // Escape backs out one step at a time: the answer, the words, the notch.
                .onExitCommand { if ask.answer != nil { ask.close() } else if !ask.query.isEmpty { ask.reset() } else { model.collapse() } }
            if !ask.query.isEmpty {
                Button("Clear") { ask.reset(); focused = true }
                    .buttonStyle(QuickActionStyle(tint: .white, scale: s))
            }
        }
        .padding(.horizontal, 12 * s)
        .frame(height: 38 * s)
        .notchCard(NotchStyle.card(s), brutal: brutal, fill: NotchStyle.cardHover, scale: s)
    }
}

private struct OfferRow: View {
    let offer: AskOffer
    let isPicked: Bool
    let action: () -> Void
    @State private var isHovering = false
    @Environment(\.notchScale) private var s

    var body: some View {
        let look = look
        Button(action: action) {
            HStack(spacing: 10 * s) {
                Group {
                    if case .app(let app) = offer {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path)).resizable().frame(width: 18 * s, height: 18 * s)
                    } else {
                        Image(systemName: look.symbol).notchFont(13 * s, weight: .medium).foregroundStyle(look.tint)
                    }
                }
                .frame(width: 20 * s)
                Text(look.title)
                    .notchFont(13 * s, weight: .medium)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer(minLength: 8 * s)
                Text(look.action)
                    .notchFont(11 * s, weight: .medium)
                    .foregroundStyle(NotchColor.secondaryText)
                    .fixedSize()
                if isPicked {
                    Image(systemName: "return").notchFont(10 * s, weight: .semibold).foregroundStyle(NotchColor.secondaryText).accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 10 * s)
            .frame(height: 28 * s)
            .background(RoundedRectangle(cornerRadius: NotchStyle.innerRadius * s, style: .continuous).fill(isPicked || isHovering ? NotchStyle.cardHover : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .onHover { isHovering = $0 }
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }

    private var look: (symbol: String, tint: Color, title: String, action: String) {
        switch offer {
        case .result(let question, let answer): ("equal.circle.fill", NotchColor.green, "\(question) = \(answer)", String(localized: "Copy"))
        case .timer(let seconds): ("timer", NotchColor.orange, String(localized: "Timer for \(Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide)))"), String(localized: "Start"))
        case .focus: ("scope", NotchColor.orange, String(localized: "Focus session"), String(localized: "Start"))
        case .todo(let title): ("checklist", NotchColor.blue, title, String(localized: "Add to-do"))
        case .note(let text): ("note.text", NotchColor.yellow, text, String(localized: "Add to Notes"))
        case .tool(let item): (item.symbolName, LauncherTile.tint(item), item.title, String(localized: "Open tool"))
        case .app(let app): ("app", .white, app.name, String(localized: "Open app"))
        case .clip(let entry): ("doc.on.clipboard", .white, ClipboardHistory.preview(entry.text, limit: 80), String(localized: "Copy again"))
        case .file(let url): ("doc", .white, url.lastPathComponent, String(localized: "Open file"))
        case .grabText: ("text.viewfinder", NotchColor.blue, String(localized: "Copy text from the screen"), String(localized: "Drag over it"))
        case .question(let text): ("sparkles", NotchColor.lilac, text, String(localized: "Ask on this Mac"))
        }
    }
}

/// The model's answer as it's written, with what to do with it.
private struct AnswerCard: View {
    let model: IslandModel
    let text: String
    @State private var copied = false
    @Environment(\.notchScale) private var s
    @Environment(\.brutal) private var brutal

    var body: some View {
        let ask = model.ask
        VStack(alignment: .leading, spacing: 8 * s) {
            ScrollView(.vertical, showsIndicators: false) {
                Group {
                    if text.isEmpty { Text("Thinking…").foregroundStyle(NotchColor.secondaryText) } else { Text(text).textSelection(.enabled) }
                }
                .notchFont(13 * s, weight: .regular)
                .foregroundStyle(.white)
                .lineSpacing(3 * s)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 8 * s) {
                if !ask.isThinking, !ask.failed {
                    Button(copied ? "Copied" : "Copy") { model.copy(text); copied = true }
                        .buttonStyle(QuickActionStyle(tint: NotchColor.green, scale: s))
                }
                Button(ask.isThinking ? "Stop" : "Back") { ask.close() }
                    .buttonStyle(QuickActionStyle(tint: .white, scale: s))
                Spacer(minLength: 0)
                Text("Written by Apple's model on this Mac. It can be wrong.")
                    .notchFont(10 * s, weight: .medium)
                    .foregroundStyle(NotchColor.secondaryText)
                    .lineLimit(1)
            }
        }
        .padding(12 * s)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .notchCard(NotchStyle.card(s), brutal: brutal, scale: s)
        .onChange(of: text) { copied = false }
    }
}

/// Before anything's typed: help with the text you copied last, and your open to-dos.
private struct AskStart: View {
    let model: IslandModel
    @Environment(\.notchScale) private var s
    @Environment(\.brutal) private var brutal

    var body: some View {
        let copied = model.settings.clipboardEnabled ? model.clipboard.history.entries.max { $0.copiedAt < $1.copiedAt }?.text : nil
        let todos = model.todos.items.filter { !$0.isDone }
        VStack(alignment: .leading, spacing: 10 * s) {
            if let notice = model.ask.notice {
                Label(notice, systemImage: "checkmark.circle.fill")
                    .notchFont(12 * s, weight: .semibold)
                    .foregroundStyle(NotchColor.green)
                    .lineLimit(1)
            }
            if let copied, OnDeviceAI.problem == nil {
                VStack(alignment: .leading, spacing: 8 * s) {
                    (Text("You copied: ").foregroundStyle(NotchColor.secondaryText) + Text(ClipboardHistory.preview(copied, limit: 120)).foregroundStyle(.white))
                        .notchFont(12 * s, weight: .medium)
                        .lineLimit(1)
                    HStack(spacing: 6 * s) {
                        ForEach(WritingHelp.allCases) { kind in
                            Button(kind.title) { model.ask.help(kind, with: copied) }
                                .buttonStyle(QuickActionStyle(tint: NotchColor.lilac, scale: s))
                        }
                    }
                }
                .padding(NotchStyle.cardPadding * s)
                .frame(maxWidth: .infinity, alignment: .leading)
                .notchCard(NotchStyle.card(s), brutal: brutal, scale: s)
            }
            if todos.isEmpty {
                Text("Type “todo buy milk” to keep a to-do here, or “note” and some words to add to Notes.")
                    .notchFont(12 * s, weight: .medium)
                    .foregroundStyle(NotchColor.secondaryText)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 2 * s) {
                        ForEach(todos) { item in
                            Button { withAnimation(.snappy(duration: 0.3).gentle) { model.todos.toggle(item.id) } } label: {
                                Label { Text(item.title).foregroundStyle(.white).lineLimit(1) } icon: { Image(systemName: "circle").foregroundStyle(NotchColor.blue) }
                                    .notchFont(12.5 * s, weight: .medium)
                                    .frame(maxWidth: .infinity, minHeight: 22 * s, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text("Complete \(item.title)"))
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
