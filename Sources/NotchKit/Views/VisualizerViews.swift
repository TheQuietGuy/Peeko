import SwiftUI

/// How the Visualizer draws the music.
enum VisualizerStyle: String, CaseIterable {
    case bars, mirror, wave, radial, dots

    var title: String {
        switch self {
        case .bars: "Bars"
        case .mirror: "Mirror"
        case .wave: "Wave"
        case .radial: "Radial"
        case .dots: "LED"
        }
    }

    var symbol: String {
        switch self {
        case .bars: "chart.bar.fill"
        case .mirror: "align.vertical.center.fill"
        case .wave: "water.waves"
        case .radial: "sun.max.fill"
        case .dots: "circle.grid.3x3.fill"
        }
    }
}

/// What your Mac is playing, drawn large: 32 bands in the colours of the album art, with peak
/// caps that fall back slowly, the song's tempo and key, and a flash on every beat. Or the
/// studio's own sound, so you can watch what you play.
struct VisualizerPanelBody: View {
    @Bindable var model: IslandModel
    @AppStorage("visualizer.style") private var style = VisualizerStyle.bars
    @AppStorage("visualizer.studio") private var showsStudio = false
    @State private var peaks = PeakHold(count: FFTProcessor.wideBands.count)
    @State private var studioMeter = StudioSpectrum()
    @Environment(\.notchScale) private var s
    @Environment(\.neon) private var neon
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let accent = neon ?? NotchColor.accent(model.nowPlaying.accent)
        let hearing = showsStudio ? model.studio.isRunning : model.wideSpectrum.isCapturing
        VStack(spacing: 4 * s) {
            HStack(spacing: 6 * s) {
                if !showsStudio, let info = model.nowPlaying.info {
                    Text(info.title).notchFont(12 * s, weight: .semibold).lineLimit(1)
                    if let bpm = model.songBPM { chip("\(bpm) BPM", symbol: "metronome") }
                    if let key = model.songKey, key.confidence > 0.15 { chip(key.key.title, symbol: "music.note") }
                } else if showsStudio {
                    Text("Studio").notchFont(12 * s, weight: .semibold)
                }
                Spacer(minLength: 4 * s)
                Picker("Source", selection: $showsStudio) {
                    Image(systemName: "macbook").tag(false).help("Your Mac's sound")
                    Image(systemName: "pianokeys").tag(true).help("The Studio's synth and drums")
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                .accessibilityLabel(Text("Source"))
                HStack(spacing: 1 * s) {
                    ForEach(VisualizerStyle.allCases, id: \.self) { option in
                        Button { withAnimation(.snappy(duration: 0.2).gentle) { style = option } } label: {
                            Image(systemName: option.symbol)
                                .notchFont(10 * s, weight: .semibold)
                                .foregroundStyle(style == option ? .white : NotchColor.secondaryText)
                                .frame(width: 22 * s, height: 20 * s)
                                .background(NotchStyle.card(s * 0.6).fill(style == option ? accent.opacity(0.35) : .clear))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PressableButtonStyle())
                        .help(option.title)
                        .accessibilityLabel(Text(option.title))
                        .accessibilityAddTraits(style == option ? .isSelected : [])
                    }
                }
            }
            ZStack {
                TimelineView(.animation(minimumInterval: 1 / 60, paused: model.isOutOfSight || !hearing)) { _ in
                    Canvas { canvas, size in
                        let levels = showsStudio ? studioMeter.levels(from: model.studio) : model.wideSpectrum.bands
                        peaks.update(levels)
                        VisualizerDrawing.draw(style, levels: levels, peaks: peaks.values, in: &canvas, size: size,
                                               accent: accent, glow: !reduceMotion)
                    }
                }
                .keyframeAnimator(initialValue: 0.0, trigger: model.beatCount) { content, flash in
                    content.background {
                        RadialGradient(colors: [accent.opacity(0.28 * flash), .clear], center: .bottom, startRadius: 0, endRadius: 220 * s)
                    }
                } keyframes: { _ in
                    KeyframeTrack {
                        CubicKeyframe(reduceMotion || showsStudio ? 0 : 1, duration: 0.04)
                        CubicKeyframe(0, duration: 0.35)
                    }
                }
                if !hearing { emptyState }
            }
            .accessibilityElement()
            .accessibilityLabel(Text("Visualizer, \(style.title)"))
        }
        .onChange(of: showsStudio) { _, _ in peaks = PeakHold(count: FFTProcessor.wideBands.count) }
        // Sound you can't see is a surprise: leaving for anywhere but the Studio stops it.
        .onDisappear { if model.presentation != .nook(.studio) { model.stopStudio() } }
    }

