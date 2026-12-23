import SwiftUI

/// The tray's tools, inside the notch rather than in a pop-up menu: every tool that suits the
/// files, then what the picked one asks, then what it made.
struct ToolboxView: View {
    @Bindable var model: IslandModel
    @FocusState private var focused: Int?
    @State private var landed = false
    @Environment(\.notchScale) private var s

    var body: some View {
        if let toolbox = model.toolbox {
            VStack(alignment: .leading, spacing: 6 * s) {
                header(toolbox)
                Group {
                    if model.tray.isWorking {
                        HStack(spacing: 8 * s) {
                            ProgressView().controlSize(.small)
                            Text("Working… You can close the notch.").notchFont(12 * s, weight: .medium)
                        }
                    } else if model.tray.toolText != nil || !model.tray.toolFiles.isEmpty {
                        result
                    } else if let tool = toolbox.tool, !toolbox.values.isEmpty {
                        form(tool, urls: toolbox.urls)
                    } else {
                        // Also after a tool with nothing to ask couldn't do it: the header says why.
                        grid(toolbox.urls)
                    }
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.stepIn(step(toolbox) == 0 ? -16 * s : 16 * s))  // back goes back the way it came
                .id(step(toolbox))
            }
            .animation(.snappy(duration: 0.25).gentle, value: step(toolbox))
            .onChange(of: focused) { _, field in model.isTypingInNook = field != nil }
            .onDisappear { model.isTypingInNook = false }
        }
    }

    /// Which of the four screens is up, so moving between them slides.
    private func step(_ toolbox: IslandModel.Toolbox) -> Int {
        if model.tray.isWorking { return 2 }
        if model.tray.toolText != nil || !model.tray.toolFiles.isEmpty { return 3 }
        return toolbox.tool != nil && !toolbox.values.isEmpty ? 1 : 0
    }

    private func header(_ toolbox: IslandModel.Toolbox) -> some View {
        HStack(spacing: 6 * s) {
            Button(action: back) {
                Image(systemName: "chevron.left")
                    .notchFont(11 * s, weight: .bold)
                    .frame(width: 22 * s, height: 20 * s)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel(Text("Back"))
            if let tool = toolbox.tool { Text(tool.title).notchFont(12 * s, weight: .semibold) }
            Text(toolbox.urls.isEmpty ? "Text Tools" : toolbox.urls.count == 1 ? toolbox.urls[0].lastPathComponent : "\(toolbox.urls.count) files")
                .notchFont(11 * s, weight: .medium)
                .foregroundStyle(NotchColor.secondaryText)
                .lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 4 * s)
            if let message = model.tray.statusMessage ?? unreadableNote(toolbox) {
                Text(message).notchFont(10 * s).foregroundStyle(.orange).lineLimit(2).multilineTextAlignment(.trailing)
            }
            // Up here, so the questions below have the whole width.
            if let tool = toolbox.tool, !toolbox.values.isEmpty, !model.tray.isWorking, model.tray.toolText == nil, model.tray.toolFiles.isEmpty {
                Button(tool.title) { model.tray.run(tool, on: toolbox.urls, values: toolbox.values) }
                    .buttonStyle(QuickActionStyle(tint: .cyan, scale: s, width: 130 * s))
                    .disabled(!isReady)
                    .opacity(isReady ? 1 : 0.4)
            }
        }
        .foregroundStyle(.white)
    }

    /// Why a video macOS can't open has so few tools.
    private func unreadableNote(_ toolbox: IslandModel.Toolbox) -> String? {
        let unreadable = toolbox.urls.contains { ["mkv", "webm", "avi", "wmv", "flv"].contains($0.pathExtension.lowercased()) }
        return toolbox.tool == nil && unreadable ? "macOS can't open this kind of video, so Peeko can only zip or rename it." : nil
    }

    /// One step back: from a result or a question to the tools, from the tools to the files.
    private func back() {
        let toTools = model.toolbox?.tool != nil
        model.tray.clearToolResult()
        if toTools {
            model.toolbox?.tool = nil
        } else {
            model.toolbox = nil
        }
    }

