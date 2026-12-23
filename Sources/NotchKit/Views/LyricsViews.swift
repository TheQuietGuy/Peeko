import AppKit
import SwiftUI
// Translation exists from macOS 15; weakly linked so Peeko still opens on macOS 14.
@_weakLinked import Translation

/// Lyrics are set in the system font, in the theme's voice of it (Rounded on Glass, Mono on Dot
/// Matrix, Expanded on Brutal, Condensed on Neon): still SF, tuned for reading at small sizes.
/// Brutal leans a little bolder.
private func lyricFont(_ size: CGFloat, bold: Bool, theme: NotchTheme) -> Font {
    theme.font(size: size, weight: bold ? .bold : .semibold)
}

/// The line of the song being sung now, sliding up as the next one starts. Between lines it
/// shows what's playing.
struct LyricsLine: View {
    static let lead: TimeInterval = 0.3
    let lyrics: SyncedLyrics
    let service: NowPlayingService
    var size: CGFloat
    var alignment: Alignment = .center
    /// Seconds added to the song's position (the per-song nudge).
    var offset: TimeInterval = 0
    /// Each line in Latin letters, when romanisation is on (empty otherwise).
    var romanized: [String?] = []
    @Environment(\.glyph) private var glyph
    @Environment(\.notchTheme) private var theme

    var body: some View {
        let info = service.info
        let shift = Self.lead + offset
        // Redraws only as each line starts (the view is rebuilt when the song pauses or seeks).
        // A touch early, so a line appears as it's sung rather than just after.
        let now = Date()
        let starts = info.flatMap { info in
            info.isPlaying ? info.elapsed(at: now).map { lyrics.upcomingStarts(after: $0 + shift, rate: info.playbackRate, now: now) } : nil
        } ?? []
        TimelineView(.explicit([now] + starts)) { context in
            let index = info?.elapsed(at: context.date).flatMap { lyrics.index(at: $0 + shift + 0.01) }
            let text = index.map { lyrics.lines[$0].text } ?? ""
            // Before the first line and in instrumental breaks: what's playing, not a bare note.
            let between = [info?.title, info?.artist].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            let shown = text.isEmpty ? (between.isEmpty ? "♪" : between) : (index.flatMap { romanized.indices.contains($0) ? romanized[$0] : nil } ?? text)
            ZStack {
                LyricText(
                    text: shown,
                    size: size,
                    color: text.isEmpty ? NotchColor.secondaryText : .white,
                    alignment: alignment,
                    seconds: index.map { lyrics.duration(of: $0) } ?? 0
                )
                    // The text too: a new song's title during an intro is a new line to measure.
                    .id("\(index ?? -1)|\(shown)")
                    .transition(.asymmetric(
                        insertion: .move(edge: .bottom).combined(with: .opacity),
                        removal: .move(edge: .top).combined(with: .opacity)
                    ))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
            .clipped()
            .animation(glyph ? .linear(duration: 0.12) : .smooth(duration: 0.35), value: index)
            .accessibilityElement()
            .accessibilityLabel(Text("Lyrics"))
            .accessibilityValue(Text(shown))
        }
    }
}

/// One line of lyrics. A line too long for its space glides left partway through, so the end
/// is read before the next line arrives, with its edges fading instead of cutting off.
private struct LyricText: View {
    let text: String
    let size: CGFloat
    let color: Color
    let alignment: Alignment
    /// How long the line is sung for.
    let seconds: TimeInterval
    @State private var overflow: CGFloat = 0
    @State private var scrolled = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.brutal) private var brutal
    @Environment(\.glyph) private var glyph
    @Environment(\.notchTheme) private var theme
    @Environment(\.neon) private var neon