    @ViewBuilder
    private var emptyState: some View {
        VStack(spacing: 6 * s) {
            if showsStudio {
                Text("Play something in the Studio to see it here").notchFont(12 * s, weight: .medium)
                Button("Open Studio") { model.showTab(.studio) }.buttonStyle(ChipButtonStyle(tint: NeonPalette.violet, scale: s)).frame(width: 120 * s)
            } else if !model.settings.liveMusicBars {
                Text("The Visualizer listens through Live music bars").notchFont(12 * s, weight: .medium)
                Button("Turn On") { model.settings.liveMusicBars = true }.buttonStyle(ChipButtonStyle(scale: s)).frame(width: 100 * s)
            } else {
                Text(model.nowPlaying.info?.isPlaying == true ? "Listening…" : "Play some music to see it here")
                    .notchFont(12 * s, weight: .medium)
            }
        }
        .foregroundStyle(NotchColor.secondaryText)
    }

    private func chip(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .notchFont(10 * s, weight: .semibold)
            .foregroundStyle(NotchColor.secondaryText)
            .padding(.horizontal, 6 * s).frame(height: 18 * s)
            .background(Capsule().fill(NotchStyle.cardFill))
            .fixedSize()
    }
}

/// Peak caps: each jumps to a new high, holds half a second, then falls with gravity.
final class PeakHold {
    private(set) var values: [Double]
    private var held: [Int]
    private var speed: [Double]

    init(count: Int) {
        values = Array(repeating: 0, count: count)
        held = Array(repeating: 0, count: count)
        speed = Array(repeating: 0, count: count)
    }

    /// One frame at about 60 a second.
    func update(_ levels: [Double]) {
        for i in values.indices where i < levels.count {
            if levels[i] >= values[i] {
                values[i] = levels[i]
                held[i] = 30
                speed[i] = 0
            } else if held[i] > 0 {
                held[i] -= 1
            } else {
                speed[i] += 0.0012
                values[i] = max(levels[i], values[i] - speed[i])
            }
        }
    }
}

/// The studio's own sound in the Visualizer's 32 bands, measured from what it just played and
/// smoothed like the Mac's.
@MainActor
final class StudioSpectrum {
    private let meter = SpectrumMeter(size: StudioEngine.scopeSize)
    private let smoother = AudioSpectrumAnalyzer(barCount: FFTProcessor.wideBands.count)

    func levels(from studio: StudioEngine) -> [Double] {
        guard let meter, let rate = studio.sampleRate else { return smoother.bands }
        let samples = studio.snapshot().samples
        if meter.analyze(samples) {
            smoother.update(levels: meter.levels(sampleRate: rate, bandRanges: FFTProcessor.wideBands, tilt: FFTProcessor.wideTilt))
        }
        return smoother.bands
    }
}

