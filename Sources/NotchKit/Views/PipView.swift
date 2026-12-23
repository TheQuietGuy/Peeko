import AppKit
import SwiftUI

/// Pip, drawn over a resting real notch: two small ears grow out of it and each holds an eye,
/// so the camera sits between them like a nose. Pip blinks, follows the pointer, and has a face
/// for what's going on (`Pip.Mood`). It never takes clicks; the notch underneath still opens as
/// before.
struct PipLayer: View {
    let model: IslandModel
    /// The real notch, in window coordinates.
    let notch: CGRect
    let scale: CGFloat
    /// The eyes' colour: white, Brutal's edge, or Neon's tube.
    let tint: Color
    /// Neon: the eyes glow.
    var glows = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var asleep = false
    @State private var hoveringSince: Date?

    var body: some View {
        let ear = (IslandMetrics.pipEar * scale).rounded()
        let flare = IslandMetrics.compactFlare
        let width = notch.width + 2 * ear
        // The eyes look again when the pointer moves (`pointerGlance`); the clock only moves the
        // mood along (dozing off, night, the end of a smile), so it can be slow.
        let paused = model.isOutOfSight
        TimelineView(.periodic(from: .now, by: asleep || paused ? 30 : 3)) { context in
            let _ = model.pointerGlance
            let mood = currentMood(at: context.date)
            let gaze: CGVector = switch mood {
            case .awake, .curious, .eager: currentGaze()
            case .bored: Pip.wander(at: context.date)
            default: .zero
            }
            ZStack {
                IslandShape(topRadius: 0, bottomRadius: min(notch.height * 0.42, 12), flare: flare)
                    .fill(.black)
                    .frame(width: width + 2 * flare, height: notch.height)
                PipFace(mood: mood, gaze: gaze, scale: scale, tint: tint, ear: ear, gap: notch.width, paused: paused)
                    .frame(height: notch.height)
                    .neonGlow(glows ? tint : nil, scale: scale * 0.5)
            }
            .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.8), value: gaze)
            .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(duration: 0.25, bounce: 0.15), value: mood)
            .onChange(of: mood, initial: true) { old, new in
                asleep = new == .asleep
                // Welcome back: waking up (you returned, or it's morning) earns a smile.
                if Pip.isWakingUp(from: old, to: new) { model.pipWokeUp() }
            }
        }
        // Petting: the pointer has rested here a moment (the clock above only ticks every 3 s).
        .onChange(of: isHovered, initial: true) { _, hovered in hoveringSince = hovered ? .now : nil }
        .frame(width: width + 2 * flare, height: notch.height)
        .position(x: notch.midX, y: notch.midY)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var isHovered: Bool { model.isHoveringNotch || model.isHoveringPill }

    private func currentMood(at now: Date) -> Pip.Mood {
        Pip.mood(
            hovering: isHovered,
            celebratedAt: model.pipCelebratedAt,
            now: now,
            hour: Calendar.current.component(.hour, from: now),
            secondsSinceInput: Self.secondsSinceInput(),
            keptAwake: model.keepAwake.isOn,
            hot: ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue,
            batteryLow: model.power.snapshot.map { $0.hasBattery && !$0.isOnAC && $0.level <= 15 } ?? false,
            reaction: model.pipReaction,
            draggingFile: model.isDraggingFile,
            hoveredFor: hoveringSince.map { now.timeIntervalSince($0) } ?? 0,
            minute: Calendar.current.component(.minute, from: now),
            music: model.nowPlaying.info?.isPlaying == true,
            freezing: model.isFreezing,
            micMuted: model.microphone.isMuted
        )
    }

    static func secondsSinceInput() -> TimeInterval {
        min(CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .mouseMoved),
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown))
    }

    private func currentGaze() -> CGVector {
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main else { return .zero }
        let camera = CGPoint(x: screen.frame.midX, y: screen.frame.maxY)
        return Pip.gaze(pointer: pointer, camera: camera, screenWidth: screen.frame.width)
    }
}

