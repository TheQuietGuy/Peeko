import SwiftUI
import UniformTypeIdentifiers

// Home, its tabs (Tray, Clipboard, Notes, Mirror) and its panels (Timer, Calendar) share one
// fixed-size nook (IslandMetrics.Nook): wide and short, widgets side by side. The header sits
// in the strip beside the camera: tabs, or a back button and title for a panel.

// MARK: Container

struct NookContainer<Content: View>: View {
    let model: IslandModel
    let tab: HomeTab
    /// Width of the camera in the middle of the strip.
    let cameraGap: CGFloat
    /// Height of the strip beside the camera.
    let stripHeight: CGFloat
    @ViewBuilder var content: Content
    @Environment(\.notchScale) private var s

    var body: some View {
        VStack(spacing: 0) {
            // Each side of the camera gets exactly half of what's left, so nothing can slide
            // under the camera however many tabs are on.
            HStack(spacing: 0) {
                // One bar everywhere: Home, the shortcuts, and whatever's open, named. Panels
                // used to swap it for a back button; now you always see where you are and
                // can jump anywhere in one click. Names drop to icons if they don't fit.
                ViewThatFits(in: .horizontal) {
                    FeatureShortcutBar(model: model, selectedTab: tab, showsName: true)
                    FeatureShortcutBar(model: model, selectedTab: tab, showsName: false)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Color.clear
                    .frame(width: cameraGap + 12 * s)
                HStack(spacing: 4 * s) {
                    if model.isEditingShortcuts {
                        // How many are picked, so the limit is clear before it's hit.
                        Text("\(model.featureShortcuts.count) of \(SettingsStore.maximumFeatureShortcuts)")
                            .notchFont(11 * s, weight: .medium)
                            .foregroundStyle(NotchColor.secondaryText)
                            .padding(.trailing, 4 * s)
                            .help("Click features to add them beside Home, or a ticked one to remove it")
                        DoneButton { model.isEditingShortcuts = false }
                            .accessibilityLabel(Text("Done editing shortcuts"))
                    } else {
                        if let visiting = Self.visiting(tab, model: model) {
                            Text(visiting.shortTitle)
                                .notchFont(12 * s, weight: .bold)
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .padding(.trailing, 4 * s)
                                .transition(.opacity)
                        }
                        if let current = tab.liveActivity {
                            ActivitySwitcher(model: model, current: current)
                        }
                        UpdatePill(model: model)
                        if tab == .launcher {
                            Button("Edit") { model.isEditingShortcuts = true }
                                .buttonStyle(StripButtonStyle())
                                .help("Pick the tools that sit beside Home")
                        }
                        if tab == .home {
                            Button("Ask") { model.showTab(.ask) }
                                .buttonStyle(StripButtonStyle())
                                .help("Type a sum, a timer, a tool, an app or a question")
                        }
                        // Named wherever there's room: on Home and the tools beside it.
                        LauncherButton(model: model, isOpen: tab == .launcher, showsName: Self.visiting(tab, model: model) == nil)
                        SettingsButton(model: model)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .frame(height: stripHeight)
            .padding(.bottom, IslandMetrics.notchContentGap)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.top, (IslandMetrics.Nook.bodyTopInset * s).rounded())
        }
        .padding(.horizontal, 20 * s)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// A view opened from the grid that has no shortcut beside Home: its name goes on the
    /// right of the strip so you always know where you are.
    static func visiting(_ tab: HomeTab, model: IslandModel) -> LauncherItem? {
        guard let item = LauncherItem.forTab(tab, stopwatch: model.timerPanelMode == .stopwatch),
              !model.featureShortcuts.contains(item) else { return nil }
        return item
    }
}

/// Back to Home, drawn the way macOS draws toolbar back buttons: a plain chevron that gets a soft
/// round highlight under the pointer. Used on panels and on every activity's expanded view.
struct BackToHomeButton: View {
    let model: IslandModel
    /// What going back does, when it's more than opening Home.
    var action: (() -> Void)?
    @State private var isHovering = false
    @Environment(\.notchScale) private var s

    var body: some View {
        Button {
            if let action { action() } else { model.showTab(.home) }
        } label: {
            Image(systemName: "chevron.backward")
                .notchFont(13 * s, weight: .semibold)
                .foregroundStyle(.white.opacity(isHovering ? 1 : 0.85))
                .frame(width: 24 * s, height: 24 * s)
                .background(Circle().fill(Color.white.opacity(isHovering ? 0.14 : 0)))
                .contentShape(Circle())
                .animation(.easeOut(duration: 0.15), value: isHovering)
        }
        .buttonStyle(PressableButtonStyle())
        .onHover { isHovering = $0 }
        .help("Home")
        .accessibilityLabel(Text("Back to Home"))
    }
}

/// Shows up beside the grid button when a new version is out: one click installs it and
/// relaunches (or opens the download page when this copy can't update itself). A fresh update
/// opens as an "Update" pill, then shrinks to a round download button after a moment; pointing
/// at it brings the label back.
private struct UpdatePill: View {
    let model: IslandModel
    @State private var showsLabel = false
    @State private var isHovering = false
    @Environment(\.notchScale) private var s

    /// How long the full pill stays before it shrinks.
    private static let labelTime: Duration = .seconds(3.5)

    var body: some View {
        let updater = model.updater
        Group {
            switch updater.state {
            case .available(let release):
                let installs = updater.canInstallInPlace(release)
                let expanded = showsLabel || isHovering
                Button { updater.install(release) } label: {
                    Group {
                        if expanded {
                            HStack(spacing: 3 * s) {
                                Image(systemName: "arrow.down")
                                    .notchFont(9 * s, weight: .heavy)
                                Text(installs ? "Update" : "Download")
                                    .notchFont(10.5 * s, weight: .semibold)
                                    .fixedSize()
                            }
                            .foregroundStyle(.black)
                            .padding(.horizontal, 8 * s)
                            .frame(height: 18 * s)
                            .background(Capsule().fill(Color.white))
                            .brightness(isHovering ? -0.06 : 0)
                            .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: .trailing)))
                        } else {
                            // The same size as the grid and Settings icons beside it; white
                            // instead of grey so it still stands out.
                            Image(systemName: "arrow.down.circle.fill")
                                .notchFont(12 * s, weight: .semibold)
                                .foregroundStyle(.white)
                                .transition(.opacity.combined(with: .scale(scale: 0.8)))
                        }
                    }
                    .frame(minWidth: 22 * s, minHeight: 22 * s)
                    .contentShape(Capsule())
                }
                .buttonStyle(PressableButtonStyle())
                .onHover { isHovering = $0 }
                .animation(.spring(duration: 0.4, bounce: 0.2).gentle, value: expanded)
                .help(installs
                      ? "Version \(release.version.description) is out. Click to install it and relaunch."
                      : "Version \(release.version.description) is out. Click to download it.")
                .accessibilityLabel(Text("Update to version \(release.version.description)"))
                .transition(.scale(scale: 0.6).combined(with: .opacity))
                .task(id: release.version.description) {
                    guard updater.isUpdateRecent else { return }
                    showsLabel = true
                    try? await Task.sleep(for: Self.labelTime)
                    showsLabel = false
                }
            case .installing:
                HStack(spacing: 5 * s) {
                    ProgressView().controlSize(.mini)
                    Text("Updating…")
                }
                .notchFont(11 * s, weight: .semibold)
                .foregroundStyle(NotchColor.secondaryText)
                .padding(.horizontal, 9 * s)
                .frame(height: 22 * s)
                .background(Capsule().fill(NotchColor.buttonFill))
                .transition(.opacity)
            default:
                EmptyView()
            }
        }
        .animation(.spring(duration: 0.35, bounce: 0.3).gentle, value: updater.state)
    }
}

/// In an opened live activity, the other live activities as small round buttons, so a click
/// switches to one of them. Not shown in Home, whose live section already has them.
struct ActivitySwitcher: View {
    let model: IslandModel
    /// The activity that's open, left out.
    let current: ActivityKind
    @Environment(\.notchScale) private var s

