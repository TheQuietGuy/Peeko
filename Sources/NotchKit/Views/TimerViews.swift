import SwiftUI

// The Timer panel and the running timer and stopwatch, styled after the iPhone's Clock: one
// timer orange throughout. Setting a time slides a ruler of minute ticks under a fixed pointer.

// MARK: Ruler

/// Minute ticks that slide under a pointer fixed in the middle. Ticks up to the pointer are lit,
/// both ends fade out, and labels sit over every fifth minute. Drag to slide it (it follows the
/// pointer smoothly, then settles on a whole minute) or click a tick to jump there.
struct SlidingRuler: View {
    var range: ClosedRange<Int>
    var value: Int
    var tint: Color = NotchColor.orange
    var isEnabled = true
    var onChange: (Int) -> Void

    /// The ruler's position while a drag is in progress, in fractional minutes.
    @State private var dragValue: Double?
    @State private var dragStart: Double?
    @Environment(\.notchScale) private var s

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let center = width / 2
            let shown = dragValue ?? Double(value)
            let visible = Int((width / spacing / 2).rounded(.up)) + 1
            let first = max(range.lowerBound, Int(shown.rounded(.down)) - visible)
            let last = min(range.upperBound, Int(shown.rounded(.up)) + visible)
            ZStack(alignment: .topLeading) {
                if first <= last {
                    ForEach(first...last, id: \.self) { minute in
                        let x = center + CGFloat(Double(minute) - shown) * spacing
                        let lit = Double(minute) <= shown + 0.001
                        if minute % 5 == 0 {
                            Text("\(minute)")
                                .notchFont(12 * s, weight: .semibold)
                                .foregroundStyle(tint.opacity(lit ? 1 : 0.35))
                                .fixedSize()
                                .position(x: x, y: 8 * s)
                        }
                        Capsule()
                            .fill(tint.opacity(lit ? 1 : 0.3))
                            .frame(width: 3.5 * s, height: tickHeight)
                            .position(x: x, y: tickTop + tickHeight / 2)
                    }
                }
                Triangle()
                    .fill(tint.opacity(isEnabled ? 1 : 0.4))
                    .frame(width: 11 * s, height: 8 * s)
                    .position(x: center, y: tickTop + tickHeight + 10 * s)
            }
            // Both ends fade, so the ruler seems to run on past the edges.
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: 0.16),
                        .init(color: .black, location: 0.84),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let start = dragStart ?? Double(value)
                        dragStart = start
                        if abs(drag.translation.width) < 2 {
                            return
                        }
                        // Dragging left pulls later minutes under the pointer, like a tape.
                        let next = clamp(start - Double(drag.translation.width / spacing))
                        dragValue = next
                        let minute = Int(next.rounded())
                        if minute != value { onChange(minute) }
                    }
                    .onEnded { drag in
                        defer { dragStart = nil }
                        if abs(drag.translation.width) < 2 {
                            // A click: jump to the tick under the pointer.
                            let tapped = Int(clamp(Double(value) + Double((drag.location.x - center) / spacing)).rounded())
                            withAnimation(.spring(duration: 0.45, bounce: 0.2).gentle) { onChange(tapped) }
                            return
                        }
                        withAnimation(.spring(duration: 0.35, bounce: 0.25).gentle) { dragValue = nil }
                    },
                including: isEnabled ? .all : .none
            )
        }
        .frame(height: tickTop + tickHeight + 16 * s)
        .accessibilityElement()
        .accessibilityLabel(Text("Minutes"))
        .accessibilityValue(Text("\(value)"))
        .accessibilityAdjustableAction { direction in
            guard isEnabled else { return }
            onChange(Int(clamp(Double(value + (direction == .increment ? 1 : -1)))))
        }
    }

    private var spacing: CGFloat { 14 * s }
    private var tickTop: CGFloat { 20 * s }
    private var tickHeight: CGFloat { 34 * s }

    private func clamp(_ minute: Double) -> Double {
        min(max(minute, Double(range.lowerBound)), Double(range.upperBound))
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

extension TimerPanelMode {
    var title: LocalizedStringKey {
        switch self {
        case .timer: "Timer"
        case .focus: "Pomodoro"
        case .stopwatch: "Stopwatch"
        }
    }
}

// MARK: Panel

/// "50 min today · 3 days" under the Pomodoro length, once there's something to count, with the
/// focus card to copy and the sound to focus to.
private struct FocusToday: View {
    let model: IslandModel
    @State private var copied = false
    @Environment(\.notchScale) private var s

    private var log: FocusLog { model.settings.focusLog }

    var body: some View {
        let minutes = log.minutes(on: .now)
        let streak = log.streak(on: .now)
        if minutes > 0 || streak > 1 {
            HStack(spacing: 3 * s) {
                if streak > 1 {
                    Image(systemName: "flame.fill").foregroundStyle(NotchColor.orange)
                    Text("\(streak) days")
                }
                if minutes > 0 {
                    Text(streak > 1 ? "· \(minutes) min today" : "\(minutes) min today")
                }
                Button {
                    if model.copyFocusCard() {
                        copied = true
                        Task { try? await Task.sleep(for: .seconds(1.5)); copied = false }
                    }
                } label: {
                    Image(systemName: copied ? "checkmark" : "square.and.arrow.up")
                }
                .buttonStyle(PressableButtonStyle())
                .help("Copy a card of this week's focus, with your badges")
                .accessibilityLabel(Text("Copy focus card"))
            }
            .notchFont(10 * s, weight: .semibold)
            .foregroundStyle(NotchColor.secondaryText)
            .fixedSize()
            .accessibilityElement(children: .combine)
        }
    }
}

/// Pick a mode, slide the ruler, press Start.
struct TimerPanelBody: View {
    @Bindable var model: IslandModel
    @Environment(\.notchScale) private var s

    var body: some View {
        let mode = model.timerPanelMode
        let tint = NotchColor.orange
        VStack(alignment: .leading, spacing: 4 * s) {
            HStack(spacing: 4 * s) {
                ForEach(TimerPanelMode.allCases, id: \.self) { option in
                    ModeTab(title: option.title, isSelected: option == mode) {
                        withAnimation(.spring(duration: 0.3, bounce: 0.2).gentle) { model.timerPanelMode = option }
                    }
                }
                Spacer(minLength: 8 * s)
                Button("Start") { model.startFromPanel() }
                    .buttonStyle(StartButtonStyle(scale: s))
                    // The stopwatch's field starts it on Return itself; both would start it twice.
                    .keyboardShortcut(mode == .stopwatch ? nil : .defaultAction)
            }
            HStack(alignment: .center, spacing: 16 * s) {
                switch mode {
                case .timer:
                    SlidingRuler(range: TimerRuler.timerRange, value: model.timerPanelMinutes) { minutes in
                        pick(minutes, current: model.timerPanelMinutes) { model.timerPanelMinutes = $0 }
                    }
                case .focus:
                    SlidingRuler(range: TimerRuler.focusRange, value: model.focusPanelMinutes) { minutes in
                        pick(minutes, current: model.focusPanelMinutes) { model.focusPanelMinutes = $0 }
                    }
                case .stopwatch:
                    AnchorField(model: model)
                }
                VStack(alignment: .trailing, spacing: 0) {
                    Text(bigText(mode))
                        .numeral(size: 40 * s, weight: .thin)
                        .foregroundStyle(tint)
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .fixedSize()
                        .animation(.snappy(duration: 0.2).gentle, value: bigText(mode))
                    if mode == .focus {
                        Text("then a \(model.settings.breakMinutes) min break")
                            .notchFont(10 * s, weight: .medium)
                            .foregroundStyle(NotchColor.secondaryText)
                            .fixedSize()
                        FocusToday(model: model)
                        Menu {
                            Picker("Focus Sound", selection: Binding(get: { model.settings.focusSound }, set: { model.settings.focusSound = $0 })) {
                                ForEach(FocusSoundKind.allCases, id: \.self) { Text($0.title).tag($0) }
                            }
                            .pickerStyle(.inline)
                        } label: {
                            Label(model.settings.focusSound == .off ? "No sound" : model.settings.focusSound.title,
                                  systemImage: model.settings.focusSound == .off ? "speaker.slash" : "waveform")
                                .notchFont(10 * s, weight: .semibold)
                                .foregroundStyle(NotchColor.secondaryText)
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .fixedSize()
                        .help("Noise to focus to while a Pomodoro runs")
                    }
                }
                .frame(minWidth: 116 * s, alignment: .trailing)
            }
        }
    }

    private func pick(_ minutes: Int, current: Int, set: (Int) -> Void) {
        guard minutes != current else { return }
        set(minutes)
        Haptics.perform(enabled: model.settings.hapticsEnabled)
    }

    private func bigText(_ mode: TimerPanelMode) -> String {
        switch mode {
        case .timer: TimeFormatting.clock(TimeInterval(model.timerPanelMinutes * 60))
        case .focus: TimeFormatting.clock(TimeInterval(model.focusPanelMinutes * 60))
        case .stopwatch: "0:00.0"
        }
    }
}

/// The selected mode reads white with an orange underline; the others are grey.
struct ModeTab: View {
    var title: LocalizedStringKey
    var isSelected: Bool
    var tint: Color = NotchColor.orange
    var action: () -> Void
    @Environment(\.notchScale) private var s

    var body: some View {
        Button(action: action) {
            Text(title)
                .notchFont(13 * s, weight: .semibold)
                .foregroundStyle(isSelected ? .white : NotchColor.secondaryText)
                .padding(.horizontal, 8 * s)
                .frame(height: 28 * s)
                .overlay(alignment: .bottom) {
                    if isSelected {
                        Capsule().fill(tint).frame(height: 2.5 * s).padding(.horizontal, 8 * s)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct StartButtonStyle: ButtonStyle {
    var scale: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .notchFont(15 * scale, weight: .semibold)
            .foregroundStyle(NotchColor.orange)
            .padding(.horizontal, 22 * scale)
            .frame(height: 34 * scale)
            .background(Capsule().fill(NotchColor.orange.opacity(configuration.isPressed ? 0.32 : 0.22)))
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(duration: 0.2, bounce: 0.4).gentle, value: configuration.isPressed)
    }
}

// MARK: Running

/// Pause and cancel on the left, the label and the big time on the right, like the iPhone's
/// timer Live Activity.
private struct RunningClock<Time: View>: View {
    var isPaused: Bool
    var label: LocalizedStringKey
    var pauseLabel: LocalizedStringKey
    var cancelLabel: LocalizedStringKey
    var togglePause: () -> Void
    var cancel: () -> Void
    @ViewBuilder var time: Time
    @Environment(\.notchScale) private var s

    var body: some View {
        HStack(spacing: 12 * s) {
            CircleButton(
                symbol: isPaused ? "play.fill" : "pause.fill",
                size: 46 * s,
                foreground: NotchColor.orange,
                background: NotchColor.orange.opacity(0.3),
                label: pauseLabel,
                action: togglePause
            )
            CircleButton(symbol: "xmark", size: 46 * s, label: cancelLabel, action: cancel)
            Spacer(minLength: 8 * s)
            HStack(alignment: .firstTextBaseline, spacing: 8 * s) {
                Text(label)
                    .notchFont(14 * s, weight: .medium)
                time
                    .numeral(size: 46 * s, weight: .thin)
                    .lineLimit(1)
                    .fixedSize()
            }
            .foregroundStyle(NotchColor.orange.opacity(isPaused ? 0.6 : 1))
        }
        .padding(.horizontal, 20 * s)
    }
}

struct TimerExpandedView: View {
    let model: IslandModel

    var body: some View {
        let timer = model.timer.timer
        let isPaused = timer?.isPaused == true
        RunningClock(
            isPaused: isPaused,
            label: (timer?.mode ?? .plain).title,
            pauseLabel: isPaused ? "Resume Timer" : "Pause Timer",
            cancelLabel: "Cancel Timer",
            togglePause: { model.timer.togglePause() },
            cancel: { model.cancelTimer() }
        ) {
            if let timer {
                HStack(spacing: 8) {
                    if timer.mode == .focus { FocusBloom(timer: timer) }
                    CountdownText(timer: timer)
                }
            }
        }
    }
}

/// A neon flower that grows through a Pomodoro: a seed, a sprout, a bud, then in bloom for the
/// last stretch. It never wilts, whatever happens to the session. Updates every 20 seconds.
struct FocusBloom: View {
    let timer: CountdownTimer
    @Environment(\.notchScale) private var s
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static func stage(_ progress: Double) -> Int { min(3, Int(progress * 4)) }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 20)) { context in
            let stage = Self.stage(timer.progress(at: context.date))
            Image(systemName: ["circle.fill", "leaf", "leaf.fill", "camera.macro"][stage])
                .notchFont([5, 12, 14, 17][stage] * s, weight: .semibold)
                .foregroundStyle(stage == 3 ? NeonPalette.pink : NotchColor.green)
                .neonGlow(stage == 3 ? NeonPalette.pink : nil, scale: 0.4 * s)
                .frame(width: 20 * s)
                .contentTransition(.symbolEffect(.replace))
                .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.7), value: stage)
                .accessibilityLabel(Text(["Seed", "Sprout", "Bud", "In bloom"][stage]))
        }
    }
}

