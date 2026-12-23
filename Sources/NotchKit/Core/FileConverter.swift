import AppKit
import AVFoundation
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

public enum FileExportFormat: String, CaseIterable, Identifiable, Sendable {
    case png
    case jpeg
    case heic
    case tiff
    case webp
    case gif
    case m4a
    case wav
    case aiff
    case docx
    case rtf
    case html
    case txt
    case odt
    case pdf

    public enum Kind: Sendable { case image, audio, document, pdf }

    public var id: String { rawValue }

    public var kind: Kind {
        switch self {
        case .png, .jpeg, .heic, .tiff, .webp, .gif: .image
        case .m4a, .wav, .aiff: .audio
        case .docx, .rtf, .html, .txt, .odt: .document
        case .pdf: .pdf
        }
    }

    public var utType: UTType {
        switch self {
        case .png: return .png
        case .jpeg: return .jpeg
        case .heic: return .heic
        case .tiff: return .tiff
        case .webp: return .webP
        case .gif: return .gif
        case .m4a: return .mpeg4Audio
        case .wav: return .wav
        case .aiff: return .aiff
        case .docx: return UTType("org.openxmlformats.wordprocessingml.document") ?? .data
        case .rtf: return .rtf
        case .html: return .html
        case .txt: return .plainText
        case .odt: return UTType("org.oasis-open.opendocument.text") ?? .data
        case .pdf: return .pdf
        }
    }

    public var fileExtension: String {
        switch self {
        case .jpeg: return "jpg"
        case .aiff: return "aif"
        default: return rawValue
        }
    }

    public var displayName: String {
        switch self {
        case .m4a: "M4A (AAC)"
        case .docx: "Word (DOCX)"
        case .txt: "Plain Text"
        case .odt: "OpenDocument (ODT)"
        default: rawValue.uppercased()
        }
    }
}

public enum FileConversionError: Error, LocalizedError {
    case unsupportedSourceFormat
    case failedToReadSource
    case failedToCreateDestination
    case conversionFailed
    case originalFileMissing

    public var errorDescription: String? {
        switch self {
        case .unsupportedSourceFormat: return String(localized: "This file format cannot be converted.")
        case .failedToReadSource: return String(localized: "Could not read the source file.")
        case .failedToCreateDestination: return String(localized: "Could not create the converted file destination.")
        case .conversionFailed: return String(localized: "File conversion failed.")
        case .originalFileMissing: return String(localized: "The original file could not be found.")
        }
    }
}