    /// More would crowd the buttons beside them.
    static let maximum = 3

    var body: some View {
        let others = Self.others(model.activeActivities, preferred: model.preferredPrimary, current: current)
        HStack(spacing: 4 * s) {
            ForEach(others, id: \.self) { kind in
                ActivitySwitchButton(model: model, kind: kind)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.3, bounce: 0.2).gentle, value: others)
    }

    /// The live activities other than the open one, in the notch's order.
    static func others(_ active: Set<ActivityKind>, preferred: ActivityKind?, current: ActivityKind) -> [ActivityKind] {
        Array(PresentationResolver.ordered(active, preferred: preferred).filter { $0 != current }.prefix(maximum))
    }
}

private struct ActivitySwitchButton: View {
    let model: IslandModel
    let kind: ActivityKind
    @State private var isHovering = false
    @Environment(\.notchScale) private var s

    var body: some View {
        let diameter = (24 * s).rounded()
        Button {
            model.expand(.activity(kind))
        } label: {
            MinimalView(model: model, kind: kind, diameter: diameter)
                .background(Circle().fill(Color.white.opacity(isHovering ? 0.14 : 0.07)))
                .clipShape(Circle())
                .contentShape(Circle())
        }
        .buttonStyle(PressableButtonStyle())
        .onHover { isHovering = $0 }
        .help(Text("Switch to \(kind.title)"))
        .accessibilityLabel(Text("Switch to \(kind.title)"))
    }
}

/// The grid of everything the notch can do, next to Settings.
private struct LauncherButton: View {
    let model: IslandModel
    let isOpen: Bool
    let showsName: Bool
    @Environment(\.notchScale) private var s

