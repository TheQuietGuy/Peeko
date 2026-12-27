import SwiftUI

// MARK: Launcher

/// Everything the notch can do as a grid of tiles, each with its ⌃⌥ shortcut on hover: eight to a row,
/// two rows to a page. More tiles make more pages, turned by scrolling or with More on the right.
struct LauncherBody: View {
    let model: IslandModel
    @State private var page: Int? = 0
    @State private var appeared = false
    @Environment(\.notchScale) private var s
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Eight across, so names never truncate.
    nonisolated static let columns = 8
    nonisolated static let rowsPerPage = 2
    /// A name takes the first size that fits its tile. The last fits every name in every theme.
    nonisolated static let nameSizes: [CGFloat] = [11.5, 10.5, 9.5, 8.5, 7.6, 6.9]

    private var selected: [LauncherItem] { model.featureShortcuts }
    private var atCapacity: Bool { selected.count >= SettingsStore.maximumFeatureShortcuts }

    var body: some View {
        let isEditing = model.isEditingShortcuts
        let pages = Self.pages(model.launcherItems)
        let gap = IslandMetrics.Nook.launcherGap * s
        let columns = Array(repeating: GridItem(.flexible(), spacing: gap), count: Self.columns)

        VStack(spacing: 0) {
            GeometryReader { geometry in
                HStack(spacing: 6 * s) {
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(spacing: 0) {
                            ForEach(pages.indices, id: \.self) { index in
                                LazyVGrid(columns: columns, spacing: gap) {
                                    ForEach(Array(pages[index].enumerated()), id: \.element) { order, item in
                                        LauncherTile(
                                            model: model,
                                            item: item,
                                            isEditing: isEditing,
                                            isSelected: selected.contains(item),
                                            atCapacity: atCapacity
                                        )
                                        // Tiles pop in left to right, row by row, as the grid opens.
                                        .scaleEffect(appeared || reduceMotion ? 1 : 0.8)
                                        .opacity(appeared || reduceMotion ? 1 : 0)
                                        .animation(.spring(duration: 0.4, bounce: 0.25).gentle.delay(Double(order) * 0.018), value: appeared)
                                    }
                                }
                                .frame(height: geometry.size.height, alignment: .top)
                                .id(index)
                            }
                        }
                        .scrollTargetLayout()
                    }
                    .scrollTargetBehavior(.paging)
                    .scrollPosition(id: $page)
                    if pages.count > 1 {
                        MoreButton(count: pages.count, current: page ?? 0) { index in
                            withAnimation(.smooth(duration: 0.35).gentle) { page = index }
                        }
                    }
                }
            }
        }
        .animation(.spring(duration: 0.35, bounce: 0.2).gentle, value: isEditing)
        .animation(.spring(duration: 0.35, bounce: 0.2).gentle, value: selected)
        .accessibilityIdentifier("feature-shortcut-editor")
        .onAppear { appeared = true }
    }

    /// Tiles split into pages of sixteen.
    nonisolated static func pages(_ items: [LauncherItem]) -> [[LauncherItem]] {
        let size = columns * rowsPerPage
        return stride(from: 0, to: max(items.count, 1), by: size).map { Array(items[$0..<min($0 + size, items.count)]) }
    }
}

/// Turns the page, named so it's plain there's more: a tall button on the grid's right edge.
private struct MoreButton: View {
    let count: Int
    let current: Int
    let select: (Int) -> Void
    @State private var isHovering = false
    @Environment(\.notchScale) private var s

    var body: some View {
        let isLast = current >= count - 1
        Button { select(isLast ? 0 : current + 1) } label: {
            VStack(spacing: 5 * s) {
                Image(systemName: isLast ? "chevron.up" : "chevron.down").notchFont(12 * s, weight: .semibold)
                Text(isLast ? "Back" : "More").notchFont(11 * s, weight: .medium).fixedSize()
            }
            .foregroundStyle(.white.opacity(isHovering ? 1 : 0.7))
            .frame(width: 34 * s)
            .frame(maxHeight: .infinity)
            .background(NotchStyle.card(s).fill(isHovering ? NotchStyle.cardHover : .clear))
            .contentShape(NotchStyle.card(s))
        }
        .buttonStyle(PressableButtonStyle())
        .onHover { isHovering = $0 }
        .accessibilityLabel(Text(isLast ? "Back to the first tools" : "More tools"))
    }
}

/// One feature: its icon, its name, and under the pointer its shortcut in small grey type.
struct LauncherTile: View {
    let model: IslandModel
    let item: LauncherItem
    var isEditing: Bool = false
    var isSelected: Bool = false
    var atCapacity: Bool = false