/// Both eyes and what they do together: the hop, nod or shiver that goes with a mood.
struct PipFace: View {
    let mood: Pip.Mood
    var gaze = CGVector.zero
    let scale: CGFloat
    let tint: Color
    /// Room for each eye, and the camera between them.
    let ear: CGFloat
    let gap: CGFloat
    /// Out of sight: no blinking, so nothing wakes the app up.
    var paused = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let move = PipMove(mood)
        HStack(spacing: 0) {
            PipEye(mood: mood, gaze: gaze, scale: scale, tint: tint, reduceMotion: reduceMotion, paused: paused)
                .frame(width: ear)
            Color.clear.frame(width: gap)
            PipEye(mood: mood, gaze: gaze, scale: scale, tint: tint, reduceMotion: reduceMotion, paused: paused, isRight: true)
                .frame(width: ear)
        }
        // Runs once when the mood changes, then rests: nothing loops while you work.
        .keyframeAnimator(initialValue: CGSize.zero, trigger: reduceMotion || paused ? nil : mood) { face, offset in
            face.offset(x: offset.width * scale, y: offset.height * scale)
        } keyframes: { _ in
            KeyframeTrack(\.width) {
                for step in move.sideways { CubicKeyframe(step, duration: 0.07) }
                CubicKeyframe(0, duration: 0.07)
            }
            KeyframeTrack(\.height) {
                for step in move.down { CubicKeyframe(step, duration: move.beat) }
                SpringKeyframe(0, duration: 0.3, spring: .init(duration: 0.3, bounce: 0.3))
            }
        }
    }
}

/// How the face moves as a mood begins, in points.
private struct PipMove {
    var sideways: [CGFloat] = []
    var down: [CGFloat] = []
    var beat = 0.12

    init(_ mood: Pip.Mood) {
        switch mood {
        case .perky, .loved: down = [1.5, -3]
        case .eager, .happy, .tunedIn: down = [-2]
        case .surprised: down = [1, -4]
        // A slow stretch.
        case .refreshed: (down, beat) = ([2, 2, -2], 0.3)
        case .sorry: (down, beat) = ([1.5, 1.5], 0.25)
        // A shiver of about a second.
        case .chilly: sideways = (0..<14).map { $0.isMultiple(of: 2) ? 1 : -1 }
        // Nods for about eight seconds, then just listens.
        case .grooving: (down, beat) = ((0..<30).map { $0.isMultiple(of: 2) ? 1.5 : -0.5 }, 0.27)
        case .yawning: (down, beat) = ([-1.5, -1.5, 1], 0.4)
        default: break
        }
    }
}

/// One eye. Open eyes blink on their own clock; the rest hold a shape, and the right one carries
/// the small extra that makes it clear (a z, a bead of sweat, a bolt, a note, a snowflake).
private struct PipEye: View {
    let mood: Pip.Mood
    let gaze: CGVector
    let scale: CGFloat
    let tint: Color
    let reduceMotion: Bool
    var paused = false
    var isRight = false
    @State private var blinking = false
    @State private var blinkCount = 0

    private var blinks: Bool { [.awake, .curious, .eager, .bored, .chilly].contains(mood) }

    var body: some View {
        ZStack {
            eye
            if isRight { extra }
        }
        .task(id: paused ? nil : mood) { await blinkLoop() }
    }

    @ViewBuilder
    private var eye: some View {
        switch mood {
        case .happy, .grooving, .tunedIn:
            HappyArc()
                .stroke(tint, style: StrokeStyle(lineWidth: 2.2 * scale, lineCap: .round))
                .frame(width: 9.5 * scale, height: 4.5 * scale)
        case .loved:
            Image(systemName: "heart.fill")
                .font(.system(size: 10 * scale))
                .foregroundStyle(NeonPalette.pink)
        case .sorry:
            // The outer corner droops, like a puppy's.
            SadEye(outerIsRight: isRight)
                .fill(tint)
                .frame(width: 8 * scale, height: 10 * scale)
                .offset(y: 1 * scale)
        case .asleep:
            lid(width: 8.5, height: 2, y: 2, dim: true)
        case .yawning:
            lid(width: 8.5, height: isRight ? 5 : 2, y: 2, dim: true)
        case .hot:
            lid(width: 7.5, height: 5, y: 1.5)
        case .drowsy:
            lid(width: 7.5, height: 3.3, y: 2.5, dim: true)
        case .hushed:
            lid(width: 7.5, height: 5.5, y: 0)
        case .surprised:
            Circle().fill(tint).frame(width: 10 * scale, height: 10 * scale)
        case .bored:
            lid(width: 7.5, height: blinking ? 1.5 : 6, y: 2)
        case .awake, .curious, .eager, .perky, .chilly, .expectant, .refreshed:
            Capsule()
                .fill(tint)
                .frame(width: (mood == .chilly ? 6 : mood == .eager ? 8.5 : 7.5) * scale, height: (blinking ? 1.5 : openHeight) * scale)
                .offset(x: look.dx * 2.5 * scale, y: look.dy * 1.5 * scale)
        }
    }