/// "What are you doing?": one line, then Return. It stays under the notch with the time, so a
/// glance brings you back to it, and Pick Up reminds you of it after a break.
private struct AnchorField: View {
    @Bindable var model: IslandModel
    @FocusState private var isTyping: Bool
    @Environment(\.notchScale) private var s

    var body: some View {
        HStack(spacing: 6 * s) {
            Image(systemName: "scope")
                .foregroundStyle(isTyping ? NotchColor.orange : NotchColor.secondaryText)
            TextField("What are you doing? (optional)", text: $model.anchorDraft)
                .textFieldStyle(.plain)
                .foregroundStyle(.white)
                .focused($isTyping)
                .onSubmit { model.startFromPanel() }
                .onKeyPress(.escape) {
                    model.collapse()
                    return .handled
                }
        }
        .notchFont(13 * s, weight: .medium)
        .padding(.horizontal, 10 * s)
        .frame(maxWidth: .infinity, minHeight: 30 * s)
        .background(Capsule().fill(Color.white.opacity(isTyping ? 0.12 : 0.07)))
        // Ready to type the moment it opens, but only text in it holds the notch open.
        .onChange(of: isTyping) { _, typing in model.isTypingInNook = typing && !model.anchorDraft.isEmpty }
        .onChange(of: model.anchorDraft) { _, draft in model.isTypingInNook = isTyping && !draft.isEmpty }
        .onAppear { isTyping = true }
        .help("Name what you're about to do. It sits under the notch while you work.")
    }
}