    var body: some View {
        GeometryReader { box in
            Text(text)
                .font(lyricFont(size, bold: brutal || glyph, theme: theme))
                .foregroundStyle(color)
                .themeStyled(size: size, tubeGlow: true)
                .lineLimit(1)
                .fixedSize()
                .background(GeometryReader { line in
                    Color.clear.onAppear { overflow = max(0, (line.size.width - box.size.width).rounded(.up)) }
                })
                .offset(x: scrolled ? -overflow : 0)
                .frame(width: box.size.width, height: box.size.height, alignment: overflow > 0 ? .leading : alignment)
                .mask(fade(width: box.size.width))
        }
        .task(id: overflow) {
            guard overflow > 0 else { return }
            // Time to read the start, then one short glide to the end.
            try? await Task.sleep(for: .seconds(LyricsScroll.delay(lineSeconds: seconds)))
            withAnimation(reduceMotion ? nil : .smooth(duration: LyricsScroll.glide)) { scrolled = true }
        }
    }

    private func fade(width: CGFloat) -> some View {
        let edge = overflow > 0 ? min(10 / max(width, 1), 0.2) : 0
        return LinearGradient(
            stops: [
                .init(color: scrolled ? .clear : .black, location: 0),
                .init(color: .black, location: edge),
                .init(color: .black, location: 1 - edge),
                .init(color: scrolled ? .black : .clear, location: 1),
            ],
            startPoint: .leading, endPoint: .trailing
        )
    }
}

// MARK: Lyrics page

/// Several lines at once in the music view, like a lyrics screen: the line being sung large and
/// filling with colour as it's sung, the next ones waiting, the last one fading out. Click a line
/// to jump to it. Beside it: nudge the timing, romanise, copy a lyric card, hide wrong lyrics.
struct LyricsPage: View {
    let model: IslandModel
    let lyrics: SyncedLyrics
    @Environment(\.notchScale) private var s
    @Environment(\.glyph) private var glyph
    @Environment(\.notchTheme) private var theme
    @Environment(\.neon) private var neon
    @Environment(\.brutal) private var brutal
    /// Karaoke: just the line being sung, as big as it fits.
    @AppStorage("lyrics.bigLine") private var bigLine = false

