import SwiftUI

/// Neon Runner in the notch: click to start, click to jump. Runs only while it's open and being
/// played, and pauses the moment the notch closes.
struct ArcadePanelBody: View {
    let model: IslandModel
    @State private var game = NeonRunner(seed: UInt64(Date().timeIntervalSince1970))
    @State private var playing = false
    @State private var last: Date?
    @AppStorage("arcade.best") private var best = 0
    @Environment(\.notchScale) private var s
    @Environment(\.neon) private var neon
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let tube = neon ?? NeonPalette.cyan
        VStack(spacing: 6 * s) {
            HStack {
                Spacer()
                Text("\(game.score)").font(.system(size: 12 * s, weight: .bold).monospacedDigit()).foregroundStyle(tube)
                Text("Best \(best)").font(.system(size: 11 * s, weight: .medium).monospacedDigit()).foregroundStyle(NotchColor.secondaryText)
            }
            TimelineView(.animation(minimumInterval: 1 / 60, paused: !playing || model.isOutOfSight)) { context in
                Canvas { canvas, size in
                    draw(in: &canvas, size: size, tube: tube)
                }
                .onChange(of: context.date) { _, now in advance(to: now) }
            }
            .overlay {
                if !playing {
                    Text(game.isOver ? "Game over · click to run again" : "Click to run, click to jump")
                        .font(.system(size: 12 * s, weight: .semibold))
                        .padding(.horizontal, 10 * s).padding(.vertical, 5 * s)
                        .background(Capsule().fill(.black.opacity(0.6)))
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { tap() }
            .accessibilityElement()
            .accessibilityLabel(Text("Neon Runner, score \(game.score)"))
            .accessibilityAddTraits(.allowsDirectInteraction)
            .accessibilityAction { tap() }
        }
        .onDisappear { playing = false }
    }

    private func tap() {
        if !playing {
            if game.isOver || game.score > 0 { game = NeonRunner(seed: UInt64(Date().timeIntervalSince1970)) }
            playing = true
            last = nil
        }
        game.jump()
        Haptics.perform(enabled: model.settings.hapticsEnabled)
    }

    private func advance(to now: Date) {
        defer { last = now }
        guard playing, let last else { return }
        game.step(now.timeIntervalSince(last))
        if game.isOver {
            playing = false
            best = max(best, game.score)
        }
    }

    private func draw(in canvas: inout GraphicsContext, size: CGSize, tube: Color) {
        let k = size.width / NeonRunner.width
        let floor = size.height - 6 * k
        // The floor: a glowing line, with a perspective grid scrolling under it.
        var line = Path(); line.move(to: CGPoint(x: 0, y: floor)); line.addLine(to: CGPoint(x: size.width, y: floor))
        canvas.stroke(line, with: .color(NeonPalette.violet.opacity(0.9)), lineWidth: 1.5)
        let shift = (game.score % 10) * Int(3 * k)
        for i in stride(from: -shift, to: Int(size.width), by: Int(30 * k)) {
            var tick = Path(); tick.move(to: CGPoint(x: Double(i), y: floor)); tick.addLine(to: CGPoint(x: Double(i) - 8 * k, y: size.height))
            canvas.stroke(tick, with: .color(NeonPalette.violet.opacity(0.35)), lineWidth: 1)
        }
        var glow = canvas
        if !reduceMotion { glow.addFilter(.shadow(color: tube, radius: 5 * k)) }
        // The runner: a square with Pip's two eyes.
        let runner = CGRect(x: NeonRunner.runnerX * k, y: floor - (game.y + NeonRunner.runnerSize) * k,
                            width: NeonRunner.runnerSize * k, height: NeonRunner.runnerSize * k)
        glow.stroke(Path(roundedRect: runner, cornerRadius: 3 * k), with: .color(tube), lineWidth: 1.6)
        for dx in [0.3, 0.62] {
            canvas.fill(Path(ellipseIn: CGRect(x: runner.minX + runner.width * dx, y: runner.minY + runner.height * 0.3, width: 2 * k, height: 3 * k)), with: .color(.white))
        }
        // The blocks, in pink.
        var blocks = canvas
        blocks.addFilter(.shadow(color: NeonPalette.pink, radius: 5 * k))
        for block in game.blocks {
            let rect = CGRect(x: block.x * k, y: floor - block.height * k, width: NeonRunner.blockWidth * k, height: block.height * k)
            blocks.stroke(Path(roundedRect: rect, cornerRadius: 2 * k), with: .color(NeonPalette.pink), lineWidth: 1.6)
        }
    }
}

/// A teleprompter for calls and videos: your Notes, large, scrolling up at a speed you set. Click
/// to start or pause. Edit the words in Notes; turn on Hide from Screen Sharing so a call can't
/// see it.
struct PrompterPanelBody: View {
    let model: IslandModel
    @State private var playing = false
    @State private var offset: CGFloat = 0
    @State private var last: Date?
    @AppStorage("prompter.speed") private var speed = 30.0
    @Environment(\.notchScale) private var s
    @Environment(\.neon) private var neon

    var body: some View {
        let text = model.notes.text.trimmingCharacters(in: .whitespacesAndNewlines)
        HStack(alignment: .top, spacing: 8 * s) {
            GeometryReader { box in
                TimelineView(.animation(minimumInterval: 1 / 30, paused: !playing || model.isOutOfSight)) { context in
                    Text(text.isEmpty ? "Write your script in Notes, then come back here." : text)
                        .font(.system(size: 20 * s, weight: .semibold))
                        .foregroundStyle(text.isEmpty ? NotchColor.secondaryText : .white)
                        .neonGlow(text.isEmpty ? nil : neon, scale: 0.15 * s)
                        .frame(width: box.size.width, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .offset(y: box.size.height * 0.3 - offset)
                        .onChange(of: context.date) { _, now in
                            if playing, let last { offset += CGFloat(now.timeIntervalSince(last)) * speed * s }
                            last = now
                        }
                }
                .frame(width: box.size.width, height: box.size.height, alignment: .top)
                .clipped()
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.2),
                                             .init(color: .black, location: 0.8), .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(alignment: .top) {
                    // The reading line.
                    Rectangle().fill((neon ?? .white).opacity(0.5)).frame(height: 1).offset(y: box.size.height * 0.3)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { playing.toggle(); last = nil }
            .accessibilityElement()
            .accessibilityLabel(Text("Teleprompter"))
            .accessibilityValue(Text(text))
            .accessibilityAction(named: Text(playing ? "Pause" : "Play")) { playing.toggle(); last = nil }
            VStack(spacing: 6 * s) {
                control(playing ? "pause.fill" : "play.fill", playing ? "Pause" : "Play") { playing.toggle(); last = nil }
                control("backward.end.fill", "Back to the start") { offset = 0 }
                control("tortoise.fill", "Slower") { speed = max(10, speed - 5) }
                Text("\(Int(speed))").font(.system(size: 10 * s, weight: .semibold).monospacedDigit()).foregroundStyle(NotchColor.secondaryText)
                control("hare.fill", "Faster") { speed = min(90, speed + 5) }
            }
        }
        .onDisappear { playing = false }
    }

    private func control(_ symbol: String, _ label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11 * s, weight: .semibold)).frame(width: 24 * s, height: 18 * s).contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .help(label)
        .accessibilityLabel(Text(label))
    }
}