enum VisualizerDrawing {
    static func draw(_ style: VisualizerStyle, levels: [Double], peaks: [Double], in canvas: inout GraphicsContext,
                     size: CGSize, accent: Color, glow: Bool) {
        guard levels.count > 1, size.width > 0, size.height > 0 else { return }
        let n = levels.count
        let gradient = Gradient(colors: [accent, NeonPalette.violet])
        let fill = GraphicsContext.Shading.linearGradient(gradient, startPoint: CGPoint(x: 0, y: size.height), endPoint: CGPoint(x: size.width, y: 0))
        var layer = canvas
        if glow { layer.addFilter(.shadow(color: accent.opacity(0.7), radius: 6)) }
        let slot = size.width / CGFloat(n)
        let barWidth = max(2, slot * 0.62)
        switch style {
        case .bars, .mirror:
            let mirror = style == .mirror
            for i in 0..<n {
                let level = CGFloat(max(levels[i], 0.02))
                let height = (mirror ? size.height / 2 : size.height - 4) * level
                let x = CGFloat(i) * slot + (slot - barWidth) / 2
                let y = mirror ? size.height / 2 - height : size.height - height
                let rect = CGRect(x: x, y: y, width: barWidth, height: mirror ? height * 2 : height)
                layer.fill(Path(roundedRect: rect, cornerRadius: barWidth / 2), with: fill)
                if !mirror, i < peaks.count {
                    let peakY = size.height - (size.height - 4) * CGFloat(peaks[i]) - 3
                    canvas.fill(Path(roundedRect: CGRect(x: x, y: peakY, width: barWidth, height: 2), cornerRadius: 1), with: .color(.white.opacity(0.85)))
                }
            }
        case .wave:
            let points = (0..<n).map { i in
                CGPoint(x: size.width * CGFloat(i) / CGFloat(n - 1), y: size.height - size.height * 0.92 * CGFloat(levels[i]) - 2)
            }
            // Smooth through the midpoints, so the curve flows instead of zigzagging.
            var line = Path()
            line.move(to: points[0])
            for i in 1..<n {
                let mid = CGPoint(x: (points[i - 1].x + points[i].x) / 2, y: (points[i - 1].y + points[i].y) / 2)
                line.addQuadCurve(to: mid, control: points[i - 1])
            }
            line.addLine(to: points[n - 1])
            var area = line
            area.addLine(to: CGPoint(x: size.width, y: size.height))
            area.addLine(to: CGPoint(x: 0, y: size.height))
            area.closeSubpath()
            canvas.fill(area, with: .linearGradient(Gradient(colors: [accent.opacity(0.45), accent.opacity(0.02)]),
                                                    startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            layer.stroke(line, with: fill, lineWidth: 2)
        case .radial:
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let inner = size.height * 0.2
            let reach = size.height / 2 - inner - 2
            let avg = levels.prefix(4).reduce(0, +) / 4
            canvas.fill(Path(ellipseIn: CGRect(x: center.x - inner * 0.8, y: center.y - inner * 0.8, width: inner * 1.6, height: inner * 1.6)),
                        with: .color(accent.opacity(0.15 + 0.35 * avg)))
            // Both halves, so it's symmetric like a flower.
            for i in 0..<(n * 2) {
                let band = i < n ? i : 2 * n - 1 - i
                let angle = Double(i) / Double(n * 2) * 2 * .pi - .pi / 2
                let length = reach * CGFloat(max(levels[band], 0.04))
                var ray = Path()
                ray.move(to: CGPoint(x: center.x + cos(angle) * inner, y: center.y + sin(angle) * inner))
                ray.addLine(to: CGPoint(x: center.x + cos(angle) * (inner + length), y: center.y + sin(angle) * (inner + length)))
                layer.stroke(ray, with: fill, style: StrokeStyle(lineWidth: max(2, inner * 0.18), lineCap: .round))
            }
        case .dots:
            let rows = max(4, Int(size.height / 7))
            let dot = min(slot * 0.7, size.height / CGFloat(rows) * 0.7)
            for i in 0..<n {
                let lit = Int((CGFloat(levels[i]) * CGFloat(rows)).rounded())
                let x = CGFloat(i) * slot + (slot - dot) / 2
                for row in 0..<rows {
                    let y = size.height - CGFloat(row + 1) * size.height / CGFloat(rows)
                    let rect = CGRect(x: x, y: y, width: dot, height: dot)
                    // The song's colour, then yellow, then red near the top, like a mixing desk.
                    let color: Color = row < lit ? (row > rows * 8 / 10 ? NotchColor.red : row > rows * 6 / 10 ? NotchColor.yellow : accent) : .white.opacity(0.07)
                    (row < lit ? layer : canvas).fill(Path(ellipseIn: rect), with: .color(color))
                }
            }
        }
    }
}