    var body: some View {
        HStack(alignment: .top, spacing: 6 * s) {
            if bigLine {
                LyricsLine(lyrics: lyrics, service: model.nowPlaying, size: 30 * s, alignment: .leading,
                           offset: model.lyricsOffset, romanized: model.romanizedLines)
                    .frame(maxHeight: .infinity)
            } else if #available(macOS 15.0, *) {
                lines.modifier(TranslateLyrics(model: model, lyrics: lyrics))
            } else {
                lines
            }
            LyricsTools(model: model, lyrics: lyrics)
        }
    }

    private var lines: some View {
        let service = model.nowPlaying
        let info = service.info
        let shift = LyricsLine.lead + model.lyricsOffset
        let now = Date()
        let starts = info.flatMap { info in
            info.isPlaying ? info.elapsed(at: now).map { lyrics.upcomingStarts(after: $0 + shift, rate: info.playbackRate, now: now) } : nil
        } ?? []
        return TimelineView(.explicit([now] + starts)) { context in
            let elapsed = (info?.elapsed(at: context.date) ?? 0) + shift
            let current = lyrics.index(at: elapsed + 0.01)
            GeometryReader { box in
                let rowHeight = (22 * s).rounded()
                // The sung line is taller when its translation shows under it.
                let currentHeight = current.flatMap(model.translatedLine) != nil ? (rowHeight * 1.75).rounded() : rowHeight
                // The sung line sits a third of the way down, with one line of what came before.
                let anchor = (box.size.height * 0.34).rounded()
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(lyrics.lines.indices, id: \.self) { index in
                        let line = lyrics.lines[index]
                        Button {
                            service.seek(to: max(0, line.time - model.lyricsOffset))
                        } label: {
                            let height = index == current ? currentHeight : rowHeight
                            row(for: line, index: index, current: current, info: info, at: context.date,
                                shift: shift)
                                .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .offset(y: anchor - CGFloat(current ?? -1) * rowHeight - currentHeight / 2)
                .animation(glyph ? .linear(duration: 0.15) : .spring(response: 0.5, dampingFraction: 0.86), value: current)
            }
            .clipped()
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.14),
                                        .init(color: .black, location: 0.8), .init(color: .clear, location: 1)],
                                 startPoint: .top, endPoint: .bottom))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Lyrics"))
    }

    @ViewBuilder
    private func row(for line: SyncedLyrics.Line, index: Int, current: Int?, info: NowPlayingInfo?, at date: Date,
                     shift: TimeInterval) -> some View {
        let size = 15 * s
        let font = lyricFont(size, bold: brutal || glyph, theme: theme)
        let text = model.romanizedLine(index) ?? line.text
        if line.text.isEmpty {
            // An instrumental break: three dots that fill as it passes.
            Interlude(isCurrent: index == current, seconds: lyrics.duration(of: index),
                      elapsed: (info?.elapsed(at: date) ?? 0) + shift - line.time, isPlaying: info?.isPlaying == true)
        } else if index == current {
            HStack(spacing: 5 * s) {
                if glyph {
                    // Nothing's one red dot marks the line being sung.
                    Circle().fill(GlyphPalette.red).frame(width: 4 * s, height: 4 * s)
                }
                VStack(alignment: .leading, spacing: 1 * s) {
                SweepText(text: text, font: font, style: glyph ? .none : brutal ? .underline : .fill,
                          seconds: lyrics.singing(of: index),
                          // The sung position, without the lead that shows a line a touch early.
                          elapsed: (info?.elapsed(at: date) ?? 0) + shift - LyricsLine.lead - line.time,
                          rate: info?.playbackRate ?? 1,
                          isPlaying: info?.isPlaying == true)
                    // Rebuilt when the song pauses, resumes or jumps (a seek sets a new sample time).
                    .id("\(index)-\(info?.isPlaying == true)-\(info?.sampledAt?.timeIntervalSinceReferenceDate ?? 0)")
                    // The line being sung in the theme's style: dots, frost, plate or a glow in the tube's colour.
                    .themeStyled(size: size, tubeGlow: true)
                if let translated = model.translatedLine(index) {
                    Text(translated)
                        .notchFont(size * 0.78, weight: .medium)
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                }
            }
            .transition(.identity)
        } else {
            Text(text)
                .font(font)
                .foregroundStyle(.white.opacity(index < (current ?? -1) ? 0.3 : 0.5))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .themeStyled(size: size, glows: false)
                .scaleEffect(0.94, anchor: .leading)
        }
    }
}

/// The line being sung, marked as it's sung over the time its words take: filling with white
/// (Black, Glass), a thick white bar running under it (Brutal), or simply lit (Dot Matrix). Drawn
/// on a 30 fps clock that stops when the line is full, so a 120 Hz screen doesn't redraw it 120
/// times a second. It only exists while the lyrics are open, so a closed notch costs nothing.
private struct SweepText: View {
    enum Style { case fill, underline, none }
    let text: String
    let font: Font
    let style: Style
    let seconds: TimeInterval
    /// How far into the line the song is already (negative: not sung yet).
    let elapsed: TimeInterval
    let rate: Double
    let isPlaying: Bool
    /// When this line appeared (the view is rebuilt on pause, resume and seek).
    @State private var shownAt = Date()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.notchScale) private var s

    var body: some View {
        let animates = isPlaying && !reduceMotion && style != .none
        let end = LyricSweep.end(seconds: seconds, elapsed: elapsed, rate: rate, shownAt: shownAt)
        TimelineView(.explicit(animates ? AnimationClock.frames(from: shownAt, to: end) : [shownAt])) { context in
            let sung = reduceMotion ? 1 : LyricSweep.progress(
                seconds: seconds, elapsed: elapsed, rate: rate, playing: isPlaying, shownAt: shownAt, at: context.date
            )
            marked(sung)
        }
    }

    @ViewBuilder
    private func marked(_ sung: CGFloat) -> some View {
        let base = Text(text).font(font).lineLimit(1).minimumScaleFactor(0.7)
        switch style {
        case .none:
            base.foregroundStyle(.white)
        case .fill:
            base.foregroundStyle(.white.opacity(0.4))
                .overlay(alignment: .leading) {
                    base.foregroundStyle(.white)
                        .mask(alignment: .leading) { progressBar(sung) }
                }
        case .underline:
            base.foregroundStyle(.white)
                .overlay(alignment: .bottomLeading) {
                    progressBar(sung)
                        .frame(height: 2.5 * s)
                        .offset(y: 3 * s)
                }
        }
    }

    private func progressBar(_ sung: CGFloat) -> some View {
        GeometryReader { box in
            Rectangle().fill(.white).frame(width: box.size.width * sung)
        }
    }
}

