import AppKit
import SwiftUI

/// The studio: a synth to play from the keyboard, a drum machine, a tuner and a metronome. Sound
/// runs only while it's open; closing the notch lets the last notes ring out, then stops.
struct StudioPanelBody: View {
    @Bindable var model: IslandModel
    @State private var octave = 4
    @Environment(\.notchScale) private var s

    static let tint = NeonPalette.violet

    var body: some View {
        let studio = model.studio
        VStack(alignment: .leading, spacing: 4 * s) {
            HStack(spacing: 2 * s) {
                ForEach(StudioMode.allCases, id: \.self) { mode in
                    ModeTab(title: LocalizedStringKey(mode.title), isSelected: model.studioMode == mode, tint: Self.tint) {
                        withAnimation(.spring(duration: 0.3, bounce: 0.2).gentle) { model.studioMode = mode }
                    }
                }
                Spacer(minLength: 6 * s)
                switch model.studioMode {
                case .synth: SynthToolbar(model: model, octave: $octave)
                case .drums: DrumToolbar(model: model)
                case .tuner, .metronome: EmptyView()
                }
            }
            switch model.studioMode {
            case .synth: SynthBody(model: model, octave: $octave)
            case .drums: DrumBody(model: model)
            case .tuner: TunerBody(model: model)
            case .metronome: MetronomeBody(model: model)
            }
        }
        .background {
            if model.studioMode.usesKeyboard {
                KeyCapture { code, down in key(code, down: down) } onLoseFocus: { studio.releaseAll() }
            }
        }
        .onChange(of: model.studioMode) { _, mode in
            studio.releaseAll()
            if mode != .tuner { model.tuner.stop() }
        }
        .onDisappear {
            model.tuner.stop()
            // Off to watch it in the Visualizer: the loop and the dream keep playing there.
            guard model.presentation != .nook(.visualizer) else { studio.releaseAll(); return }
            model.stopStudio()
        }
    }

    private func key(_ code: UInt16, down: Bool) -> Bool {
        let studio = model.studio
        switch model.studioMode {
        case .synth:
            if code == MusicalTyping.octaveDownCode || code == MusicalTyping.octaveUpCode {
                if down {
                    studio.releaseAll()
                    octave = min(max(octave + (code == MusicalTyping.octaveUpCode ? 1 : -1), MusicalTyping.octaves.lowerBound), MusicalTyping.octaves.upperBound)
                }
                return true
            }
            guard let note = MusicalTyping.note(forCode: code, octave: octave) else { return false }
            if down { studio.noteOn(note) } else { studio.noteOff(note) }
            return true
        case .drums:
            if code == 49 {
                if down { studio.settings.drumsPlaying.toggle() }
                return true
            }
            guard let sound = MusicalTyping.drum(forCode: code) else { return false }
            if down { DrumBody.play(sound, model: model) }
            return true
        case .tuner, .metronome:
            return false
        }
    }
}

// MARK: Synth

private struct SynthToolbar: View {
    @Bindable var model: IslandModel
    @Binding var octave: Int
    @Environment(\.notchScale) private var s

    var body: some View {
        let studio = model.studio
        HStack(spacing: 4 * s) {
            Menu {
                ForEach(SynthPreset.allCases, id: \.self) { preset in
                    Button(preset.title) { studio.settings.patch = preset.patch }
                }
            } label: {
                Label("Sounds", systemImage: "slider.horizontal.3").labelStyle(.iconOnly)
                    .notchFont(11 * s, weight: .semibold)
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .help("Pick a starting sound")
            StudioToggle(title: "Arp", symbol: "arrow.up.right", isOn: studio.settings.arpeggiator,
                         help: "Arpeggiator: held keys play one at a time, in rhythm") {
                studio.releaseAll()
                studio.settings.arpeggiator.toggle()
            }
            StudioToggle(title: model.jamAlong ? (model.songKey?.key.title ?? "Listening…") : "Jam",
                         symbol: "music.note", isOn: model.jamAlong,
                         help: "Jam along: every key snaps to the key of the song playing, so nothing sounds wrong") {
                model.jamAlong.toggle()
            }
            StudioToggle(title: "Dream", symbol: "moon.stars", isOn: model.isDreaming,
                         help: "Ambient music that plays itself, never the same twice") {
                model.toggleDream()
            }
            Text("C\(octave)")
                .font(.system(size: 11 * s, weight: .semibold, design: .rounded))
                .foregroundStyle(NotchColor.secondaryText)
                .help("Octave: Z and X move it down and up")
        }
    }
}

private struct SynthBody: View {
    @Bindable var model: IslandModel
    @Binding var octave: Int
    @Environment(\.notchScale) private var s

