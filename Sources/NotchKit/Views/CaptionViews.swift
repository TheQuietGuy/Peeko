import Speech
import SwiftUI

/// The latest words, two lines under the closed notch.
struct CaptionLines: View {
    let captions: LiveCaptions
    @Environment(\.notchScale) private var s

    var body: some View {
        let words = captions.transcript.caption(limit: 110)
        Text(words.isEmpty ? String(localized: "Listening…") : words)
            .notchFont((12 * s).rounded(), weight: .medium)
            .foregroundStyle(.white.opacity(words.isEmpty ? 0.6 : 1))
            .lineLimit(2)
            // Whatever doesn't fit goes from the start: the newest words matter.
            .truncationMode(.head)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Live Captions: where to listen, what's been said, and what to do with it.
struct CaptionsPanelBody: View {
    let model: IslandModel
    @State private var languages: [(name: String, code: String)] = []
    @Environment(\.notchScale) private var s
    @Environment(\.brutal) private var brutal

    var body: some View {
        let captions = model.captions
        VStack(spacing: NotchStyle.gap * s) {
            controls(captions)
            Group {
                if let summary = captions.summary {
                    reading(summary)
                } else if captions.transcript.isEmpty {
                    empty(captions)
                } else {
                    words(captions.transcript)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .notchCard(NotchStyle.card(s), brutal: brutal, scale: s)
            if !captions.transcript.isEmpty { actions(captions) }
        }
        .task {
            guard #available(macOS 26.0, *) else { return }
            languages = await SpeechTranscriber.supportedLocales
                .map { (Locale.current.localizedString(forIdentifier: $0.identifier) ?? $0.identifier, $0.identifier) }
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    private func controls(_ captions: LiveCaptions) -> some View {
        HStack(spacing: 6 * s) {
            ForEach(LiveCaptions.Source.allCases, id: \.self) { source in
                Button { captions.source = source } label: { Label(source.title, systemImage: source.symbol) }
                    .buttonStyle(QuickActionStyle(tint: captions.source == source ? NotchColor.yellow : NotchColor.secondaryText, scale: s))
                    .accessibilityAddTraits(captions.source == source ? .isSelected : [])
            }
            Menu {
                Button("This Mac's language") { model.settings.captionsLanguage = "" }
                Divider()
                ForEach(languages, id: \.code) { language in
                    Button(language.name) { model.settings.captionsLanguage = language.code }
                }
            } label: {
                Text(languageName)
                    .notchFont(12 * s, weight: .medium)
            }
            .menuStyle(.borderlessButton)
            .frame(maxWidth: 200 * s)
            .fixedSize()
            .help("The language being spoken")
            Spacer(minLength: 0)
            switch captions.state {
            case .needsDownload:
                Button("Download language") { captions.download() }
                    .buttonStyle(QuickActionStyle(tint: NotchColor.blue, scale: s))
            case .downloading:
                ProgressView().controlSize(.small)
                Button("Cancel") { captions.stop() }
                    .buttonStyle(QuickActionStyle(tint: .white, scale: s))
            case .starting, .listening:
                Button { captions.stop() } label: { Label("Stop", systemImage: "stop.fill") }
                    .buttonStyle(QuickActionStyle(tint: NotchColor.red, scale: s))
            case .off, .failed:
                Button { captions.start() } label: { Label("Start", systemImage: "captions.bubble.fill") }
                    .buttonStyle(QuickActionStyle(tint: NotchColor.green, scale: s))
            }
        }
        .frame(height: 28 * s)
    }

    private var languageName: String {
        let code = model.settings.captionsLanguage
        return Locale.current.localizedString(forIdentifier: code.isEmpty ? Locale.current.identifier : code) ?? code
    }

    @ViewBuilder private func empty(_ captions: LiveCaptions) -> some View {
        VStack(spacing: 8 * s) {
            switch captions.state {
            case .failed(let message): Text(message)
            case .needsDownload: Text("Apple's speech model for this language isn't on this Mac yet. macOS downloads it once.")
            case .downloading: Text("Downloading the language from Apple…")
            case .starting: Text("Getting ready…")
            case .listening where captions.hearsNothing && captions.source == .mac:
                Text("No speech yet. If something is playing, check that Peeko may hear your Mac's sound.")
                Button("Open Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture") { NSWorkspace.shared.open(url) }
                }
                .buttonStyle(QuickActionStyle(tint: .white, scale: s))
            case .listening: Text("Listening. Close the notch and the words stay under it.")
            case .off: Text("Turns speech into words: a video, a call, a lecture. It all happens on this Mac and nothing is recorded. Ask people before you keep what they say.")
            }
        }
        .notchFont(12.5 * s, weight: .medium)
        .foregroundStyle(NotchColor.secondaryText)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24 * s)
    }

    private func words(_ transcript: Transcript) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 5 * s) {
                ForEach(transcript.lines) { line in
                    HStack(alignment: .firstTextBaseline, spacing: 10 * s) {
                        Text(line.at, format: .dateTime.hour().minute())
                            .notchFont(10 * s, weight: .medium)
                            .foregroundStyle(NotchColor.secondaryText)
                            .frame(width: 38 * s, alignment: .leading)
                        Text(line.text).foregroundStyle(.white).textSelection(.enabled)
                    }
                }
                if !transcript.guess.isEmpty {
                    Text(transcript.guess).foregroundStyle(.white.opacity(0.75)).padding(.leading, 48 * s)
                }
            }
            .notchFont(13 * s, weight: .regular)
            .lineSpacing(2 * s)
            .padding(12 * s)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // Follows the newest words until you scroll up to read back.
        .defaultScrollAnchor(.bottom)
    }

    private func reading(_ summary: String) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            Text(summary)
                .notchFont(13 * s, weight: .regular)
                .foregroundStyle(.white)
                .lineSpacing(4 * s)
                .textSelection(.enabled)
                .padding(12 * s)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func actions(_ captions: LiveCaptions) -> some View {
        HStack(spacing: 6 * s) {
            if captions.summary != nil {
                Button("Back to words") { captions.closeSummary() }
                    .buttonStyle(QuickActionStyle(tint: .white, scale: s))
            } else if OnDeviceAI.problem == nil {
                Button(captions.isSummarizing ? "Summarising…" : "Summarise") { captions.summarize() }
                    .buttonStyle(QuickActionStyle(tint: NotchColor.lilac, scale: s))
                    .disabled(captions.isSummarizing)
                    .help("The key points, written by Apple's model on this Mac. Check anything important.")
            }
            Button("Copy") { model.copy(captions.summary ?? captions.transcript.text); Haptics.perform(enabled: model.settings.hapticsEnabled) }
                .buttonStyle(QuickActionStyle(tint: .white, scale: s))
            Button("Save file") { model.saveTranscript() }
                .buttonStyle(QuickActionStyle(tint: .white, scale: s))
                .help("Keep it as a text file in Music › Peeko Memos")
            Spacer(minLength: 0)
            Button("Clear") { captions.clear() }
                .buttonStyle(QuickActionStyle(tint: .white, scale: s))
        }
        .frame(height: 28 * s)
    }
}