struct StopwatchExpandedView: View {
    let model: IslandModel

    var body: some View {
        let isRunning = model.stopwatch.stopwatch?.isRunning == true
        RunningClock(
            isPaused: !isRunning,
            label: model.stopwatch.label.map { "\($0)" } ?? "Stopwatch",
            pauseLabel: isRunning ? "Pause Stopwatch" : "Resume Stopwatch",
            cancelLabel: "Reset Stopwatch",
            togglePause: { model.stopwatch.togglePause() },
            cancel: { model.resetStopwatch() }
        ) {
            TimelineView(.animation(minimumInterval: 0.1, paused: !isRunning)) { context in
                Text(StopwatchFormat.text(model.stopwatch.elapsed(at: context.date)))
            }
        }
    }
}

enum StopwatchFormat {
    /// "0:07.4", "12:30.0", "1:02:03".
    static func text(_ elapsed: TimeInterval) -> String {
        let value = max(0, elapsed)
        if value >= 3600 { return TimeFormatting.clock(value) }
        let tenths = Int((value * 10).rounded(.down)) % 10
        return TimeFormatting.clock(value) + ".\(tenths)"
    }
}

/// The week's focus as a card to share: seven neon bars, the total, the streak and the badges.
struct FocusCard: View {
    let week: [Int]
    let streak: Int
    let badges: [FocusBadge]