    var body: some View {
        Button {
            if isOpen { model.showTab(.home) } else { model.showTab(.launcher) }
        } label: {
            HStack(spacing: 4 * s) {
                Image(systemName: "square.grid.2x2")
                if showsName { Text("Tools").fixedSize() }
            }
        }
        .buttonStyle(StripButtonStyle(isOn: isOpen))
        .help("Every tool")
        .accessibilityLabel(Text("All tools"))
        .accessibilityAddTraits(isOpen ? .isSelected : [])
    }
}

/// A named button in the strip beside the camera: a quiet capsule that lights up under the pointer.
private struct StripButtonStyle: ButtonStyle {
    var isOn = false

    func makeBody(configuration: Configuration) -> some View {
        StripButtonLabel(configuration: configuration, isOn: isOn)
    }
}

private struct StripButtonLabel: View {
    let configuration: ButtonStyleConfiguration
    let isOn: Bool
    @State private var isHovering = false
    @Environment(\.notchScale) private var s

    var body: some View {
        configuration.label
            .notchFont(11 * s, weight: .semibold)
            .lineLimit(1)
            .foregroundStyle(isOn || isHovering ? .white : .white.opacity(0.75))
            .padding(.horizontal, 8 * s)
            .frame(height: 22 * s)
            .background(Capsule().fill(Color.white.opacity(isOn ? 0.16 : isHovering ? 0.14 : 0.07)))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.easeOut(duration: 0.12), value: isHovering)
            .onHover { isHovering = $0 }
    }
}

/// The permanent Home button and up to three saved feature shortcuts in the top-left corner,
/// in the order they were added. While the grid is editing, each shows a remove badge.
private struct FeatureShortcutBar: View {
    let model: IslandModel
    let selectedTab: HomeTab
    var showsName = true
    @Namespace private var selection
    @Environment(\.notchScale) private var s