/// Three dots for an instrumental break, filling one by one as it passes.
private struct Interlude: View {
    let isCurrent: Bool
    let seconds: TimeInterval
    let elapsed: TimeInterval
    let isPlaying: Bool
    @Environment(\.notchScale) private var s

    var body: some View {
        let progress = isCurrent && seconds > 0 ? min(max(elapsed / seconds, 0), 1) : 0
        // Redraw at each dot's moment only.
        let now = Date()
        let marks = isCurrent && isPlaying ? (1...3).map { now.addingTimeInterval(seconds * Double($0) / 3.5 - elapsed) }.filter { $0 > now } : []
        TimelineView(.explicit([now] + marks)) { context in
            let passed = isCurrent ? progress + (isPlaying ? context.date.timeIntervalSince(now) / max(seconds, 0.1) : 0) : 0
            HStack(spacing: 5 * s) {
                ForEach(0..<3, id: \.self) { dot in
                    Circle()
                        .fill(.white.opacity(passed * 3.5 > Double(dot + 1) ? 0.95 : 0.3))
                        .frame(width: 6 * s, height: 6 * s)
                }
            }
            .scaleEffect(isCurrent ? 1 : 0.85, anchor: .leading)
            .animation(.smooth(duration: 0.3).gentle, value: passed)
        }
        .accessibilityLabel(Text("Instrumental"))
    }
}

/// Beside the lyrics page: back to the controls, nudge the timing, romanise, copy a card, hide.
private struct LyricsTools: View {
    let model: IslandModel
    let lyrics: SyncedLyrics
    @State private var copied = false
    @AppStorage("lyrics.bigLine") private var bigLine = false
    @Environment(\.notchScale) private var s

    var body: some View {
        let offset = model.lyricsOffset
        let canRomanize = model.romanizedLines.contains { $0 != nil }
        VStack(spacing: 2 * s) {
            tool("playpause.fill", "Back to the controls") { model.showsLyricsPage = false }
            tool("minus", "Lyrics are early: show them later") { model.nudgeLyrics(by: -0.25) }
            // "≈": the timing is guessed from plain lyrics, so the buttons around it matter more.
            Text((lyrics.estimated ? "≈" : "") + (offset == 0 ? "0s" : String(format: "%+.2fs", offset)))
                .font(.system(size: 9 * s, weight: .semibold))
                .foregroundStyle(offset == 0 ? NotchColor.secondaryText : .white)
                .help(lyrics.estimated ? "Approximate timing, guessed from plain lyrics. Nudge with − and +" : "How far this song's lyrics are moved")
            tool("plus", "Lyrics are late: show them sooner") { model.nudgeLyrics(by: 0.25) }
            // The rest in one menu, so the column fits beside the lines whatever the song.
            Menu {
                if #available(macOS 15.0, *), model.lyricsLanguage != nil {
                    Toggle("Translate on This Mac", isOn: Binding(get: { model.settings.translateLyrics },
                                                                    set: { model.settings.translateLyrics = $0 }))
                }
                if canRomanize {
                    Toggle("Latin Letters", isOn: Binding(get: { model.settings.romanizeLyrics },
                                                         set: { model.settings.romanizeLyrics = $0 }))
                }
                Toggle("Big Line (Karaoke)", isOn: $bigLine)
                Button("Copy Lyric Card") {
                    if model.copyLyricCard() {
                        copied = true
                        Task { try? await Task.sleep(for: .seconds(1.5)); copied = false }
                    }
                }
                Divider()
                Button("Wrong Lyrics? Hide for This Song") { model.hideLyricsForSong() }
            } label: {
                Image(systemName: copied ? "checkmark" : "ellipsis")
                    .notchFont(10 * s, weight: .semibold)
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(width: 20 * s, height: 15 * s)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("More: translate, Latin letters, lyric card, hide")
        }
        .frame(width: 22 * s)
    }

