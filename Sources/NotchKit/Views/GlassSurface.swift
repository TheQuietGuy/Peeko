import AppKit
import SwiftUI

/// The Glass theme's surface: the same shapes as `IslandSurface`, made of clear glass instead of
/// black. What's behind shows through the whole slab, blurred and bent at the edges; an even smoke
/// keeps white text readable, a little deeper at the top where it meets the camera, and light
/// catches the rim. Closed, it's the plain black notch.
struct GlassSurface: View, Animatable {
    var layout: IslandLayout
    /// 0 clear … 1 fully tinted: how dark the smoke in the glass is.
    var tint: Double
    /// The playing song's colour: it tints the glass and glows under the shape.
    var songColor: Color? = nil
    /// The pointer is on the notch or it's open: keep the glass ready, only faded. Making it the
    /// moment the notch starts to open costs a few frames, so the opening would start with a
    /// jump; keeping it all the time would cost graphics work while music plays for hours.
    var prepared: Bool = false
    /// Neon's glass: violet smoke instead of black, and nothing held back over the camera. The
    /// hardware notch shows through as what it is.
    var neon = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    nonisolated var animatableData: AnimatableVector {
        get { layout.animatableData }
        set { layout.animatableData = newValue }
    }

    var body: some View {
        let opacity = min(1, layout.pillOpacity * 20)
        let hasBubble = layout.bubble.width > 0.5 && layout.bubble.height > 0.5
        let amount = glassAmount
        ZStack(alignment: .topLeading) {
            if let songColor, opacity > 0.001 {
                // The song's glow, cast from a hairline edge so the glass itself carries no
                // shadow (a shadow over glass would have to redraw it every frame).
                pillShape
                    .stroke(songColor.opacity(0.6), lineWidth: 1)
                    .shadow(color: songColor.opacity(0.6), radius: 12, y: 3)
                    .placed(in: layout.pill)
                    .transition(.opacity.animation(.smooth(duration: 0.6).gentle))
            }
            if prepared || amount > 0.001 {
                glass
                    .opacity(opacity > 0.001 ? amount : 0)
            }
            if opacity > 0.001 {
                if amount > 0.001 {
                    ZStack(alignment: .topLeading) {
                        smoke
                        rim
                    }
                    .opacity(opacity * amount)
                }
                // The closed notch, its activities and short alerts stay plain black: glass edges
                // there would draw a light line around the camera.
                if amount < 0.999 {
                    pillShape
                        .fill(Color.black.opacity(opacity * (1 - amount)))
                        .placed(in: layout.pill)
                }
            }
            if hasBubble {
                layout.bubblePath
                    .fill(Color.black)
            }
        }
        .frame(width: layout.canvasSize.width, height: layout.canvasSize.height, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var pillShape: IslandShape {
        IslandShape(topRadius: layout.topRadius, bottomRadius: layout.bottomRadius, flare: layout.flare)
    }

    /// 0 while the shape is about notch-sized (closed, an activity, a short alert), rising to 1 as
    /// it opens, so the glass grows in with the opening instead of switching on.
    private var glassAmount: Double {
        let closed = max(layout.notchBand, 32) + 14
        return min(max((layout.pill.height - closed) / 44, 0), 1)
    }

    /// How much the smoke darkens what's behind. Measured over a pure white window, 0.5 gives white
    /// text 4.3:1 and 0.6 gives 5.8:1; the middle of the slider sits between. Solid for people who
    /// ask macOS for less transparency or more contrast.
    nonisolated static func smokeDepth(tint: Double, solid: Bool) -> Double {
        solid ? 0.95 : 0.25 + 0.55 * min(max(tint, 0), 1)
    }

    @ViewBuilder
    private var glass: some View {
        if #available(macOS 26.0, *) {
            // Liquid Glass at its clearest. It samples what's behind the window even though the
            // notch's panel is never the key window.
            Color.clear
                .glassEffect(.clear.tint(songColor?.opacity(0.22)), in: pillShape)
                .placed(in: layout.pill)
        } else {
            FrostedGlass(shape: pillShape)
                .overlay((songColor ?? .clear).opacity(0.08).clipShape(pillShape))
                .placed(in: layout.pill)
        }
    }

    /// Even smoke through the slab, easing in from a deeper shade at the top, with a faint sheen
    /// along the bottom.
    private var smoke: some View {
        let solid = reduceTransparency || contrast == .increased
        // Neon keeps its deep violet: the tube is the show, not what's behind it.
        let depth = neon && !solid ? 0.82 : Self.smokeDepth(tint: tint, solid: solid)
        let colour = neon ? Color(red: 0.05, green: 0.02, blue: 0.13) : .black
        let top = min(1, depth + 0.22)
        // Gradient views clipped by the shape, rather than a shape filled with a gradient: the
        // graphics card draws these as the shape changes every frame, instead of the CPU.
        return ZStack {
            LinearGradient(
                stops: [
                    .init(color: colour.opacity(top), location: 0),
                    .init(color: colour.opacity(min(1, depth + 0.06)), location: 0.3),
                    .init(color: colour.opacity(depth), location: 0.6),
                    .init(color: colour.opacity(depth), location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            LinearGradient(
                stops: [
                    .init(color: .white.opacity(0), location: 0.7),
                    .init(color: (songColor ?? .white).opacity(0.1), location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .clipShape(pillShape)
        .placed(in: layout.pill)
    }

    /// Light caught by the edge: bright along the bottom and the lower corners, gone at the top
    /// where the glass meets the screen's edge, with a softer second line just inside for thickness.
    private var rim: some View {
        let light = songColor ?? .white
        let fade = LinearGradient(
            stops: [
                .init(color: light.opacity(0), location: 0),
                .init(color: light.opacity(0.16), location: 0.35),
                .init(color: light.opacity(0.7), location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        return ZStack {
            fade.mask(pillShape.stroke(lineWidth: 1))
            fade.opacity(0.25).mask(pillShape.stroke(lineWidth: 5)).mask(pillShape)
        }
        .placed(in: layout.pill)
    }
}

/// Before Liquid Glass (macOS 14 and 15): the window's blurred backdrop.
private struct FrostedGlass<S: Shape>: View {
    var shape: S

    var body: some View {
        BackdropBlur()
            .clipShape(shape)
    }
}

/// Blurs whatever is behind the window. Always "active": the notch's panel never becomes the key
/// window, and an inactive backdrop turns flat grey.
private struct BackdropBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

private extension View {
    /// Sizes the view to `rect` and puts it there, in a top-left-aligned container.
    func placed(in rect: CGRect) -> some View {
        frame(width: max(rect.width, 1), height: max(rect.height, 1))
            .padding(.leading, rect.minX)
            .padding(.top, rect.minY)
    }
}
