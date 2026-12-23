import Foundation

/// One thing the tray can do to files (or to text): what it's called, what it takes and what it
/// asks first. `FileToolRunner` does the work.
public enum FileTool: String, CaseIterable, Identifiable, Sendable {
    // The order they're shown in. The notch stacks them three to a column, so a photo, a video or
    // a PDF gets four columns with one kind of job in each.
    case mergePDF, mergeVideos, replaceAudio
    case convert, compressImage, resizeImage, rotateImage, trimTransparent, watermark, removeBackground, removeMetadata
    case convertVideo, compressVideo, resizeVideo, convertAudio, trim, changeSpeed, mute, videoToGIF, extractFrames, extractAudio
    case compressPDF, pdfToImages, splitPDF, extractPages, deletePages, organizePages, addPassword, removePassword
    case extractText, info, rename, zip, unzip
    case wordCount, changeCase, qrCode, pickColor

    public enum Source: Sendable { case image, audio, video, pdf, document, archive, other }

    /// A question a tool asks before it runs. Its answer is always text, in the order asked.
    public struct Field: Equatable, Sendable {
        public let label: String
        /// The answers to pick from; empty means you type one.
        public var options: [String] = []
        public var initial = ""
        public var prompt = ""
        public var isSecret = false
        /// May be left empty.
        public var isOptional = false