    var body: some View {
        let shortcuts = model.featureShortcuts
        let isEditing = model.isEditingShortcuts
        // A view opened from the grid that has no shortcut still gets a place in the bar while open.
        let current = LauncherItem.forTab(selectedTab, stopwatch: model.timerPanelMode == .stopwatch)
        let visiting = current.flatMap { shortcuts.contains($0) ? nil : $0 }
        HStack(spacing: 2 * s) {
            HomeShortcutButton(isSelected: selectedTab == .home && !isEditing, showsName: showsName) {
                model.isEditingShortcuts = false
                model.showTab(.home)
            }
            ForEach(shortcuts) { item in
                CustomShortcutButton(
                    item: item,
                    isSelected: isCurrentFeature(item) && !isEditing,
                    isEditing: isEditing,
                    badge: isEditing ? 0 : item == .files ? model.tray.items.count : item == .inbox ? model.inbox.unread : 0,
                    showsName: showsName,
                    onTap: {
                        if isEditing { remove(item) } else { model.open(item) }
                    },
                    onRemove: { remove(item) }
                )
            }
            if let visiting, !isEditing {
                // Named on the right of the strip instead, where there's room.
                CustomShortcutButton(item: visiting, isSelected: true, isEditing: false, badge: 0, showsName: false,
                                     onTap: {}, onRemove: {})
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .padding(2 * s)
        .background(Capsule().fill(Color.white.opacity(0.055)))
        .contentShape(Capsule())
        .accessibilityIdentifier("feature-shortcuts")
        .environment(\.navSelection, selection)
        .animation(.spring(duration: 0.3, bounce: 0.2).gentle, value: shortcuts)
        .animation(.spring(duration: 0.3, bounce: 0.15).gentle, value: selectedTab)
    }

    private func remove(_ item: LauncherItem) {
        model.settings.removeFeatureShortcut(item)
        Haptics.perform(enabled: model.settings.hapticsEnabled)
    }

    private func isCurrentFeature(_ item: LauncherItem) -> Bool {
        switch item {
        case .nowPlaying: model.presentation == .expanded(.nowPlaying)
        case .timer: selectedTab == .timers && model.timerPanelMode == .timer
        case .stopwatch: selectedTab == .timers && model.timerPanelMode == .stopwatch
        case .calendar: selectedTab == .calendar
        case .reminders: selectedTab == .reminders
        case .clipboard: selectedTab == .clipboard
        case .files: selectedTab == .tray
        case .scratchpad: selectedTab == .notes
        case .mirror: selectedTab == .mirror
        case .keepAwake: model.keepAwake.isOn
        case .stats: selectedTab == .stats
        case .weather: selectedTab == .weather
        case .colors: selectedTab == .colors
        case .countdowns: selectedTab == .countdowns
        case .aiUsage: selectedTab == .aiUsage
        case .arcade: selectedTab == .arcade
        case .prompter: selectedTab == .prompter
        case .studio: selectedTab == .studio
        case .visualizer: selectedTab == .visualizer
        case .voiceMemo: model.memo.isRecording
        case .cleaning: false
        case .appVolume: selectedTab == .appVolume
        case .ask: selectedTab == .ask
        case .captions: selectedTab == .captions
        case .inbox: selectedTab == .inbox
        case .arrange: selectedTab == .arrange
        case .grab: false
        }
    }
}

private struct HomeShortcutButton: View {
    let isSelected: Bool
    var showsName = false
    let action: () -> Void
    @State private var isHovering = false
    @Environment(\.notchScale) private var s

    var body: some View {
        // Fixed in place: a click opens Home, holding it does nothing.
        NavChip(symbol: "house.fill", name: "Home", isSelected: isSelected, isHovering: isHovering, showsName: showsName)
            .modifier(ClickNotHold(onClick: action))
        .onHover { isHovering = $0 }
        .help("Home")
        .accessibilityLabel(Text("Home"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct CustomShortcutButton: View {
    let item: LauncherItem
    let isSelected: Bool
    let isEditing: Bool
    /// A count shown on the icon: how many files are in the Tray.
    let badge: Int
    var showsName = false
    let onTap: () -> Void
    let onRemove: () -> Void
    @State private var isHovering = false
    @Environment(\.notchScale) private var s

    var body: some View {
        ZStack(alignment: .topTrailing) {
            // Fixed in place: a click opens the feature (or removes it while editing), holding
            // it does nothing and it can't be dragged.
            NavChip(symbol: item.symbolName, name: item.shortTitle, isSelected: isSelected, isHovering: isHovering, showsName: showsName,
                    slides: item != .keepAwake && item != .voiceMemo && item != .grab)
                .modifier(ClickNotHold(onClick: onTap))
            .onHover { isHovering = $0 }
            .help(isEditing ? "Remove \(item.title)" : item.title)
            .accessibilityLabel(Text(item.title))
            .accessibilityValue(Text(badge > 0 ? "\(badge)" : ""))
            .accessibilityAddTraits(isSelected ? .isSelected : [])

            if isEditing {
                Button(action: onRemove) {
                    Image(systemName: "minus.circle.fill")
                        .notchFont(10 * s, weight: .bold)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, NotchColor.red)
                        .frame(width: 14 * s, height: 14 * s)
                        .background(Circle().fill(Color.black.opacity(0.8)))
                }
                .buttonStyle(PlainButtonStyle())
                .offset(x: 3 * s, y: -3 * s)
                .accessibilityLabel(Text("Remove \(item.title)"))
            } else if badge > 0 {
                Text("\(badge)")
                    .notchFont(8 * s, weight: .bold)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 3 * s)
                    .frame(minWidth: 12 * s, minHeight: 12 * s)
                    .background(Capsule().fill(NotchColor.blue))
                    .offset(x: 3 * s, y: -2 * s)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityAction(named: Text("Remove")) { onRemove() }
    }
}

/// Ends editing the shortcuts, at the top right while the grid is in edit mode.
private struct DoneButton: View {
    let action: () -> Void
    @Environment(\.notchScale) private var s

    var body: some View {
        Button(action: action) {
            Text("Done")
                .notchFont(11 * s, weight: .semibold)
                .foregroundStyle(.white)
                .padding(.horizontal, 10 * s)
                .frame(height: 22 * s)
                .background(Capsule().fill(NotchColor.blue))
                .contentShape(Capsule())
        }
        .buttonStyle(PressableButtonStyle())
    }
}

/// Settings, at the far right of the strip.
private struct SettingsButton: View {
    let model: IslandModel
    @Environment(\.notchScale) private var s

    var body: some View {
        Button {
            model.collapse()
            model.onOpenSettings?()
        } label: {
            Image(systemName: "gearshape.fill")
                .notchFont(12 * s, weight: .semibold)
                .foregroundStyle(NotchColor.secondaryText)
                .frame(width: 22 * s, height: 22 * s)
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(Text("Settings"))
        .help("Settings")
    }
}

// MARK: Home

/// Up to three sections side by side (HomeSections.swift), or the elongated row of widgets.
struct HomeBody: View {
    let model: IslandModel
    @Environment(\.notchScale) private var s

    var body: some View {
        if model.settings.appearance.nookLayout == .elongated {
            ElongatedHomeBody(model: model)
        } else {
            standard
        }
    }

    private var standard: some View {
        StandardHomeBody(model: model)
    }
}

struct MiniProgress: View {
    let service: NowPlayingService

    var body: some View {
        let info = service.info
        TimelineView(.animation(minimumInterval: 1, paused: info?.isPlaying != true)) { context in
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.2))
                    Capsule().fill(Color.white.opacity(0.85))
                        .frame(width: geometry.size.width * (info?.progress(at: context.date) ?? 0))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A small quick-action capsule on the right of a Home row: soft grey fill, tinted label, every
/// one the same type size (no shrinking to fit).
struct QuickActionStyle: ButtonStyle {
    var tint: Color
    var scale: CGFloat
    var width: CGFloat?

    func makeBody(configuration: Configuration) -> some View {
        QuickActionLabel(configuration: configuration, tint: tint, scale: scale, width: width)
    }
}

private struct QuickActionLabel: View {
    let configuration: ButtonStyleConfiguration
    let tint: Color
    let scale: CGFloat
    let width: CGFloat?
    @State private var isHovering = false
    @Environment(\.brutal) private var brutal
    @Environment(\.glyph) private var glyph

    var body: some View {
        if brutal { brutalBody } else { softBody }
    }

    /// A soft wash of the action's own colour, like iOS's tinted buttons, so Timer reads orange
    /// and Calendar red at a glance. Dot Matrix stays grey: it's monochrome.
    private var fill: Color {
        let level = configuration.isPressed ? 0.3 : (isHovering ? 0.22 : 0.15)
        return glyph ? Color.white.opacity(level * 0.6) : tint.opacity(level)
    }

    private var softBody: some View {
        configuration.label
            .notchFont(12 * scale, weight: .semibold)
            .lineLimit(1)
            .foregroundStyle(NotchColor.label(tint))
            .padding(.horizontal, 9 * scale)
            .frame(minWidth: width, minHeight: 26 * scale, maxHeight: 26 * scale)
            .background(Capsule().fill(fill).background(Capsule().fill(.black.opacity(NotchColor.onGlass ? 0.25 : 0))))
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(duration: 0.2, bounce: 0.3).gentle, value: configuration.isPressed)
            .animation(.easeOut(duration: 0.12), value: isHovering)
            .onHover { isHovering = $0 }
            .fixedSize()
    }

    /// Brutal: a black key with a white outline and the action's colour on its label, on a pale
    /// plate; pressing pushes it onto the plate at once.
    private var brutalBody: some View {
        let depth = 2.5 * scale
        let pressed = configuration.isPressed
        let shape = RoundedRectangle(cornerRadius: 6 * scale, style: .continuous)
        return configuration.label
            .notchFont(12 * scale, weight: .bold)
            .lineLimit(1)
            .foregroundStyle(tint)
            .padding(.horizontal, 9 * scale)
            .frame(minWidth: width, minHeight: 24 * scale, maxHeight: 24 * scale)
            .background(shape.fill(isHovering ? BrutalPalette.keyHover : BrutalPalette.key))
            .overlay(shape.strokeBorder(BrutalPalette.edge, lineWidth: BrutalPalette.edgeWidth))
            .background(shape.fill(BrutalPalette.shadow).offset(x: pressed ? 0 : depth, y: pressed ? 0 : depth))
            .offset(x: pressed ? depth : 0, y: pressed ? depth : 0)
            .padding(.trailing, depth)
            .padding(.bottom, depth)
            .contentShape(Rectangle())
            .onHover { isHovering = $0 }
            .fixedSize()
    }
}

// MARK: Tray

/// Files dropped on the notch. Drag them out, double-click to open, right-click for more.
struct TrayBody: View {
    let model: IslandModel
    @State private var landings = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.notchScale) private var s

    var body: some View {
        Group {
            // One step in, one step back: the tools come from the right and leave the same way.
            if model.toolbox != nil {
                ToolboxView(model: model).transition(.stepIn(16 * s))
            } else {
                files.transition(.stepIn(-16 * s))
            }
        }
        .animation(.snappy(duration: 0.25).gentle, value: model.toolbox == nil)
    }

    private var files: some View {
        VStack(alignment: .leading, spacing: 6 * s) {
            if let message = model.tray.statusMessage {
                Text(message)
                    .notchFont(10 * s)
                    .foregroundStyle(.orange)
            }
            contents
        }
    }

    @ViewBuilder private var contents: some View {
        let items = model.tray.ordered
        if items.isEmpty {
            ZStack {
                NotchStyle.card(s)
                    .strokeBorder(Color.white.opacity(0.2), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                VStack(spacing: 6 * s) {
                    Image(systemName: "tray.and.arrow.down.fill")
                        .notchFont(22 * s, weight: .semibold)
                    Text("Drag files onto the notch to keep them here")
                        .notchFont(13 * s, weight: .medium)
                    Text("Convert, compress, trim and more. Your originals aren't touched.")
                        .notchFont(10 * s)
                    Button("Text Tools") { model.openToolbox([]) }
                        .buttonStyle(QuickActionStyle(tint: .cyan, scale: s, width: 90 * s))
                }
                .foregroundStyle(NotchColor.secondaryText)
            }
            .padding(.bottom, 2 * s)
        } else {
            HStack(alignment: .center, spacing: 12 * s) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12 * s) {
                        ForEach(items) { item in
                            TrayItemView(model: model, item: item)
                                .transition(.scale(scale: 0.9).combined(with: .opacity))
                        }
                    }
                    .padding(.horizontal, 4 * s)
                    .padding(.top, 8 * s)
                    .padding(.bottom, 6 * s)
                }
                HStack(alignment: .top, spacing: 6 * s) {
                    // With a few files of a kind there's room for what people most often do with them.
                    let suggested = FileTool.suggested(for: model.tray.files)
                    if items.count <= 3, suggested.count > 1 {
                        VStack(spacing: 5 * s) {
                            ForEach(suggested) { tool in
                                trayTool(tool.title, tool.symbol, ToolboxView.tint(tool)) { use(tool, on: model.tray.files) }
                                    .disabled(model.tray.isWorking)
                            }
                        }
                        .frame(width: 148 * s)
                    }
                    VStack(spacing: 5 * s) {
                        trayTool("All Tools", "wand.and.stars", .cyan) { model.openToolbox(model.tray.files) }
                            .help("Convert and more, for every file here")
                        trayTool("Zip", "doc.zipper", .white.opacity(0.7)) { model.tray.zip(model.tray.files) }
                            .help("Put everything here into one zip file")
                            .disabled(model.tray.files.isEmpty || model.tray.isWorking)
                        trayTool("Clear", "xmark.bin.fill", .white.opacity(0.7)) {
                            withAnimation(.snappy(duration: 0.25).gentle) { model.tray.removeAll() }
                        }
                        .help(model.tray.pinnedCount > 0 ? "Clear the tray (pinned items stay)" : "Clear the tray")
                        // Clearing leaves pinned items, so it's only offered when there's something else.
                        .disabled(model.tray.pinnedCount == items.count)
                    }
                    .frame(width: 92 * s)
                }
            }
            .frame(maxHeight: .infinity)
            .animation(.snappy(duration: 0.25).gentle, value: items.map(\.id))
            .onChange(of: items.count) { old, new in if new > old, !reduceMotion { landings += 1 } }
            // The tray gives a little under a file that lands in it.
            .keyframeAnimator(initialValue: 1.0, trigger: landings) { tray, scale in
                tray.scaleEffect(scale)
            } keyframes: { _ in
                CubicKeyframe(0.97, duration: 0.09)
                SpringKeyframe(1, duration: 0.3, spring: .init(duration: 0.3, bounce: 0))
            }
        }
    }

    private func trayTool(_ title: String, _ symbol: String, _ tint: Color, action: @escaping () -> Void) -> some View {
        Button(title, action: action).buttonStyle(ToolTileStyle(symbol: symbol, tint: tint, scale: s))
    }

    private func use(_ tool: FileTool, on files: [URL]) {
        model.openToolbox(files)
        model.pick(tool)
    }
}

struct TrayItemView: View {
    let model: IslandModel
    let item: TrayStore.Item
    @State private var isHovering = false
    @Environment(\.notchScale) private var s

    var body: some View {
        VStack(spacing: 5 * s) {
            Image(nsImage: model.tray.icon(for: item))
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: 48 * s, height: 48 * s)
            Text(item.name)
                .notchFont(10 * s, weight: .medium)
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 72 * s)
        }
        .padding(.horizontal, 8 * s)
        .padding(.vertical, 8 * s)
        .background(RoundedRectangle(cornerRadius: NotchStyle.innerRadius * s, style: .continuous).fill(Color.white.opacity(isHovering ? 0.12 : (item.isPinned ? 0.06 : 0))))
        .overlay(alignment: .topLeading) {
            // Pinned items always show the pin; on hover, any item offers it.
            if item.isPinned || isHovering {
                Button {
                    withAnimation(.snappy(duration: 0.25).gentle) { model.tray.togglePin(item.id) }
                } label: {
                    Image(systemName: item.isPinned ? "pin.fill" : "pin")
                        .notchFont(9.5 * s, weight: .bold)
                        .foregroundStyle(item.isPinned ? NotchColor.orange : .white.opacity(0.85))
                        .frame(width: 18 * s, height: 18 * s)
                        .background(Circle().fill(Color.black.opacity(0.75)))
                        .frame(width: 22 * s, height: 22 * s)
                        .contentShape(Circle())
                }
                .buttonStyle(PressableButtonStyle())
                .padding([.top, .leading], 3 * s)
                .help(item.isPinned ? "Unpin" : "Pin, so it stays after you quit")
                .accessibilityLabel(Text(item.isPinned ? "Unpin \(item.name)" : "Pin \(item.name)"))
            }
        }
        .overlay(alignment: .topTrailing) {
            if isHovering {
                Button { model.tray.remove(item.id) } label: {
                    ZStack {
                        Circle()
                            .fill(Color.black.opacity(0.75))
                            .frame(width: 18 * s, height: 18 * s)
                        Image(systemName: "xmark.circle.fill")
                            .notchFont(15 * s)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, Color(white: 0.35))
                    }
                    .frame(width: 22 * s, height: 22 * s)
                    .contentShape(Circle())
                }
                .buttonStyle(PressableButtonStyle())
                .padding([.top, .trailing], 3 * s)
                .accessibilityLabel(Text("Remove \(item.name)"))
            }
        }
        .overlay(alignment: .bottomTrailing) {
            // This file alone. With one file the named buttons beside it say the same.
            if item.sourceURL?.isFileURL != false, model.tray.items.count > 1 {
                Button { model.openToolbox([item.url]) } label: {
                    Image(systemName: "wand.and.stars")
                        .notchFont(10 * s, weight: .bold)
                        .foregroundStyle(.black)
                        .frame(width: 20 * s, height: 20 * s)
                        .background(Circle().fill(Color.cyan))
                        .frame(width: 26 * s, height: 26 * s)
                        .contentShape(Circle())
                }
                .buttonStyle(PressableButtonStyle())
                .padding(.bottom, 20 * s)
                .padding(.trailing, 8 * s)
                .help("Convert and more")
                .accessibilityLabel(Text("Convert \(item.name), and more"))
            }
        }
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        // Double-click opens, like Finder.
        .onTapGesture(count: 2) { model.tray.open(item) }
        .onDrag {
            model.isDraggingFromTray = true
            return TrayStore.dragProvider(for: TrayStore.sharedURL(for: item))
        }
        .contextMenu {
            Button("Open") { model.tray.open(item) }
            Button("Show in Finder") { model.tray.revealInFinder(item) }
            Button("Copy") { model.tray.copy(item) }
            Button("Send with AirDrop") { model.airDrop([item.url]) }
            Button(item.isPinned ? "Unpin" : "Pin") { model.tray.togglePin(item.id) }
            if item.sourceURL?.isFileURL != false {
                Divider()
                ForEach(FileTool.suggested(for: [item.url])) { tool in
                    Button(tool.title) {
                        model.openToolbox([item.url])
                        model.pick(tool)
                    }
                }
                Button("Zip") { model.tray.zip([item.url]) }
                Button("All Tools…") { model.openToolbox([item.url]) }
            }
            Divider()
            Button("Remove from Tray") { model.tray.remove(item.id) }
        }
        .help(item.name)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(item.name))
    }
}