public enum FileConverter {
    public static let supportedImageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "heic", "heif", "tiff", "tif", "webp", "gif", "bmp"
    ]
    static let audioExtensions: Set<String> = ["mp3", "m4a", "aac", "wav", "aif", "aiff", "caf", "flac"]
    static let documentExtensions: Set<String> = ["docx", "doc", "rtf", "html", "htm", "txt", "odt", "md"]

    /// What a file can be converted as, from its extension.
    static func kind(of url: URL) -> FileExportFormat.Kind? {
        let ext = url.pathExtension.lowercased()
        if supportedImageExtensions.contains(ext) { return .image }
        if audioExtensions.contains(ext) { return .audio }
        if documentExtensions.contains(ext) { return .document }
        if ext == "pdf" { return .pdf }
        return nil
    }

    public static func isConvertible(url: URL) -> Bool {
        kind(of: url) != nil
    }

    /// Formats this Mac can write. macOS reads WebP but can't save it, so WebP is left out.
    /// Sound and documents are written by AVFoundation and AppKit, which always can.
    public static let writableFormats: [FileExportFormat] = {
        let types = Set(CGImageDestinationCopyTypeIdentifiers() as? [String] ?? [])
        return FileExportFormat.allCases.filter { $0.kind != .image || types.contains($0.utType.identifier) }
    }()

    /// What `url` can become: the other formats of its kind, and PDF for pictures and documents.
    /// A PDF becomes text documents; its pages as pictures are PDF to Images' job.
    public static func availableExportFormats(for url: URL, writable: [FileExportFormat] = writableFormats) -> [FileExportFormat] {
        guard let kind = kind(of: url) else { return [] }
        let currentExt = url.pathExtension.lowercased()
        return writable.filter { format in
            let fits = switch kind {
            case .image, .document: format.kind == kind || format == .pdf
            case .pdf: format.kind == .document
            case .audio: format.kind == .audio
            }
            guard fits else { return false }
            if format == .jpeg && (currentExt == "jpg" || currentExt == "jpeg") { return false }
            if format == .tiff && currentExt == "tif" { return false }
            if format == .heic && currentExt == "heif" { return false }
            if format == .aiff && (currentExt == "aif" || currentExt == "aiff") { return false }
            if format == .html && currentExt == "htm" { return false }
            return format.rawValue != currentExt
        }
    }

    /// The formats every one of these files can become.
    static func commonFormats(for urls: [URL]) -> [FileExportFormat] {
        guard let first = urls.first else { return [] }
        return urls.dropFirst().reduce(availableExportFormats(for: first)) { formats, url in
            let own = availableExportFormats(for: url)
            return formats.filter(own.contains)
        }
    }

    /// Converts any supported file and writes the copy to `destinationFolder`, named as Finder
    /// names copies. The original is never changed. Documents must be converted on the main
    /// thread (AppKit reads HTML with WebKit and prints there); the rest can run anywhere.
    public static func convert(
        at sourceURL: URL,
        to format: FileExportFormat,
        quality: Double = 1,
        destinationFolder: URL,
        fileManager: FileManager = .default
    ) throws -> URL {
        guard fileManager.fileExists(atPath: sourceURL.path) else { throw FileConversionError.originalFileMissing }
        guard availableExportFormats(for: sourceURL, writable: FileExportFormat.allCases).contains(format) else {
            throw FileConversionError.unsupportedSourceFormat
        }
        if format.kind == .image {
            return try convertImage(at: sourceURL, to: format, quality: quality, destinationFolder: destinationFolder, fileManager: fileManager)
        }
        try fileManager.createDirectory(at: destinationFolder, withIntermediateDirectories: true)
        let target = TrayActions.unique(in: destinationFolder, name: sourceURL.deletingPathExtension().lastPathComponent,
                                        extension: format.fileExtension, fileManager: fileManager)
        do {
            switch format.kind {
            case .audio: try convertAudio(sourceURL, to: target, format: format)
            case .document: try convertDocument(sourceURL, to: target, format: format)
            case .pdf where kind(of: sourceURL) == .image:
                guard let page = TrayActions.page(of: sourceURL) else { throw FileConversionError.failedToReadSource }
                let document = PDFDocument()
                document.insert(page, at: 0)
                guard document.write(to: target) else { throw FileConversionError.conversionFailed }
            case .pdf: try MainActor.assumeIsolated { try printPDF(sourceURL, to: target) }
            case .image: throw FileConversionError.unsupportedSourceFormat
            }
        } catch {
            try? fileManager.removeItem(at: target)
            throw error
        }
        return target
    }

    /// Converts an image to the requested format and writes the result to `destinationFolder`.
    /// Guarantees that the original file at `sourceURL` is never modified or removed.
    public static func convertImage(
        at sourceURL: URL,
        to format: FileExportFormat,
        quality: Double = 1,
        destinationFolder: URL,
        fileManager: FileManager = .default
    ) throws -> URL {
        guard fileManager.fileExists(atPath: sourceURL.path) else {
            throw FileConversionError.originalFileMissing
        }
        guard supportedImageExtensions.contains(sourceURL.pathExtension.lowercased()), format.kind == .image else {
            throw FileConversionError.unsupportedSourceFormat
        }

        guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
              CGImageSourceGetCount(source) > 0 else {
            throw FileConversionError.failedToReadSource
        }

        try fileManager.createDirectory(at: destinationFolder, withIntermediateDirectories: true)

        // Named as Finder names copies ("Photo 2.png"), so the original is never written over.
        let targetURL = TrayActions.unique(
            in: destinationFolder,
            name: sourceURL.deletingPathExtension().lastPathComponent,
            extension: format.fileExtension,
            fileManager: fileManager
        )

        guard let destination = CGImageDestinationCreateWithURL(targetURL as CFURL, format.utType.identifier as CFString, 1, nil) else {
            throw FileConversionError.failedToCreateDestination
        }

        // From the source, not a decoded image, so the photo's metadata comes along, including
        // which way up it was taken: a phone photo doesn't turn sideways.
        CGImageDestinationAddImageFromSource(destination, source, 0, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            try? fileManager.removeItem(at: targetURL)
            throw FileConversionError.conversionFailed
        }

        return targetURL
    }

    /// Re-encodes sound: AAC at 256 kb/s for M4A, 16-bit for WAV and AIFF (CD quality).
    static func convertAudio(_ source: URL, to target: URL, format: FileExportFormat) throws {
        let input = try AVAudioFile(forReading: source)
        let processing = input.processingFormat
        var settings: [String: Any] = [
            AVSampleRateKey: processing.sampleRate,
            AVNumberOfChannelsKey: processing.channelCount,
        ]
        switch format {
        case .m4a:
            settings[AVFormatIDKey] = kAudioFormatMPEG4AAC
            settings[AVEncoderBitRateKey] = 256_000
        case .wav, .aiff:
            settings[AVFormatIDKey] = kAudioFormatLinearPCM
            settings[AVLinearPCMBitDepthKey] = 16
            settings[AVLinearPCMIsFloatKey] = false
            settings[AVLinearPCMIsBigEndianKey] = format == .aiff
        default:
            throw FileConversionError.unsupportedSourceFormat
        }
        let output = try AVAudioFile(forWriting: target, settings: settings,
                                     commonFormat: processing.commonFormat, interleaved: processing.isInterleaved)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: processing, frameCapacity: 32_768) else {
            throw FileConversionError.conversionFailed
        }
        while input.framePosition < input.length {
            try input.read(into: buffer)
            guard buffer.frameLength > 0 else { break }
            try output.write(from: buffer)
        }
    }

    /// Word, RTF, HTML, plain text and OpenDocument, through AppKit's own readers and writers.
    static func convertDocument(_ source: URL, to target: URL, format: FileExportFormat) throws {
        let text = try readDocument(source)
        let type: NSAttributedString.DocumentType = switch format {
        case .docx: .officeOpenXML
        case .rtf: .rtf
        case .html: .html
        case .odt: .openDocument
        default: .plain
        }
        var attributes: [NSAttributedString.DocumentAttributeKey: Any] = [.documentType: type]
        if type == .plain { attributes[.characterEncoding] = String.Encoding.utf8.rawValue }
        let data = try text.data(from: NSRange(location: 0, length: text.length), documentAttributes: attributes)
        try data.write(to: target, options: .atomic)
    }

    /// A document's text with its styling. A PDF gives its text; a scan has none to give.
    private static func readDocument(_ source: URL) throws -> NSAttributedString {
        switch source.pathExtension.lowercased() {
        case "pdf":
            guard let document = PDFDocument(url: source), !document.isLocked else { throw FileToolError("Remove the PDF's password first.") }
            let text = NSMutableAttributedString()
            for index in 0..<document.pageCount {
                guard let page = document.page(at: index)?.attributedString else { continue }
                if text.length > 0 { text.append(NSAttributedString(string: "\n")) }
                text.append(page)
            }
            guard !text.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw FileToolError("This PDF is a scan, with no text inside. Use Extract Text.")
            }
            return text
        case "md": return markdown(try String(contentsOf: source, encoding: .utf8))
        default: return try NSAttributedString(url: source, options: [:], documentAttributes: nil)
        }
    }

    /// Markdown as styled text: headings, lists, quotes and code blocks by line, and bold, italic,
    /// code and links within one.
    /// shortcut: tables and pictures stay as typed; use a Markdown library if people ask for them.
    static func markdown(_ source: String) -> NSAttributedString {
        let result = NSMutableAttributedString()
        var inCode = false
        for line in source.components(separatedBy: .newlines) {
            if line.hasPrefix("```") { inCode.toggle(); continue }
            var size: CGFloat = 12, text = line, weight = NSFont.Weight.regular, indent: CGFloat = 0
            if !inCode {
                let level = line.prefix { $0 == "#" }.count
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if (1...6).contains(level), line.dropFirst(level).first == " " {
                    text = String(line.dropFirst(level + 1))
                    size = [24, 19, 16, 14, 13, 12][level - 1]
                    weight = .bold
                } else if ["- ", "* ", "+ "].contains(where: trimmed.hasPrefix) {
                    text = "•  " + trimmed.dropFirst(2)
                    indent = 14 + CGFloat(line.prefix { $0 == " " }.count) * 5
                } else if trimmed.hasPrefix("> ") {
                    text = String(trimmed.dropFirst(2))
                    indent = 18
                }
            }
            let paragraph = NSMutableParagraphStyle()
            paragraph.firstLineHeadIndent = indent
            paragraph.headIndent = indent
            paragraph.paragraphSpacing = size > 12 ? 6 : 3
            let base = inCode ? NSFont.monospacedSystemFont(ofSize: 11, weight: .regular) : NSFont.systemFont(ofSize: size, weight: weight)
            let styled = NSMutableAttributedString()
            let inline = inCode ? AttributedString(text) : (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
            for run in inline.runs {
                let intent = run.inlinePresentationIntent ?? []
                var font = intent.contains(.code) ? NSFont.monospacedSystemFont(ofSize: size - 1, weight: weight) : base
                if intent.contains(.stronglyEmphasized) { font = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask) }
                if intent.contains(.emphasized) { font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) }
                var attributes: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: paragraph, .foregroundColor: NSColor.black]
                if let link = run.link { attributes[.link] = link }
                if intent.contains(.strikethrough) { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
                styled.append(NSAttributedString(string: String(inline[run.range].characters), attributes: attributes))
            }
            styled.append(NSAttributedString(string: "\n", attributes: [.font: base, .paragraphStyle: paragraph]))
            result.append(styled)
        }
        return result
    }

    /// Lays a document out on pages and saves them, as printing to PDF does.
    @MainActor
    private static func printPDF(_ source: URL, to target: URL) throws {
        let text = try readDocument(source)
        let info = NSPrintInfo(dictionary: [.jobSavingURL: target])
        info.jobDisposition = .save
        info.topMargin = 54; info.bottomMargin = 54; info.leftMargin = 54; info.rightMargin = 54
        info.isVerticallyCentered = false
        info.verticalPagination = .automatic
        let view = NSTextView(frame: NSRect(x: 0, y: 0, width: info.paperSize.width - 108, height: 100))
        // White paper whatever the Mac's appearance is, or dark mode would print white text.
        view.appearance = NSAppearance(named: .aqua)
        view.textStorage?.setAttributedString(text)
        view.sizeToFit()
        let operation = NSPrintOperation(view: view, printInfo: info)
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        guard operation.run() else { throw FileConversionError.conversionFailed }
    }
}
