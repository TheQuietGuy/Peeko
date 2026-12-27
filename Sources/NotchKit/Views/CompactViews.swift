import SwiftUI

/// Leading and trailing views either side of the empty middle, like ActivityKit's compact form.
struct CompactView: View {
    let model: IslandModel
    let kind: ActivityKind
    let size: CGSize
    /// Middle width kept clear for the camera.
    let cameraGap: CGFloat
    @Environment(\.notchScale) private var sizeScale

    var body: some View {
        // Timed lyrics hang one line under the music's row, as tall as the layout made room for.
        let lyrics = kind == .nowPlaying && model.showsLyrics ? model.lyrics.current : nil
        // So does what you said you're doing, under a labelled stopwatch.
        let anchor = kind == .stopwatch ? model.stopwatch.label : nil
        let lyricsHeight = kind == .captions ? (IslandMetrics.compactCaptions * sizeScale).rounded()
            : lyrics == nil && anchor == nil ? 0 : (IslandMetrics.compactLyrics * sizeScale).rounded()
        let rowHeight = size.height - lyricsHeight
        let scale = CompactScale(height: rowHeight, size: sizeScale)
        let edge = scale.padding + 2
        // Each side gets the space between the outer edge and the camera, minus a little air.
        let side = max(0, (size.width - cameraGap) / 2 - edge - (cameraGap > 0 ? 4 : 3))
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                leading(scale)
                    .frame(width: side, alignment: .leading)
                Spacer(minLength: 0)
                trailing(scale)
                    .frame(width: side, alignment: .trailing)
            }
            .padding(.horizontal, edge)
            .frame(width: size.width, height: rowHeight)
            if let lyrics {
                LyricsLine(lyrics: lyrics, service: model.nowPlaying, size: (11 * sizeScale).rounded(),
                           offset: model.lyricsOffset, romanized: model.settings.romanizeLyrics ? model.romanizedLines : [])
                    .padding(.horizontal, edge + 6)
                    .padding(.bottom, 4 * sizeScale)
                    .frame(width: size.width, height: lyricsHeight)
            }
            if kind == .captions {
                CaptionLines(captions: model.captions)
                    .padding(.horizontal, edge + 6)
                    .padding(.bottom, 5 * sizeScale)
                    .frame(width: size.width, height: lyricsHeight)
            }
            if let anchor {
                Text(anchor)
                    .notchFont((11 * sizeScale).rounded(), weight: .semibold)
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, edge + 6)
                    .padding(.bottom, 4 * sizeScale)
                    .frame(width: size.width, height: lyricsHeight)
            }
        }
        .frame(width: size.width, height: size.height)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func leading(_ scale: CompactScale) -> some View {
        switch kind {
        case .nowPlaying:
            ArtworkView(
                artwork: model.nowPlaying.artwork,
                fallbackIcon: model.nowPlaying.appIcon,
                size: scale.icon,
                cornerRadius: scale.icon * 0.28
            )
            .accessibilityLabel(Text(model.nowPlaying.info?.title ?? ""))
        case .timer:
            let mode = model.timer.timer?.mode ?? .plain
            Image(systemName: mode.symbol)
                .notchFont(scale.fontSize + 1, weight: .semibold)
                .foregroundStyle(mode.tint)
                .accessibilityLabel(Text(mode.title))
        case .stopwatch:
            Image(systemName: model.stopwatch.label == nil ? "stopwatch.fill" : "scope")
                .notchFont(scale.fontSize + 1, weight: .semibold)
                .foregroundStyle(NotchColor.orange)
                .accessibilityLabel(Text(model.stopwatch.label ?? String(localized: "Stopwatch")))
        case .call:
            if let session = model.calls.session, !session.isCall {
                AppIconView(icon: model.calls.appIcon, symbol: "mic.fill", tint: NotchColor.orange, size: scale.icon)
                    .accessibilityLabel(Text(session.appName))
            } else {
                Image(systemName: model.calls.session?.usesCamera == true ? "video.fill" : "phone.fill")
                    .notchFont(scale.fontSize, weight: .semibold)
                    .foregroundStyle(NotchColor.green)
                    .accessibilityLabel(Text("On Call"))
            }
        case .download:
            DownloadCompactIcon(fontSize: scale.fontSize)
        case .aiUsage:
            Image(systemName: "sparkles")
                .notchFont(scale.fontSize, weight: .semibold)
                .foregroundStyle(NotchColor.orange)
                .accessibilityLabel(Text("AI Agent Usage"))
        case .captions:
            Image(systemName: "captions.bubble.fill")
                .notchFont(scale.fontSize, weight: .semibold)
                .foregroundStyle(NotchColor.yellow)
                .accessibilityLabel(Text("Live Captions"))
        case .card:
            let card = model.cards.running
            Image(systemName: card?.symbolName ?? ScriptCard.fallbackSymbol)
                .notchFont(scale.fontSize, weight: .semibold)
                .foregroundStyle(card?.color?.color ?? NotchColor.blue)
                .accessibilityLabel(Text(card?.title ?? ""))
        case .stats:
            StatsCompactValue(caption: "MEM", share: model.stats.snapshot.memoryTotal > 0 ? model.stats.snapshot.memory : nil, level: model.stats.snapshot.memoryPressure, fontSize: scale.fontSize)
        }
    }

    @ViewBuilder
    private func trailing(_ scale: CompactScale) -> some View {
        switch kind {
        case .nowPlaying:
            WaveformBars(
                color: NotchColor.accent(model.nowPlaying.accent),
                isPlaying: model.nowPlaying.info?.isPlaying == true,
                spectrum: model.spectrum
            )
            .frame(width: scale.icon, height: scale.icon * 0.78)
        case .timer:
            if let timer = model.timer.timer {
                CountdownText(timer: timer)
                    .notchFont(scale.fontSize, weight: .semibold)
                    .foregroundStyle(timer.mode.tint.opacity(timer.isPaused ? 0.6 : 1))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        case .stopwatch:
            let isRunning = model.stopwatch.stopwatch?.isRunning == true
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(TimeFormatting.clock(model.stopwatch.elapsed(at: context.date)))
                    .notchFont(scale.fontSize, weight: .semibold)
                    .foregroundStyle(NotchColor.orange.opacity(isRunning ? 1 : 0.6))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        case .call:
            if let session = model.calls.session {
                Text(session.startDate, style: .timer)
                    .notchFont(scale.fontSize, weight: .semibold)
                    .foregroundStyle(session.isCall ? NotchColor.green : NotchColor.orange)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        case .download:
            DownloadCompactValue(summary: model.downloadProgress.summary, fontSize: scale.fontSize)
        case .aiUsage:
            AIUsageCompactValue(remaining: model.aiUsage.visibleUsages(selected: model.settings.selectedAIProviders).flatMap(\.windows).compactMap(\.remainingPercent).min(), fontSize: scale.fontSize)
        case .captions:
            Image(systemName: model.captions.source.symbol)
                .notchFont(scale.fontSize, weight: .semibold)
                .foregroundStyle(NotchColor.secondaryText)
                .accessibilityLabel(Text(model.captions.source.title))
        case .card:
            if let card = model.cards.running {
                Text(card.progress.map { "\(Int(($0 * 100).rounded()))%" } ?? card.title)
                    .notchFont(scale.fontSize, weight: .semibold)
                    .foregroundStyle(card.color?.color ?? NotchColor.blue)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        case .stats:
            StatsCompactValue(caption: "CPU", share: model.stats.hasReading ? model.stats.snapshot.cpu : nil, fontSize: scale.fontSize, alignment: .trailing)
        }
    }
}

/// Content of the detached bubble for the second activity.
struct MinimalView: View {
    let model: IslandModel
    let kind: ActivityKind
    let diameter: CGFloat

    var body: some View {
        let inner = (diameter * 0.64).rounded()
        Group {
            switch kind {
            case .nowPlaying:
                if model.nowPlaying.artwork != nil || model.nowPlaying.appIcon != nil {
                    ArtworkView(artwork: model.nowPlaying.artwork, fallbackIcon: model.nowPlaying.appIcon, size: inner, cornerRadius: inner / 2)
                } else {
                    WaveformBars(color: NotchColor.accent(model.nowPlaying.accent), isPlaying: model.nowPlaying.info?.isPlaying == true, spectrum: model.spectrum)
                        .frame(width: inner * 0.7, height: inner * 0.6)
                }
            case .timer:
                TimerRing(model: model, diameter: inner)
            case .stopwatch:
                Image(systemName: "stopwatch.fill")
                    .notchFont(diameter * 0.4, weight: .semibold)
                    .foregroundStyle(NotchColor.orange)
            case .call:
                Image(systemName: model.calls.session?.usesCamera == true ? "video.fill" : "phone.fill")
                    .notchFont(diameter * 0.36, weight: .semibold)
                    .foregroundStyle(model.calls.session?.isCall == false ? NotchColor.orange : NotchColor.green)
            case .download:
                DownloadRing(fraction: model.downloadProgress.summary.fraction, diameter: inner)
            case .stats:
                Image(systemName: "gauge.with.dots.needle.33percent")
                    .notchFont(diameter * 0.4, weight: .semibold)
                    .foregroundStyle(NotchColor.green)
            case .captions:
                Image(systemName: "captions.bubble.fill")
                    .notchFont(diameter * 0.36, weight: .semibold)
                    .foregroundStyle(NotchColor.yellow)
            case .card:
                let card = model.cards.running
                Image(systemName: card?.symbolName ?? ScriptCard.fallbackSymbol)
                    .notchFont(diameter * 0.36, weight: .semibold)
                    .foregroundStyle(card?.color?.color ?? NotchColor.blue)
            case .aiUsage:
                Image(systemName: "sparkles")
                    .notchFont(diameter * 0.4, weight: .semibold)
                    .foregroundStyle(NotchColor.orange)
            }
        }
        .frame(width: diameter, height: diameter)
    }
}

/// Ring that empties as the timer runs, in the timer's colour.
private struct TimerRing: View {
    let model: IslandModel
    let diameter: CGFloat

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let progress = model.timer.timer?.progress(at: context.date) ?? 0
            let mode = model.timer.timer?.mode ?? .plain
            ZStack {
                Circle().stroke(mode.tint.opacity(0.25), lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: 1 - progress)
                    .stroke(mode.tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: mode.symbol)
                    .notchFont(diameter * 0.42, weight: .bold)
                    .foregroundStyle(mode.tint)
            }
            .frame(width: diameter, height: diameter)
        }
    }
}