// MARK: Mirror

/// A quick look at your camera before a call.
struct MirrorBody: View {
    let model: IslandModel
    @Environment(\.notchScale) private var s

    var body: some View {
        HStack(spacing: 16 * s) {
            ZStack {
                NotchStyle.card(s)
                    .fill(Color.white.opacity(0.07))
                if model.camera.state == .granted && !model.camera.isCameraOff {
                    CameraPreview()
                        .clipShape(NotchStyle.card(s))
                } else {
                    Image(systemName: model.camera.isCameraOff ? "camera.slash.fill" : "person.crop.square.fill")
                        .notchFont(28 * s, weight: .medium)
                        .foregroundStyle(NotchColor.secondaryText)
                }
            }
            // 16:9, the shape of a video call.
            .aspectRatio(16 / 9, contentMode: .fit)
            VStack(alignment: .leading, spacing: 8 * s) {
                Text(Self.message(model.camera.state, isOff: model.camera.isCameraOff))
                    .notchFont(12 * s, weight: .medium)
                    .foregroundStyle(NotchColor.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                switch model.camera.state {
                case .notAsked:
                    Button("Turn On Camera") {
                        model.camera.isCameraOff = false
                        model.camera.request()
                    }
                    .buttonStyle(ChipButtonStyle(tint: .white, scale: s))
                    .fixedSize()
                case .denied:
                    Button("Open Settings") { model.camera.openPrivacySettings() }
                        .buttonStyle(ChipButtonStyle(tint: .white, scale: s))
                        .fixedSize()
                case .granted:
                    Button(model.camera.isCameraOff ? "Turn On Camera" : "Turn Off Camera") {
                        model.camera.toggleCamera()
                    }
                    .buttonStyle(ChipButtonStyle(tint: .white, scale: s))
                    .fixedSize()
                    .accessibilityLabel(Text(model.camera.isCameraOff ? "Turn on camera" : "Turn off camera"))
                case .noCamera:
                    EmptyView()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.bottom, 2 * s)
        .onAppear { model.camera.refresh() }
    }

    private static func message(_ state: CameraAccess.State, isOff: Bool) -> LocalizedStringKey {
        switch state {
        case .granted:
            isOff
                ? "Camera preview is turned off."
                : "Check how you look before a call. The camera turns off when you close this."
        case .notAsked: "Check how you look before a call."
        case .denied: "Camera access is off for Peeko."
        case .noCamera: "No camera found."
        }
    }
}

/// One place in the navigation bar: an icon, and its name too when it's where you are, so you
/// always know which view is open. Brutal draws the current one as a white block.
private extension EnvironmentValues {
    /// Where the bar's marker slides about; set by the bar.
    @Entry var navSelection: Namespace.ID?
}

private struct NavChip: View {
    let symbol: String
    let name: String
    let isSelected: Bool
    let isHovering: Bool
    var showsName = false
    /// False for switches (Keep Awake, a memo), which can be lit while a page is too.
    var slides = true
    @Environment(\.notchScale) private var s
    @Environment(\.brutal) private var brutal
    @Environment(\.navSelection) private var selection

    var body: some View {
        let named = isSelected && showsName
        HStack(spacing: 4 * s) {
            Image(systemName: symbol)
                .notchFont(11 * s, weight: .semibold)
            if named {
                Text(name)
                    .notchFont(11 * s, weight: brutal ? .bold : .semibold)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .foregroundStyle(isSelected ? (brutal ? Color.black : Color.white) : NotchColor.secondaryText)
        .padding(.horizontal, named ? 7 * s : 0)
        .frame(minWidth: 22 * s, minHeight: 22 * s)
        .background {
            if isSelected, let selection {
                // One marker that slides to the page you open.
                Capsule().fill(brutal ? BrutalPalette.edge : NotchColor.buttonFill)
                    .matchedGeometryEffect(id: slides ? "page" : name, in: selection)
            } else {
                Capsule().fill(isHovering ? Color.white.opacity(0.08) : .clear)
            }
        }
        .contentShape(Capsule())
    }
}
