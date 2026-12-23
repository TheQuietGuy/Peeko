import AppKit
import SwiftUI

/// App Volume: a row for each app playing sound, with a mute button and a slider.
struct AppVolumePanelBody: View {
    let model: IslandModel
    @Environment(\.notchScale) private var s

    var body: some View {
        let volumes = model.appVolumes
        Group {
            if volumes.apps.isEmpty {
                Text("Apps show up here while they play sound.")
                    .notchFont(12 * s, weight: .medium)
                    .foregroundStyle(NotchColor.secondaryText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if volumes.apps.count > 3 {
                ScrollView(showsIndicators: false) { rows(volumes) }
            } else {
                rows(volumes).frame(maxHeight: .infinity, alignment: .center)
            }
        }
        .onAppear { volumes.panelOpened() }
        .onDisappear { volumes.panelClosed() }
    }

    private func rows(_ volumes: AppVolumeService) -> some View {
        VStack(spacing: IslandMetrics.Nook.rowGap * s) {
            ForEach(volumes.apps) { AppVolumeRow(app: $0, volumes: volumes) }
        }
    }
}

private struct AppVolumeRow: View {
    let app: AppSound
    let volumes: AppVolumeService
    @Environment(\.notchScale) private var s
    @Environment(\.glyph) private var glyph

    var body: some View {
        let volume = volumes.volume(of: app.id)
        let isSilent = volume.shown == 0
        HStack(spacing: 10 * s) {
            AppIconView(icon: NSRunningApplication(processIdentifier: app.pid)?.icon, symbol: "app.fill", tint: .white, size: 24 * s)
            VStack(alignment: .leading, spacing: 0) {
                Text(app.name)
                    .notchFont(13 * s, weight: .medium)
                    .foregroundStyle(.white)
                note
            }
            .lineLimit(1)
            .frame(width: 150 * s, alignment: .leading)
            Button { volumes.toggleMute(app.id) } label: {
                Image(systemName: isSilent ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .notchFont(13 * s, weight: .semibold)
                    .foregroundStyle(isSilent ? NotchColor.secondaryText : .white)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 26 * s, height: 26 * s)
            }
            .buttonStyle(PressableButtonStyle())
            .help(isSilent ? "Unmute" : "Mute")
            .accessibilityLabel(Text(isSilent ? "Unmute \(app.name)" : "Mute \(app.name)"))
            ScrubBar(progress: volume.shown, isEnabled: true, knob: true) { value, _ in
                volumes.setVolume(.dragged(to: value), of: app.id)
            }
            .accessibilityLabel(Text("\(app.name) volume"))
            .accessibilityAdjustableAction { direction in
                volumes.setVolume(.dragged(to: volume.shown + (direction == .increment ? 0.1 : -0.1)), of: app.id)
            }
            Text("\(Int((volume.shown * 100).rounded()))%")
                .notchFont(11 * s, weight: .medium)
                .foregroundStyle(NotchColor.secondaryText)
                .frame(width: 38 * s, alignment: .trailing)
                .accessibilityHidden(true)
        }
        .frame(height: IslandMetrics.Nook.row * s)
    }

    @ViewBuilder private var note: some View {
        if volumes.unheard.contains(app.id) {
            Button("Allow in Settings") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AudioCapture") { NSWorkspace.shared.open(url) }
            }
            .buttonStyle(.plain)
            .notchFont(10 * s, weight: .medium)
            .foregroundStyle(glyph ? .white : NotchColor.blue)
            .help("Peeko can't hear this app, so its volume hasn't changed. Turn Peeko on under Screen & System Audio Recording.")
        } else if volumes.refused.contains(app.id) {
            Text("Can't change on this output")
                .notchFont(10 * s, weight: .medium)
                .foregroundStyle(NotchColor.secondaryText)
        }
    }
}