        static func pick(_ label: String, _ options: [String], _ initial: String? = nil) -> Field {
            Field(label: label, options: options, initial: initial ?? options.first ?? "")
        }
        static func text(_ label: String, _ prompt: String, initial: String = "", optional: Bool = false) -> Field {
            Field(label: label, initial: initial, prompt: prompt, isOptional: optional)
        }
    }

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .convert: "Convert"
        case .convertVideo: "Convert Video"
        case .trim: "Trim"
        case .videoToGIF: "Video to GIF"
        case .mute: "Mute"
        case .changeSpeed: "Change Speed"
        case .replaceAudio: "Replace Audio"
        case .compressVideo: "Compress Video"
        case .resizeVideo: "Resize Video"
        case .extractFrames: "Extract Frames"
        case .mergeVideos: "Merge Videos"
        case .extractAudio: "Extract Audio"
        case .convertAudio: "Convert Audio"
        case .resizeImage: "Resize"
        case .rotateImage: "Rotate or Flip"
        case .removeBackground: "Remove Background"
        case .trimTransparent: "Trim Edges"
        case .removeMetadata: "Remove Metadata"
        case .compressImage: "Compress Image"
        case .watermark: "Watermark"
        case .mergePDF: "Merge into PDF"
        case .splitPDF: "Split PDF"
        case .pdfToImages: "PDF to Images"
        case .addPassword: "Add Password"
        case .removePassword: "Remove Password"
        case .compressPDF: "Compress PDF"
        case .deletePages: "Delete Pages"
        case .extractPages: "Extract Pages"
        case .organizePages: "Reorder Pages"
        case .extractText: "Extract Text"
        case .info: "Info"
        case .rename: "Rename Copies"
        case .zip: "Zip"
        case .unzip: "Unzip"
        case .wordCount: "Word Counter"
        case .changeCase: "Change Case"
        case .qrCode: "QR Code"
        case .pickColor: "Color Picker"
        }
    }

    public var symbol: String {
        switch self {
        case .convert, .convertVideo, .convertAudio: "arrow.triangle.2.circlepath"
        case .trim: "scissors"
        case .videoToGIF: "photo.stack"
        case .mute: "speaker.slash.fill"
        case .changeSpeed: "gauge.with.needle"
        case .replaceAudio: "music.note"
        case .compressVideo, .compressImage, .compressPDF: "arrow.down.right.and.arrow.up.left"
        case .resizeVideo, .resizeImage: "aspectratio"
        case .extractFrames: "film.stack"
        case .mergeVideos, .mergePDF: "square.stack.3d.down.right.fill"
        case .extractAudio: "waveform"
        case .rotateImage: "rotate.right.fill"
        case .removeBackground: "person.and.background.dotted"
        case .trimTransparent: "crop"
        case .removeMetadata: "location.slash.fill"
        case .watermark: "signature"
        case .splitPDF: "square.split.2x1.fill"
        case .pdfToImages: "photo.on.rectangle"
        case .addPassword: "lock.fill"
        case .removePassword: "lock.open.fill"
        case .deletePages: "minus.rectangle.fill"
        case .extractPages: "doc.badge.arrow.up.fill"
        case .organizePages: "arrow.up.arrow.down"
        case .extractText: "text.viewfinder"
        case .info: "info.circle.fill"
        case .rename: "character.cursor.ibeam"
        case .zip: "doc.zipper"
        case .unzip: "archivebox.fill"
        case .wordCount: "textformat.123"
        case .changeCase: "textformat"
        case .qrCode: "qrcode"
        case .pickColor: "eyedropper"
        }
    }

    /// The kinds of file it takes. Empty means it works on text you type or paste.
    var sources: Set<Source> {
        switch self {
        case .convert: [.image, .document, .pdf]
        case .convertVideo, .videoToGIF, .mute, .changeSpeed, .compressVideo, .resizeVideo, .extractFrames, .mergeVideos, .extractAudio: [.video]
        case .trim: [.video, .audio]
        case .replaceAudio: [.video, .audio]
        case .convertAudio: [.audio]
        case .resizeImage, .rotateImage, .removeBackground, .trimTransparent, .removeMetadata, .compressImage, .watermark: [.image]
        case .mergePDF: [.pdf, .image]
        case .splitPDF, .pdfToImages, .addPassword, .removePassword, .compressPDF, .deletePages, .extractPages, .organizePages: [.pdf]
        case .extractText: [.image, .pdf, .document]
        case .info: [.image, .video, .audio]
        case .rename, .zip: [.image, .audio, .video, .pdf, .document, .archive, .other]
        case .unzip: [.archive]
        case .wordCount, .changeCase, .qrCode, .pickColor: []
        }
    }

    /// The files of `urls` this tool would work on, or none if it can't work on them.
    public func usable(_ urls: [URL]) -> [URL] {
        let files = urls.filter { sources.contains(Self.source(of: $0)) }
        switch self {
        case .mergeVideos, .mergePDF: return files.count >= 2 ? files : []
        case .replaceAudio:
            // One video, and the file whose sound it gets.
            return files.count == 2 && files.contains { Self.source(of: $0) == .video } ? files : []
        case .convert: return FileConverter.commonFormats(for: files).isEmpty ? [] : files
        default: return files
        }
    }

    /// The tools for these files, or the text tools when there are none.
    public static func available(for urls: [URL]) -> [FileTool] {
        urls.isEmpty ? allCases.filter(\.sources.isEmpty) : allCases.filter { !$0.usable(urls).isEmpty }
    }

    /// The three things people most often do with files like these, always in the same order.
    /// Only tools that work on every one of them. Zip has its own button.
    public static func suggested(for urls: [URL]) -> [FileTool] {
        let common: [FileTool] = [.mergePDF, .mergeVideos, .unzip, .convert, .convertVideo, .convertAudio,
                                  .compressPDF, .compressImage, .compressVideo, .trim, .removeBackground, .resizeImage,
                                  .pdfToImages, .extractText, .rename]
        return urls.isEmpty ? [] : Array(common.filter { $0.usable(urls).count == urls.count }.prefix(3))
    }

    static func source(of url: URL) -> Source {
        let ext = url.pathExtension.lowercased()
        if ext == "pdf" { return .pdf }
        if ext == "zip" { return .archive }
        if ["mov", "mp4", "m4v"].contains(ext) { return .video }
        return switch FileConverter.kind(of: url) {
        case .image: .image
        case .audio: .audio
        case .document: .document
        default: .other
        }
    }

    public func fields(for urls: [URL]) -> [Field] {
        let files = usable(urls)
        let quality = ["100%", "85%", "60%", "40%", "20%"]
        switch self {
        case .convert:
            let formats = FileConverter.commonFormats(for: files)
            let images = files.allSatisfy { Self.source(of: $0) == .image }
            return [.pick("To", formats.map(\.displayName))] + (images ? [.pick("Quality", quality, "85%")] : [])
        case .convertVideo:
            return [.pick("To", ["MP4", "MOV"]), .pick("Codec", ["Same as now", "H.264", "HEVC"])]
        case .trim:
            let video = files.contains { Self.source(of: $0) == .video }
            return [.text("From", "0:05", optional: true), .text("To", "end", optional: true)]
                + (video ? [.pick("Cut", ["Exact", "Fast"])] : [])
        case .videoToGIF:
            return [.pick("Width", ["320", "480", "640", "800"], "480"), .pick("Frames a second", ["8", "12", "15", "24"], "12")]
        case .changeSpeed:
            return [.pick("Speed", ["0.25×", "0.5×", "0.75×", "1.25×", "1.5×", "2×", "3×", "4×"], "2×")]
        case .replaceAudio: return [.pick("If the sound is shorter", ["Loop it", "Leave silence"])]
        case .compressVideo, .resizeVideo: return [.pick("Size", ["1080p", "720p", "540p"], "720p")]
        case .extractFrames: return [.pick("One every", ["0.5 s", "1 s", "2 s", "5 s"], "1 s")]
        case .extractAudio, .convertAudio: return [.pick("To", ["M4A", "WAV", "AIFF"])]
        case .resizeImage:
            return [.text("Width", "px", initial: "1920"), .text("Height", "px", initial: "1080"), .pick("Shape", ["Keep", "Stretch"])]
        case .rotateImage: return [.pick("Turn", ["Right", "Left", "Upside down", "Flip across", "Flip down"])]
        case .removeBackground:
            return [.pick("Edge", ["Tighter", "As found", "Wider"], "As found"), .pick("Softness", ["None", "Some", "More"])]
        case .trimTransparent: return [.pick("Space around", ["0 px", "8 px", "16 px", "32 px"])]
        case .compressImage: return [.pick("To", ["JPEG", "HEIC"]), .pick("Quality", quality, "60%")]
        case .watermark:
            return [.text("Text", "© Your name"), .pick("Where", ["Bottom right", "Bottom left", "Top right", "Top left", "Center"]),
                    .pick("Strength", ["25%", "50%", "75%", "100%"], "50%")]
        case .mergePDF, .mergeVideos: return [.pick("Order", ["As in the tray", "By name"])]
        case .pdfToImages: return [.pick("To", ["PNG", "JPEG"]), .pick("Detail", ["72 dpi", "150 dpi", "300 dpi"], "150 dpi")]
        case .addPassword:
            return [Field(label: "Password", isSecret: true), Field(label: "Again", isSecret: true)]
        case .removePassword: return [Field(label: "Password", isSecret: true, isOptional: true)]
        case .deletePages: return [.text("Pages", "2, 4-6")]
        case .extractPages: return [.text("Pages", "5, 1-3")]
        case .organizePages: return [.text("First pages", "3, 1 (the rest follow)")]
        case .rename:
            return [.text("Find", "IMG_", optional: true), .text("Replace with", "Holiday ", optional: true), .pick("Number them", ["No", "Yes"])]
        case .wordCount, .qrCode: return [.text("Text", "Type or paste")]
        case .changeCase:
            return [.text("Text", "Type or paste"), .pick("To", ["UPPERCASE", "lowercase", "Title Case", "Sentence case"])]
        case .mute, .splitPDF, .compressPDF, .extractText, .info, .zip, .unzip, .removeMetadata, .pickColor: return []
        }
    }

    // MARK: What people type

    /// "5, 1-3" as page indexes [4, 0, 1, 2], in the order typed. Nil when it isn't a list of
    /// pages the document has.
    static func pages(_ text: String, count: Int) -> [Int]? {
        var result: [Int] = []
        for part in text.split(separator: ",") {
            let ends = part.split(separator: "-", omittingEmptySubsequences: false).map { Int($0.trimmingCharacters(in: .whitespaces)) }
            guard (1...2).contains(ends.count), let first = ends[0], let last = ends[ends.count - 1],
                  (1...count).contains(first), (1...count).contains(last) else { return nil }
            result += first <= last ? Array(first...last) : (last...first).reversed()
        }
        return result.isEmpty ? nil : result.map { $0 - 1 }
    }

    /// "1:05", "65" or "0:01:05.5" as seconds.
    static func seconds(_ text: String) -> Double? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: ":", omittingEmptySubsequences: false).map { Double($0) }
        guard (1...3).contains(parts.count), parts.allSatisfy({ $0.map { $0 >= 0 && $0.isFinite } ?? false }) else { return nil }
        return parts.reduce(0) { $0 * 60 + ($1 ?? 0) }
    }

    static func changeCase(_ text: String, to style: String) -> String {
        switch style {
        case "UPPERCASE": return text.localizedUppercase
        case "lowercase": return text.localizedLowercase
        case "Title Case": return text.localizedCapitalized
        default:
            // Sentences are found in capitals: a full stop before a small letter doesn't count as an end.
            let capitals = text.localizedUppercase
            var result = ""
            capitals.enumerateSubstrings(in: capitals.startIndex..., options: [.bySentences, .substringNotRequired]) { _, _, range, _ in
                let sentence = capitals[range].lowercased()
                guard let first = sentence.firstIndex(where: \.isLetter) else { result += sentence; return }
                result += sentence[..<first] + sentence[first].uppercased() + sentence[sentence.index(after: first)...]
            }
            return result
        }
    }

    static func wordCount(_ text: String) -> String {
        var words = 0
        text.enumerateSubstrings(in: text.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in words += 1 }
        let lines = text.isEmpty ? 0 : text.components(separatedBy: .newlines).count
        let paragraphs = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
        return [(words, "word"), (text.count, "character"), (lines, "line"), (paragraphs, "paragraph")]
            .map { "\($0) \($1)\($0 == 1 ? "" : "s")" }.joined(separator: " · ")
    }
}