    @State private var isHovering = false
    @Environment(\.notchScale) private var s

    var body: some View {
        let live = model.isLive(item)
        Group {
            VStack(spacing: 0) {
                Image(systemName: Self.symbol(item, live: live))
                    .notchFont(19 * s, weight: .regular)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Self.tint(item))
                    .frame(height: 24 * s)
                // Fixed sizes to pick from, not minimumScaleFactor: that lays the name out again
                // on every frame of the hover fade, half of what moving over the grid cost.
                ViewThatFits(in: .horizontal) {
                    ForEach(LauncherBody.nameSizes, id: \.self) { size in
                        Text(item.gridTitle)
                            .notchFont(size * s, weight: .medium)
                            .lineLimit(1)
                    }
                }
                .foregroundStyle(.white.opacity(0.92))
                .padding(.top, 7 * s)
                if model.settings.keyboardShortcutsEnabled {
                    Text(item.shortcutLabel)
                        .notchFont(9.5 * s, weight: .regular)
                        .kerning(0.5 * s)
                        .foregroundStyle(Color.white.opacity(0.38))
                        .padding(.top, 2 * s)
                        // On hover only: fourteen key combos at once read as noise.
                        .opacity(isHovering ? 1 : 0)
                }
            }
            .padding(.horizontal, 1.5 * s)
            .frame(maxWidth: .infinity)
            .frame(height: IslandMetrics.Nook.launcherTile * s)
            .background(NotchStyle.card(s).fill(isHovering ? NotchStyle.cardHover : NotchStyle.cardFill))
            .overlay(alignment: .topTrailing) {
                if isEditing {
                    // Ticked: already beside Home. Plus: room to add it.
                    if isSelected || !atCapacity {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "plus.circle.fill")
                            .notchFont(15 * s, weight: .semibold)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, NotchColor.blue)
                            .padding(6 * s)
                    }
                } else if live {
                    // On right now: music playing, a timer running, kept awake.
                    Circle()
                        .fill(Self.tint(item))
                        .frame(width: 6 * s, height: 6 * s)
                        .padding(9 * s)
                }
            }
            .opacity(isEditing && atCapacity && !isSelected ? 0.5 : 1)
            .contentShape(NotchStyle.card(s))
            .animation(.easeOut(duration: 0.15), value: isHovering)
        }
        // Click to open (or, while editing, add or remove); Edit at the top, or holding
        // any tile, starts editing the shortcuts beside Home.
        .modifier(ClickNotHold(onHold: startEditing, onClick: activate))
        .onHover { isHovering = $0 }
        .help(isEditing
              ? (isSelected ? "Remove \(item.title) from the shortcuts" : (atCapacity ? "Remove a shortcut before adding another" : "Add \(item.title) beside Home"))
              : Self.help(item, live: live))
        .contextMenu {
            Button("Open \(item.title)") { model.open(item) }
            if isSelected {
                Button("Remove from Beside Home") { model.settings.removeFeatureShortcut(item) }
            } else {
                Button("Keep Beside Home") { model.addFeatureShortcut(item) }.disabled(atCapacity)
            }
        }
        .accessibilityLabel(Text(item.title))
        .accessibilityValue(Text(isEditing ? (isSelected ? "In shortcuts" : "") : (live ? "On" : "")))
    }

    private func startEditing() {
        guard !isEditing else { return }
        model.isEditingShortcuts = true
        Haptics.perform(enabled: model.settings.hapticsEnabled)
    }

    /// Opens the feature, or while editing adds it to the shortcuts or takes it off.
    private func activate() {
        guard isEditing else {
            model.open(item)
            return
        }
        if isSelected {
            model.settings.removeFeatureShortcut(item)
        } else if !model.addFeatureShortcut(item) {
            return
        }
        Haptics.perform(enabled: model.settings.hapticsEnabled)
    }

    static func symbol(_ item: LauncherItem, live: Bool) -> String {
        item == .keepAwake && live ? "cup.and.heat.waves.fill" : item.symbolName
    }

    static func tint(_ item: LauncherItem) -> Color {
        switch item {
        case .nowPlaying: Color(red: 1, green: 0.27, blue: 0.4)
        case .timer, .stopwatch: NotchColor.orange
        case .calendar: NotchColor.red
        case .reminders: NotchColor.blue
        case .keepAwake: NotchColor.yellow
        case .stats: NotchColor.green
        case .weather: NotchColor.blue
        case .colors: Color(red: 0.75, green: 0.45, blue: 1)
        case .countdowns: NotchColor.yellow
        case .aiUsage: NotchColor.orange
        case .arcade: NeonPalette.pink
        case .prompter: NeonPalette.cyan
        case .studio: NeonPalette.violet
        case .visualizer: NeonPalette.pink
        case .voiceMemo: NotchColor.red
        case .cleaning: NeonPalette.cyan
        case .ask: NotchColor.lilac
        case .captions: NotchColor.yellow
        case .inbox: NotchColor.red
        case .arrange, .grab: NotchColor.blue
        default: .white
        }
    }

    static func help(_ item: LauncherItem, live: Bool) -> String {
        switch item {
        case .keepAwake: live ? String(localized: "Your Mac won't sleep. Click to turn off.") : String(localized: "Stop your Mac from going to sleep")
        case .cleaning: String(localized: "Lock the keyboard for a minute so you can wipe it. The power button still works.")
        case .stats: String(localized: "CPU, memory, GPU, battery, network and the busiest apps")
        case .ask: String(localized: "Type a sum, a timer, a tool, an app or a question")
        case .captions: String(localized: "Read what your Mac is playing, or what's said around you")
        case .inbox: String(localized: "Notifications you may have missed, and cards from your scripts")
        case .grab: String(localized: "Drag over part of the screen to keep a picture of it")
        case .arrange: String(localized: "Put the window you're using in a half, a quarter or a third of the screen")
        case .appVolume: String(localized: "Turn one app down or mute it")
        case .aiUsage: live ? String(localized: "AI agent usage is showing in the notch. Click to turn off.") : String(localized: "Show AI agent usage in the notch")
        default: ""
        }
    }
}

