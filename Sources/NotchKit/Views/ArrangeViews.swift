import SwiftUI

/// Arrange Windows: a little screen per place; click one and the window in front goes there.
struct ArrangePanelBody: View {
    let model: IslandModel
    @Environment(\.notchScale) private var s

    var body: some View {
        let arranger = model.arranger
        if WindowArranger.hasAccess {
            let columns = Array(repeating: GridItem(.flexible(), spacing: 6 * s), count: 8)
            LazyVGrid(columns: columns, spacing: 6 * s) {
                ForEach(WindowSpot.allCases) { spot in
                    ArrangeTile(name: spot.title) { arranger.arrange(spot) } picture: { SpotPicture(share: spot.share) }
                }
                ArrangeTile(name: String(localized: "Next screen"), isEnabled: NSScreen.screens.count > 1) { arranger.toNextScreen() } picture: {
                    Image(systemName: "rectangle.on.rectangle").notchFont(15 * s, weight: .regular)
                }
                ArrangeTile(name: String(localized: "Put back"), isEnabled: arranger.canUndo) { arranger.undo() } picture: {
                    Image(systemName: "arrow.uturn.backward").notchFont(15 * s, weight: .regular)
                }
            }
            .overlay(alignment: .bottom) {
                if let problem = arranger.problem {
                    Text(problem)
                        .notchFont(12 * s, weight: .semibold)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12 * s)
                        .frame(height: 26 * s)
                        .background(Capsule().fill(Color(white: 0.16)))
                        .transition(.opacity)
                }
            }
            .animation(.smooth(duration: 0.25).gentle, value: arranger.problem)
        } else {
            ConnectPrompt(text: "To move other apps' windows, Peeko needs Accessibility access. Then open this page again.", button: "Allow…", tint: NotchColor.blue) {
                AccessibilityAccess.ask()
            }
        }
    }
}

private struct ArrangeTile<Picture: View>: View {
    let name: String
    var isEnabled = true
    let action: () -> Void
    @ViewBuilder let picture: Picture
    @State private var isHovering = false
    @Environment(\.notchScale) private var s

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5 * s) {
                picture.frame(width: 32 * s, height: 21 * s)
                ViewThatFits(in: .horizontal) {
                    ForEach([9.5, 8.5, 7.5, 6.5], id: \.self) { Text(name).notchFont($0 * s, weight: .medium).lineLimit(1) }
                }
            }
            .foregroundStyle(.white.opacity(0.92))
            .frame(maxWidth: .infinity)
            .frame(height: 56 * s)
            .background(NotchStyle.card(s).fill(isHovering && isEnabled ? NotchStyle.cardHover : NotchStyle.cardFill))
            .contentShape(NotchStyle.card(s))
            .opacity(isEnabled ? 1 : 0.4)
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(!isEnabled)
        .onHover { isHovering = $0 }
        .accessibilityLabel(Text(name))
    }
}

/// A tiny screen with the filled part lit.
private struct SpotPicture: View {
    let share: CGRect
    @Environment(\.notchScale) private var s
    @Environment(\.glyph) private var glyph

    var body: some View {
        GeometryReader { geometry in
            let inner = CGRect(origin: .zero, size: geometry.size).insetBy(dx: 2 * s, dy: 2 * s)
            RoundedRectangle(cornerRadius: 4 * s, style: .continuous).strokeBorder(.white.opacity(0.35), lineWidth: 1)
            RoundedRectangle(cornerRadius: 2.5 * s, style: .continuous)
                .fill(glyph ? .white : NotchColor.blue)
                .frame(width: inner.width * share.width - 1, height: inner.height * share.height - 1)
                .offset(x: inner.minX + inner.width * share.minX + 0.5, y: inner.minY + inner.height * share.minY + 0.5)
        }
    }
}