    /// A coming meeting has both eyes on the spot where it was announced.
    private var look: CGVector { mood == .expectant ? CGVector(dx: isRight ? -1 : 1, dy: 1) : gaze }

    private var openHeight: CGFloat {
        switch mood {
        case .curious, .eager: 13
        case .perky, .refreshed: 12
        case .chilly: 9
        default: 11
        }
    }

    /// A lowered lid: a short, wide eye that sits low.
    private func lid(width: CGFloat, height: CGFloat, y: CGFloat, dim: Bool = false) -> some View {
        Capsule()
            .fill(tint.opacity(dim ? 0.85 : 1))
            .frame(width: width * scale, height: height * scale)
            .offset(x: gaze.dx * 2.5 * scale, y: (y + gaze.dy) * scale)
    }

    @ViewBuilder
    private var extra: some View {
        switch mood {
        case .asleep:
            Text(verbatim: "z")
                .font(.system(size: 7 * scale, weight: .heavy, design: .rounded))
                .foregroundStyle(tint.opacity(0.8))
                .offset(x: 6 * scale, y: -5 * scale)
        case .hot: symbol("drop.fill", NeonPalette.cyan)
        case .perky: symbol("bolt.fill", NotchColor.green, size: 6.5)
        case .grooving: symbol("music.note", tint.opacity(0.8), size: 6.5)
        case .tunedIn: symbol("headphones", tint.opacity(0.8), size: 6.5)
        case .hushed: symbol("mic.slash.fill", NotchColor.red, size: 6.5)
        case .refreshed: symbol("sparkles", NotchColor.green, size: 6.5)
        case .chilly: symbol("snowflake", NeonPalette.cyan, size: 6.5)
        default: EmptyView()
        }
    }

    private func symbol(_ name: String, _ color: Color, size: CGFloat = 5) -> some View {
        Image(systemName: name)
            .font(.system(size: size * scale, weight: .bold))
            .foregroundStyle(color)
            .offset(x: 7.5 * scale, y: -5 * scale)
            .transition(.scale(scale: 0.4).combined(with: .opacity))
    }

    /// Both eyes count blinks from the same seeds, so they close together.
    private func blinkLoop() async {
        // A mood can change mid-blink; the next one starts with its eyes open.
        blinking = false
        guard blinks, !reduceMotion, !paused else { return }
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(Pip.blinkInterval(seed: blinkCount)))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.06)) { blinking = true }
            try? await Task.sleep(for: .milliseconds(110))
            withAnimation(.easeOut(duration: 0.1)) { blinking = false }
            blinkCount += 1
        }
    }
}

/// An eye whose upper lid slopes down towards the outside.
private struct SadEye: Shape {
    let outerIsRight: Bool

    func path(in rect: CGRect) -> Path {
        let eye = Path(roundedRect: rect, cornerRadius: rect.width / 2, style: .continuous)
        let low = rect.minY + rect.height * 0.55
        var lid = Path()
        lid.move(to: CGPoint(x: rect.minX, y: outerIsRight ? rect.minY : low))
        lid.addLine(to: CGPoint(x: rect.maxX, y: outerIsRight ? low : rect.minY))
        lid.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        lid.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        lid.closeSubpath()
        return eye.intersection(lid)
    }
}

/// "^": an upturned arc for a smiling eye.
private struct HappyArc: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control: CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.6))
        return path
    }
}