    private func tool(_ symbol: String, _ help: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .notchFont(10 * s, weight: .semibold)
                .foregroundStyle(.white.opacity(0.75))
                .frame(width: 20 * s, height: 15 * s)
                .contentShape(Rectangle())
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(PressableButtonStyle())
        .help(help)
        .accessibilityLabel(Text(help))
    }
}

/// Translates the song's lyrics once, on this Mac, when translation is on and they're in another
/// language. macOS asks to download the language the first time.
@available(macOS 15.0, *)
private struct TranslateLyrics: ViewModifier {
    let model: IslandModel
    let lyrics: SyncedLyrics
    @State private var configuration: TranslationSession.Configuration?

    func body(content: Content) -> some View {
        let song = model.lyricsSongKey
        let needed = model.settings.translateLyrics && model.lyricsLanguage != nil && model.lyricTranslation?.song != song
        content
            .translationTask(configuration) { session in
                guard let song else { return }
                let wanted = lyrics.lines.enumerated().compactMap { index, line in
                    line.text.isEmpty ? nil : TranslationSession.Request(sourceText: line.text, clientIdentifier: String(index))
                }
                var lines = [String?](repeating: nil, count: lyrics.lines.count)
                // The session and requests are used only here, once, and never shared.
                nonisolated(unsafe) let session = session
                nonisolated(unsafe) let requests = wanted
                do {
                    for response in try await session.translations(from: requests) {
                        if let index = response.clientIdentifier.flatMap(Int.init), lines.indices.contains(index) {
                            lines[index] = response.targetText
                        }
                    }
                } catch {
                    // Not available or declined: remembered below, so it isn't asked again.
                }
                // The notch closed mid-way: try again next time, rather than give up on the song.
                guard !Task.isCancelled else { return }
                model.lyricTranslation = (song, lines)
            }
            .task(id: needed ? song : nil) {
                let next = needed ? TranslationSession.Configuration(source: model.lyricsLanguage.map { Locale.Language(identifier: $0) }) : nil
                // A new song in the same language makes an equal configuration, which wouldn't
                // run the translation again; invalidating it does.
                if let next, next == configuration { configuration?.invalidate() } else { configuration = next }
            }
    }
}

// MARK: Lyric card

/// A picture to share: the line being sung, big, over the album's colours, with the song under it.
struct LyricCard: View {
    let line: String
    let title: String
    let artist: String
    let artwork: NSImage?
    let accent: Color

    var body: some View {
        ZStack(alignment: .topLeading) {
            accent
            LinearGradient(colors: [.black.opacity(0.1), .black.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 14) {
                    Group {
                        if let artwork {
                            Image(nsImage: artwork).resizable().aspectRatio(contentMode: .fill)
                        } else {
                            Rectangle().fill(.white.opacity(0.2))
                        }
                    }
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).notchFont(19, weight: .bold)
                        Text(artist).notchFont(16, weight: .medium).opacity(0.75)
                    }
                    .lineLimit(1)
                }
                Spacer(minLength: 24)
                Text(line)
                    .notchFont(40, weight: .bold)
                    .tracking(-0.6)
                    .lineSpacing(2)
                    .minimumScaleFactor(0.5)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 24)
                Text("Peeko").notchFont(14, weight: .semibold).opacity(0.6)
            }
            .foregroundStyle(.white)
            .padding(36)
        }
        .frame(width: 540, height: 675)
    }
}