// MARK: Reminders

/// Today's to-dos. Click the circle to tick one off.
struct RemindersPanelBody: View {
    let model: IslandModel
    @Environment(\.notchScale) private var s

    var body: some View {
        let reminders = model.reminders
        switch reminders.access {
        case .notAsked:
            ConnectPrompt(text: "See today's to-dos from Reminders here.", button: "Connect Reminders", tint: NotchColor.blue) {
                reminders.requestAccess()
            }
        case .denied:
            ConnectPrompt(text: "Reminders access is off for Peeko.", button: "Open Settings", tint: .white) {
                reminders.openPrivacySettings()
            }
        case .granted:
            if reminders.items.isEmpty {
                VStack(spacing: 6 * s) {
                    Image(systemName: "checkmark.circle")
                        .notchFont(20 * s, weight: .medium)
                    Text("Nothing left for today")
                        .notchFont(12 * s, weight: .medium)
                }
                .foregroundStyle(NotchColor.secondaryText)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(alignment: .top, spacing: 12 * s) {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 2 * s) {
                            ForEach(reminders.items) { item in
                                ReminderRow(item: item) {
                                    withAnimation(.spring(duration: 0.35, bounce: 0.2).gentle) { reminders.complete(item) }
                                    Haptics.perform(enabled: model.settings.hapticsEnabled)
                                }
                                .transition(.opacity.combined(with: .move(edge: .leading)))
                            }
                        }
                    }
                    Button("Open Reminders") {
                        reminders.openRemindersApp()
                        model.collapse()
                    }
                    .buttonStyle(ChipButtonStyle(tint: .white, scale: s))
                    .fixedSize()
                }
            }
        }
    }
}

struct ReminderRow: View {
    let item: ReminderItem
    let complete: () -> Void
    @State private var isDone = false
    @Environment(\.notchScale) private var s

    var body: some View {
        HStack(spacing: 10 * s) {
            Button {
                isDone = true
                complete()
            } label: {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    .notchFont(16 * s, weight: .regular)
                    .foregroundStyle(NotchColor.accent(item.color))
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: isDone)
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel(Text("Complete \(item.title)"))
            Text(item.title)
                .notchFont(13 * s, weight: .medium)
                .foregroundStyle(.white)
                .lineLimit(1)
            Spacer(minLength: 8 * s)
            TimelineView(.everyMinute) { context in
                if let label = ReminderRules.label(for: item, at: context.date) {
                    Text(label)
                        .notchFont(11 * s, weight: .medium)
                        .foregroundStyle(label == String(localized: "Overdue") ? NotchColor.red : NotchColor.secondaryText)
                }
            }
        }
        .frame(height: 26 * s)
    }
}

/// A line of text and a button, for features that need a permission first.
struct ConnectPrompt: View {
    let text: LocalizedStringKey
    let button: LocalizedStringKey
    let tint: Color
    let action: () -> Void
    @Environment(\.notchScale) private var s

    var body: some View {
        VStack(spacing: 10 * s) {
            Text(text)
                .notchFont(13 * s, weight: .medium)
                .foregroundStyle(NotchColor.secondaryText)
            Button(button, action: action)
                .buttonStyle(ChipButtonStyle(tint: tint, scale: s))
                .fixedSize()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