    var body: some View {
        let top = max(week.max() ?? 0, 1)
        let total = week.reduce(0, +)
        VStack(alignment: .leading, spacing: 18) {
            Text("This week in focus").notchFont(18, weight: .semibold).opacity(0.7)
            Text(total >= 60 ? "\(total / 60) h \(total % 60) min" : "\(total) min")
                .font(.system(size: 44, weight: .bold).width(.condensed))
                .foregroundStyle(NeonPalette.cyan)
                .neonGlow(NeonPalette.cyan, scale: 0.8)
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(Array(week.enumerated()), id: \.offset) { index, minutes in
                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(LinearGradient(colors: [NeonPalette.pink, NeonPalette.violet], startPoint: .top, endPoint: .bottom))
                            .frame(width: 30, height: max(4, 110 * CGFloat(minutes) / CGFloat(top)))
                            .neonGlow(minutes > 0 ? NeonPalette.pink : nil, scale: 0.5)
                        Text(Calendar.current.date(byAdding: .day, value: index - 6, to: .now)?.formatted(.dateTime.weekday(.narrow)) ?? "")
                            .notchFont(13, weight: .semibold).opacity(0.6)
                    }
                }
            }
            .frame(height: 140, alignment: .bottom)
            if streak > 1 {
                Label("\(streak) days in a row", systemImage: "flame.fill").notchFont(16, weight: .semibold).foregroundStyle(NotchColor.orange)
            }
            if !badges.isEmpty {
                HStack(spacing: 8) {
                    ForEach(badges, id: \.self) { badge in
                        Label(badge.title, systemImage: badge.symbol)
                            .notchFont(12, weight: .semibold)
                            .padding(.horizontal, 9).padding(.vertical, 5)
                            .background(Capsule().strokeBorder(NeonPalette.violet, lineWidth: 1))
                    }
                }
            }
            Text("Peeko").notchFont(14, weight: .semibold).opacity(0.5)
        }
        .foregroundStyle(.white)
        .padding(32)
        .frame(width: 520, alignment: .leading)
        .background(Color(red: 0.04, green: 0.02, blue: 0.1))
    }
}