    var body: some View {
        let studio = model.studio
        HStack(alignment: .top, spacing: NotchStyle.gap * s) {
            VStack(spacing: 5 * s) {
                HStack(spacing: 3 * s) {
                    ForEach(SynthWave.allCases, id: \.self) { wave in
                        Button { studio.settings.patch.wave = wave } label: {
                            Image(systemName: wave.symbol)
                                .notchFont(10 * s, weight: .bold)
                                .frame(maxWidth: .infinity, minHeight: 20 * s)
                                .foregroundStyle(studio.settings.patch.wave == wave ? .white : NotchColor.secondaryText)
                                .background(NotchStyle.card(s * 0.6).fill(studio.settings.patch.wave == wave ? StudioPanelBody.tint.opacity(0.45) : NotchStyle.cardFill))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PressableButtonStyle())
                        .help(wave.title)
                        .accessibilityLabel(Text(wave.title))
                        .accessibilityAddTraits(studio.settings.patch.wave == wave ? .isSelected : [])
                    }
                }
                Grid(horizontalSpacing: 6 * s, verticalSpacing: 4 * s) {
                    GridRow {
                        Knob(title: "Tone", value: Binding(get: { studio.settings.patch.cutoff }, set: { studio.settings.patch.cutoff = $0 }))
                        Knob(title: "Edge", value: Binding(get: { studio.settings.patch.resonance }, set: { studio.settings.patch.resonance = $0 }))
                    }
                    GridRow {
                        Knob(title: "Fade in", value: Binding(get: { studio.settings.patch.attack / 1.5 }, set: { studio.settings.patch.attack = max(0.003, $0 * 1.5) }))
                        Knob(title: "Ring", value: Binding(get: { studio.settings.patch.release / 3 }, set: { studio.settings.patch.release = max(0.05, $0 * 3) }))
                    }
                    GridRow {
                        Knob(title: "Echo", value: Binding(get: { studio.echo }, set: { studio.echo = $0 }))
                        Knob(title: "Space", value: Binding(get: { studio.space }, set: { studio.space = $0 }))
                    }
                }
            }
            .frame(width: 150 * s)
            .padding(NotchStyle.cardPadding * s * 0.7)
            .panelCard()
            VStack(spacing: 4 * s) {
                Oscilloscope(studio: studio, paused: model.isOutOfSight)
                    .frame(height: 26 * s)
                PianoKeys(studio: studio, octave: octave)
            }
        }
    }
}

/// The synth's own sound as a glowing line, drawn from what it just played.
private struct Oscilloscope: View {
    let studio: StudioEngine
    let paused: Bool
    @Environment(\.neon) private var neon

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: paused || !studio.isRunning)) { _ in
            Canvas { canvas, size in
                let samples = studio.snapshot().samples.suffix(600)
                var path = Path()
                for (i, sample) in samples.enumerated() {
                    let point = CGPoint(x: size.width * CGFloat(i) / CGFloat(max(samples.count - 1, 1)),
                                        y: size.height / 2 - CGFloat(sample) * size.height * 0.9)
                    if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
                var glow = canvas
                glow.addFilter(.shadow(color: neon ?? StudioPanelBody.tint, radius: 4))
                glow.stroke(path, with: .color(neon ?? StudioPanelBody.tint), lineWidth: 1.5)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A piano with the Musical Typing letters on its keys. Click or drag across it to play; keys
/// light as they sound. With Jam along on, keys outside the song's key dim.
private struct PianoKeys: View {
    let studio: StudioEngine
    let octave: Int
    @State private var dragging: Int?
    @Environment(\.notchScale) private var s

    private static let whites = MusicalTyping.keys.filter { ![1, 3, 6, 8, 10].contains($0.semitone % 12) }
    private static let blacks = MusicalTyping.keys.filter { [1, 3, 6, 8, 10].contains($0.semitone % 12) }

    var body: some View {
        GeometryReader { box in
            let whiteWidth = box.size.width / CGFloat(Self.whites.count)
            let base = (octave + 1) * 12
            ZStack(alignment: .topLeading) {
                HStack(spacing: 2 * s) {
                    ForEach(Self.whites, id: \.code) { key in
                        keyFace(key, note: base + key.semitone, black: false)
                    }
                }
                ForEach(Self.blacks, id: \.code) { key in
                    keyFace(key, note: base + key.semitone, black: true)
                        .frame(width: whiteWidth * 0.6, height: box.size.height * 0.58)
                        .offset(x: x(of: key, whiteWidth: whiteWidth))
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                let note = note(at: value.location, size: box.size, whiteWidth: whiteWidth, base: base)
                guard note != dragging else { return }
                if let dragging { studio.noteOff(dragging) }
                if let note { studio.noteOn(note) }
                dragging = note
            }.onEnded { _ in
                if let dragging { studio.noteOff(dragging) }
                dragging = nil
            })
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Piano keys"))
        .accessibilityHint(Text("Play with the keyboard: A to apostrophe, Z and X change octave"))
    }

    private func keyFace(_ key: MusicalTyping.Key, note: Int, black: Bool) -> some View {
        let lit = studio.down.contains(note)
        let outOfKey = studio.settings.scaleLock.map { !$0.contains(note) } ?? false
        let shape = RoundedRectangle(cornerRadius: 5 * s, style: .continuous)
        return shape
            .fill(lit ? AnyShapeStyle(StudioPanelBody.tint) : AnyShapeStyle(black ? Color(white: 0.16) : Color(white: outOfKey ? 0.45 : 0.86)))
            .overlay(shape.strokeBorder(.black.opacity(0.5), lineWidth: 1))
            .overlay(alignment: .bottom) {
                Text(key.letter)
                    .font(.system(size: 9 * s, weight: .semibold, design: .rounded))
                    .foregroundStyle(black || lit ? Color.white.opacity(0.8) : Color.black.opacity(0.55))
                    .padding(.bottom, 3 * s)
            }
            .animation(.easeOut(duration: 0.08), value: lit)
    }

    /// A black key sits across the line between two white keys.
    private func x(of key: MusicalTyping.Key, whiteWidth: CGFloat) -> CGFloat {
        let whitesBefore = Self.whites.filter { $0.semitone < key.semitone }.count
        return CGFloat(whitesBefore) * whiteWidth - whiteWidth * 0.3
    }

    private func note(at point: CGPoint, size: CGSize, whiteWidth: CGFloat, base: Int) -> Int? {
        guard point.x >= 0, point.x < size.width, point.y >= 0, point.y < size.height else { return nil }
        if point.y < size.height * 0.58 {
            for key in Self.blacks {
                let left = x(of: key, whiteWidth: whiteWidth)
                if point.x >= left, point.x < left + whiteWidth * 0.6 { return base + key.semitone }
            }
        }
        let index = min(Int(point.x / whiteWidth), Self.whites.count - 1)
        return base + Self.whites[index].semitone
    }
}

// MARK: Drums

private struct DrumToolbar: View {
    @Bindable var model: IslandModel
    @Environment(\.notchScale) private var s

    var body: some View {
        let studio = model.studio
        HStack(spacing: 4 * s) {
            BPMStepper(model: model)
            StudioToggle(title: "Clear", symbol: "trash", isOn: false, help: "Empty the pattern") {
                studio.settings.pattern.clear()
            }
            StudioToggle(title: studio.settings.drumsPlaying ? "Stop" : "Play",
                         symbol: studio.settings.drumsPlaying ? "stop.fill" : "play.fill",
                         isOn: studio.settings.drumsPlaying, help: "Play the pattern (Space)") {
                studio.settings.drumsPlaying.toggle()
            }
        }
    }
}

private struct DrumBody: View {
    @Bindable var model: IslandModel
    @Environment(\.notchScale) private var s

    /// A pad hit plays at once; while the pattern plays, it's also written into the step under
    /// the playhead, so you can drum a beat in live.
    static func play(_ sound: DrumSound, model: IslandModel) {
        let studio = model.studio
        studio.hit(sound)
        if studio.settings.drumsPlaying {
            let step = (studio.snapshot().step + 15) % 16
            studio.settings.pattern.set(sound, step: step)
        }
    }

    var body: some View {
        let studio = model.studio
        HStack(spacing: NotchStyle.gap * s) {
            VStack(spacing: 4 * s) {
                ForEach(DrumSound.allCases, id: \.self) { sound in
                    Button { Self.play(sound, model: model) } label: {
                        HStack(spacing: 4 * s) {
                            Text(["A", "S", "D", "F"][sound.rawValue])
                                .font(.system(size: 9 * s, weight: .bold, design: .rounded))
                                .foregroundStyle(NotchColor.secondaryText)
                            Text(sound.title).notchFont(11 * s, weight: .semibold)
                        }
                        .frame(width: 74 * s, height: 22 * s)
                        .background(NotchStyle.card(s * 0.6).fill(color(sound).opacity(0.25)))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableButtonStyle())
                }
            }
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !studio.settings.drumsPlaying || model.isOutOfSight)) { _ in
                let playing = studio.settings.drumsPlaying ? (studio.snapshot().step + 15) % 16 : -1
                Grid(horizontalSpacing: 3 * s, verticalSpacing: 4 * s) {
                    ForEach(DrumSound.allCases, id: \.self) { sound in
                        GridRow {
                            ForEach(0..<16, id: \.self) { step in
                                let on = studio.settings.pattern.isOn(sound, step: step)
                                Button { studio.settings.pattern.toggle(sound, step: step) } label: {
                                    RoundedRectangle(cornerRadius: 4 * s, style: .continuous)
                                        .fill(on ? color(sound) : Color.white.opacity(step % 4 == 0 ? 0.13 : 0.07))
                                        .overlay(RoundedRectangle(cornerRadius: 4 * s, style: .continuous)
                                            .strokeBorder(.white.opacity(step == playing ? 0.9 : 0), lineWidth: 1.5))
                                        .frame(height: 22 * s)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(Text("\(sound.title), step \(step + 1)"))
                                .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                    }
                }
            }
        }
    }

    private func color(_ sound: DrumSound) -> Color {
        [NeonPalette.pink, NotchColor.orange, NotchColor.yellow, NeonPalette.cyan][sound.rawValue]
    }
}

// MARK: Tuner

private struct TunerBody: View {
    let model: IslandModel
    @Environment(\.notchScale) private var s

    var body: some View {
        let tuner = model.tuner
        HStack(spacing: 18 * s) {
            VStack(spacing: 0) {
                Text(tuner.reading.map { NoteName.of($0.note) } ?? "–")
                    .numeral(size: 46 * s, weight: .semibold)
                    .foregroundStyle(inTune ? NotchColor.green : .white)
                    .contentTransition(.numericText())
                Text(tuner.reading.map { String(format: "%.1f Hz", $0.hz) } ?? (tuner.denied ? "Microphone access is off" : "Play or sing a note"))
                    .notchFont(11 * s, weight: .medium)
                    .foregroundStyle(NotchColor.secondaryText)
            }
            .frame(width: 150 * s)
            GeometryReader { box in
                let cents = tuner.reading?.cents ?? 0
                ZStack {
                    ForEach(-5...5, id: \.self) { tick in
                        Capsule().fill(.white.opacity(tick == 0 ? 0.6 : 0.2))
                            .frame(width: 2 * s, height: (tick == 0 ? 30 : tick % 5 == 0 ? 22 : 14) * s)
                            .offset(x: box.size.width / 2 * CGFloat(tick) / 5)
                    }
                    Capsule().fill(inTune ? NotchColor.green : NotchColor.orange)
                        .frame(width: 4 * s, height: 40 * s)
                        .offset(x: box.size.width / 2 * CGFloat(max(-50, min(50, cents)) / 50))
                        .opacity(tuner.reading == nil ? 0 : 1)
                        .animation(.spring(duration: 0.25).gentle, value: cents)
                }
                .frame(width: box.size.width, height: box.size.height)
            }
            .overlay(alignment: .bottom) {
                HStack {
                    Text("♭ flat"); Spacer(); Text("sharp ♯")
                }
                .notchFont(10 * s, weight: .medium).foregroundStyle(NotchColor.secondaryText)
            }
        }
        .frame(maxHeight: .infinity)
        .onAppear { tuner.start() }
        .onDisappear { tuner.stop() }
        .accessibilityElement(children: .combine)
    }

    private var inTune: Bool { model.tuner.reading.map { abs($0.cents) < 5 } ?? false }
}

// MARK: Metronome

private struct MetronomeBody: View {
    @Bindable var model: IslandModel
    @State private var taps: [Date] = []
    @Environment(\.notchScale) private var s

    var body: some View {
        let studio = model.studio
        HStack(spacing: 18 * s) {
            VStack(spacing: 2 * s) {
                Text("\(Int(studio.settings.bpm))")
                    .numeral(size: 46 * s, weight: .semibold)
                    .contentTransition(.numericText())
                    .animation(.snappy(duration: 0.15).gentle, value: studio.settings.bpm)
                Text("beats per minute").notchFont(11 * s, weight: .medium).foregroundStyle(NotchColor.secondaryText)
            }
            .frame(width: 150 * s)
            VStack(spacing: 10 * s) {
                TimelineView(.animation(minimumInterval: 1 / 30, paused: !studio.settings.metronome || model.isOutOfSight)) { _ in
                    let beat = studio.settings.metronome ? ((studio.snapshot().step + 15) % 16) / 4 : -1
                    HStack(spacing: 10 * s) {
                        ForEach(0..<4, id: \.self) { i in
                            Circle().fill(i == beat ? (i == 0 ? NotchColor.orange : StudioPanelBody.tint) : .white.opacity(0.15))
                                .frame(width: 16 * s, height: 16 * s)
                        }
                    }
                }
                HStack(spacing: 6 * s) {
                    BPMStepper(model: model)
                    StudioToggle(title: "Tap", symbol: "hand.tap", isOn: false, help: "Tap a few times to set the tempo") { tap() }
                    if let bpm = model.songBPM {
                        StudioToggle(title: "Song \(bpm)", symbol: "music.note", isOn: false, help: "Use the tempo of the song playing") {
                            studio.settings.bpm = Double(bpm)
                        }
                    }
                    StudioToggle(title: studio.settings.metronome ? "Stop" : "Start",
                                 symbol: studio.settings.metronome ? "stop.fill" : "play.fill",
                                 isOn: studio.settings.metronome, help: "Start or stop the click") {
                        studio.settings.metronome.toggle()
                        if studio.settings.metronome { studio.start() }
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    /// Tap tempo: the average gap of the last few taps; a long pause starts over.
    private func tap() {
        let now = Date()
        if let last = taps.last, now.timeIntervalSince(last) > 2 { taps.removeAll() }
        taps.append(now)
        taps = Array(taps.suffix(6))
        guard taps.count >= 2, let first = taps.first else { return }
        let gap = now.timeIntervalSince(first) / Double(taps.count - 1)
        model.studio.settings.bpm = min(240, max(40, (60 / gap).rounded()))
    }
}

// MARK: Shared controls

private struct BPMStepper: View {
    let model: IslandModel
    @Environment(\.notchScale) private var s

    var body: some View {
        let studio = model.studio
        HStack(spacing: 2 * s) {
            step("minus", "Slower", -2)
            Text("\(Int(studio.settings.bpm))")
                .font(.system(size: 11 * s, weight: .semibold, design: .rounded)).monospacedDigit()
                .frame(minWidth: 24 * s)
            step("plus", "Faster", 2)
        }
        .help("Tempo in beats per minute")
    }

    private func step(_ symbol: String, _ label: LocalizedStringKey, _ delta: Double) -> some View {
        Button { model.studio.settings.bpm = min(240, max(40, model.studio.settings.bpm + delta)) } label: {
            Image(systemName: symbol).notchFont(10 * s, weight: .bold).frame(width: 18 * s, height: 20 * s).contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(Text(label))
    }
}

private struct StudioToggle: View {
    var title: String
    var symbol: String
    var isOn: Bool
    var help: LocalizedStringKey
    var action: () -> Void
    @Environment(\.notchScale) private var s

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .notchFont(10.5 * s, weight: .semibold)
                .lineLimit(1)
                .foregroundStyle(isOn ? .white : NotchColor.secondaryText)
                .padding(.horizontal, 7 * s)
                .frame(height: 22 * s)
                .background(Capsule().fill(isOn ? StudioPanelBody.tint.opacity(0.5) : NotchStyle.cardFill))
                .contentShape(Capsule())
                .fixedSize()
        }
        .buttonStyle(PressableButtonStyle())
        .help(help)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// A small knob as a bar: drag left and right (or scroll) to turn it.
private struct Knob: View {
    var title: LocalizedStringKey
    @Binding var value: Double
    @State private var start: Double?
    @Environment(\.notchScale) private var s

    var body: some View {
        VStack(alignment: .leading, spacing: 2 * s) {
            Text(title).notchFont(9.5 * s, weight: .medium).foregroundStyle(NotchColor.secondaryText)
            GeometryReader { box in
                Capsule().fill(.white.opacity(0.1))
                    .overlay(alignment: .leading) {
                        Capsule().fill(StudioPanelBody.tint)
                            .frame(width: max(5 * s, box.size.width * min(max(value, 0), 1)))
                    }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                        let from = start ?? value
                        start = from
                        value = min(max(from + drag.translation.width / box.size.width, 0), 1)
                    }.onEnded { _ in start = nil })
            }
            .frame(height: 5 * s)
        }
        .accessibilityElement()
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text("\(Int(value * 100)) percent"))
        .accessibilityAdjustableAction { direction in
            value = min(max(value + (direction == .increment ? 0.1 : -0.1), 0), 1)
        }
    }
}

/// Takes the keyboard while the synth or drums show, reading physical keys (down and up, no
/// auto-repeat). Keys it doesn't use go on to the rest of the notch, so Escape still closes it.
struct KeyCapture: NSViewRepresentable {
    var onKey: (UInt16, Bool) -> Bool
    var onLoseFocus: () -> Void

    func makeNSView(context: Context) -> KeyCaptureView {
        let view = KeyCaptureView()
        view.onKey = onKey
        view.onLoseFocus = onLoseFocus
        return view
    }

    func updateNSView(_ view: KeyCaptureView, context: Context) {
        view.onKey = onKey
        view.onLoseFocus = onLoseFocus
        view.claimFocus()
    }
}

final class KeyCaptureView: NSView {
    var onKey: ((UInt16, Bool) -> Bool)?
    var onLoseFocus: (() -> Void)?

    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        claimFocus()
    }

    func claimFocus() {
        guard let window, window.firstResponder !== self else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.window, window.isKeyWindow || window.canBecomeKey else { return }
            window.makeFirstResponder(self)
        }
    }

    override func keyDown(with event: NSEvent) {
        guard event.modifierFlags.intersection([.command, .control, .option]).isEmpty else {
            super.keyDown(with: event)
            return
        }
        // A held key repeats; a held note shouldn't, so repeats of playing keys are swallowed.
        if event.isARepeat {
            if Self.playingKeys.contains(event.keyCode) { return }
        } else if onKey?(event.keyCode, true) == true {
            return
        }
        super.keyDown(with: event)
    }

    private static let playingKeys = Set(MusicalTyping.keys.map(\.code) + [MusicalTyping.octaveDownCode, MusicalTyping.octaveUpCode, 49])

    override func keyUp(with event: NSEvent) {
        if onKey?(event.keyCode, false) == true { return }
        super.keyUp(with: event)
    }

    override func resignFirstResponder() -> Bool {
        onLoseFocus?()
        return super.resignFirstResponder()
    }
}