    /// Three to a column. They share the width when they fit, and scroll when they don't.
    private func grid(_ urls: [URL]) -> some View {
        let tools = FileTool.available(for: urls)
        let columns = HStack(alignment: .top, spacing: 6 * s) {
            ForEach(Array(stride(from: 0, to: tools.count, by: 3)), id: \.self) { start in
                VStack(spacing: 5 * s) {
                    ForEach(tools[start..<min(start + 3, tools.count)]) { tool in
                        Button(tool.title) { model.pick(tool) }
                            .buttonStyle(ToolTileStyle(symbol: tool.symbol, tint: Self.tint(tool), scale: s))
                    }
                }
                .frame(maxWidth: 160 * s)
            }
        }
        return ViewThatFits(in: .horizontal) {
            columns.frame(maxWidth: .infinity, alignment: .leading)
            ScrollView(.horizontal, showsIndicators: false) { columns.padding(.trailing, 20 * s) }
                // The cut-off column fades out, so it reads as "more this way".
                .mask(LinearGradient(stops: [.init(color: .black, location: 0.93), .init(color: .clear, location: 1)],
                                     startPoint: .leading, endPoint: .trailing))
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    /// One colour for each kind of job, on the icon only, so you can find the column you want.
    static func tint(_ tool: FileTool) -> Color {
        switch tool {
        case .convert, .convertVideo, .convertAudio, .compressImage, .compressVideo, .compressPDF, .resizeImage, .resizeVideo, .pdfToImages: .cyan
        case .trim, .changeSpeed, .mute, .rotateImage, .trimTransparent, .watermark, .splitPDF, .extractPages, .deletePages, .organizePages,
             .mergePDF, .mergeVideos, .replaceAudio: NotchColor.orange
        case .info, .rename, .zip, .unzip: .white.opacity(0.7)
        default: NotchColor.green
        }
    }

    /// Every question that needs an answer has one.
    private var isReady: Bool {
        guard let toolbox = model.toolbox, let tool = toolbox.tool else { return false }
        return zip(tool.fields(for: toolbox.urls), toolbox.values).allSatisfy { $0.isOptional || !$1.isEmpty }
    }

    private func form(_ tool: FileTool, urls: [URL]) -> some View {
        let fields = tool.fields(for: urls)
        return HStack(alignment: .bottom, spacing: 10 * s) {
            ForEach(Array(fields.enumerated()), id: \.offset) { index, field in
                VStack(alignment: .leading, spacing: 4 * s) {
                    Text(field.label).notchFont(10 * s, weight: .medium).foregroundStyle(NotchColor.secondaryText)
                    if field.options.isEmpty {
                        input(field, index)
                    } else {
                        choices(field, index)
                    }
                }
            }
        }
        .onSubmit { if isReady { model.tray.run(tool, on: urls, values: model.toolbox?.values ?? []) } }
        .onAppear { focused = fields.firstIndex { $0.options.isEmpty } }
    }

    private func binding(_ index: Int) -> Binding<String> {
        Binding(
            get: { model.toolbox.flatMap { $0.values.indices.contains(index) ? $0.values[index] : nil } ?? "" },
            set: { if model.toolbox?.values.indices.contains(index) == true { model.toolbox?.values[index] = $0 } }
        )
    }

    private func input(_ field: FileTool.Field, _ index: Int) -> some View {
        let prompt = Text(field.prompt).foregroundStyle(.white.opacity(0.35))
        return Group {
            if field.isSecret {
                SecureField(field.label, text: binding(index), prompt: prompt)
            } else {
                TextField(field.label, text: binding(index), prompt: prompt)
            }
        }
        .textFieldStyle(.plain)
        .notchFont(12 * s, weight: .medium)
        .padding(.horizontal, 8 * s)
        .frame(minWidth: 64 * s, maxWidth: 220 * s)
        .frame(height: 28 * s)
        .background(RoundedRectangle(cornerRadius: 8 * s, style: .continuous).fill(Color.white.opacity(0.1)))
        .focused($focused, equals: index)
    }

    /// The answers as chips, two rows when there are many, so each is one click.
    private func choices(_ field: FileTool.Field, _ index: Int) -> some View {
        let value = binding(index)
        let rows = field.options.count > 3 ? 2 : 1
        return Grid(horizontalSpacing: 4 * s, verticalSpacing: 4 * s) {
            ForEach(0..<rows, id: \.self) { row in
                GridRow {
                    ForEach(Array(field.options.enumerated()).filter { $0.offset % rows == row }, id: \.offset) { _, option in
                        Button { value.wrappedValue = option } label: {
                            Text(option)
                                .notchFont(11 * s, weight: .semibold)
                                .lineLimit(1).fixedSize()
                                .foregroundStyle(value.wrappedValue == option ? .black : .white)
                                .padding(.horizontal, 7 * s)
                                .frame(maxWidth: .infinity)
                                .frame(height: (rows == 1 ? 28 : 24) * s)  // a lone row is as tall as a text field
                                .background(NotchStyle.card(s * 0.6).fill(value.wrappedValue == option ? Color.white.opacity(0.92) : Color.white.opacity(0.1)))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PressableButtonStyle())
                        .accessibilityAddTraits(value.wrappedValue == option ? .isSelected : [])
                    }
                }
            }
        }
    }

    private var result: some View {
        HStack(spacing: 10 * s) {
            if let text = model.tray.toolText {
                ScrollView {
                    Text(text).notchFont(12 * s).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                Image(systemName: "checkmark.circle.fill").notchFont(18 * s).foregroundStyle(.green)
                    .symbolEffect(.bounce, value: landed)
                    .onAppear { landed = true }
                Text(model.tray.toolFiles.count == 1 ? "Saved \(model.tray.toolFiles[0].lastPathComponent)" : "Saved \(model.tray.toolFiles.count) files")
                    .notchFont(12 * s, weight: .medium).lineLimit(2)
                Spacer(minLength: 0)
            }
            VStack(spacing: 6 * s) {
                if let text = model.tray.toolText {
                    Button("Copy") { model.copy(text) }
                }
                if !model.tray.toolFiles.isEmpty {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(model.tray.toolFiles) }
                }
                Button("Done") {
                    model.tray.clearToolResult()
                    model.toolbox = nil
                }
            }
            .buttonStyle(QuickActionStyle(tint: .cyan, scale: s, width: 110 * s))
        }
    }
}

/// A tool in the grid: a quiet card like the launcher's, its icon in the job's colour. It answers
/// the press at once, and lights up under the pointer.
struct ToolTileStyle: ButtonStyle {
    let symbol: String
    let tint: Color
    let scale: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        ToolTile(configuration: configuration, symbol: symbol, tint: tint, s: scale)
    }
}

private struct ToolTile: View {
    let configuration: ButtonStyleConfiguration
    let symbol: String
    let tint: Color
    let s: CGFloat
    @State private var isHovering = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.brutal) private var brutal
    @Environment(\.glyph) private var glyph

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: NotchStyle.innerRadius * s, style: .continuous)
        HStack(spacing: 5 * s) {
            Image(systemName: symbol)
                .notchFont(11 * s, weight: .semibold)
                .foregroundStyle(glyph ? .white : tint)
                .frame(width: 16 * s)
            configuration.label
                .notchFont(11 * s, weight: .medium)
                .fixedSize()
                .foregroundStyle(.white.opacity(0.92))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6 * s)
        .frame(height: 26 * s)
        .notchCard(shape, brutal: brutal, fill: .white.opacity(configuration.isPressed ? 0.2 : isHovering ? 0.14 : 0.07), scale: s * 0.6)
        .contentShape(shape)
        .opacity(isEnabled ? 1 : 0.4)
        .scaleEffect(configuration.isPressed ? 0.97 : 1)
        .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
        .animation(.easeOut(duration: 0.12), value: isHovering)
        .onHover { isHovering = $0 }
    }
}
