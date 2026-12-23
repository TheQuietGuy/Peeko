import AppKit
import AVFoundation
import CoreImage.CIFilterBuiltins
import ImageIO
import PDFKit
import UniformTypeIdentifiers
import Vision

/// What went wrong, in words the tray can show as they are.
struct FileToolError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// Does what a `FileTool` promises, with Apple's own frameworks and nothing leaving this Mac.
/// Results are saved beside the original, under a new name; originals are never changed.
enum FileToolRunner {
    struct Output: Sendable {
        var files: [URL] = []
        /// Something to read and copy, like the text in a picture.
        var text: String?
    }

    /// `values` answer the tool's `fields`, in order. Files the tool can't use are skipped.
    static func run(_ tool: FileTool, on urls: [URL], values: [String]) async throws -> Output {
        let files = tool.usable(urls)
        guard tool.sources.isEmpty || !files.isEmpty else { throw FileToolError("\(tool.title) can't use these files.") }
        func value(_ index: Int) -> String { values.indices.contains(index) ? values[index] : "" }
        let ordered = value(0) == "By name" ? files.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending } : files

        switch tool {
        // Made from all the files together.
        case .zip: return Output(files: [try TrayActions.zip(files)])
        case .mergePDF: return Output(files: [try TrayActions.mergePDF(ordered)])
        case .mergeVideos: return Output(files: [try await mergeVideos(ordered)])
        case .replaceAudio:
            let video = files.first { FileTool.source(of: $0) == .video }!
            return Output(files: [try await replaceAudio(of: video, with: files.first { $0 != video }!, looping: value(0) == "Loop it")])
        case .rename: return Output(files: try renamedCopies(files, find: value(0), replace: value(1), numbered: value(2) == "Yes"))
        // Text you typed.
        case .wordCount: return Output(text: FileTool.wordCount(value(0)))
        case .changeCase: return Output(text: FileTool.changeCase(value(0), to: value(1)))
        case .qrCode: return Output(files: [try qrCode(value(0))])
        case .pickColor: return Output()
        case .addPassword where value(0) != value(1): throw FileToolError("The two passwords aren't the same.")
        // Text to read.
        case .extractText, .info:
            var parts: [String] = []
            for file in files {
                let text = tool == .info ? try await info(file) : try await text(in: file)
                parts.append(files.count > 1 ? "\(file.lastPathComponent)\n\(text)" : text)
            }
            return Output(text: parts.joined(separator: "\n\n"))
        default: break
        }

        // One file at a time. What was made before a failure is kept and reported.
        var made: [URL] = []
        for file in files {
            do {
                made.append(try await runOne(tool, on: file, value: value))
            } catch where !made.isEmpty {
                return Output(files: made, text: "\(file.lastPathComponent): \(error.localizedDescription)")
            }
        }
        return Output(files: made)
    }

    private static func runOne(_ tool: FileTool, on file: URL, value: (Int) -> String) async throws -> URL {
        let folder = TrayActions.outputFolder(for: file)
        switch tool {
        case .convert:
            guard let format = FileExportFormat.allCases.first(where: { $0.displayName == value(0) }) else { throw FileConversionError.unsupportedSourceFormat }
            let quality = percent(value(1))
            if format.kind == .document || format.kind == .pdf {
                return try await MainActor.run { try FileConverter.convert(at: file, to: format, destinationFolder: folder) }
            }
            return try FileConverter.convert(at: file, to: format, quality: quality, destinationFolder: folder)
        case .convertAudio:
            return try FileConverter.convert(at: file, to: audioFormat(value(0)), destinationFolder: folder)

        case .convertVideo:
            let type: AVFileType = value(0) == "MP4" ? .mp4 : .mov
            let presets = switch value(1) {
            case "HEVC": [AVAssetExportPresetHEVCHighestQuality]
            case "H.264": [AVAssetExportPresetHighestQuality]
            // Some videos hold sound or pictures MP4 can't: those are encoded again.
            default: [AVAssetExportPresetPassthrough, AVAssetExportPresetHighestQuality]
            }
            return try await export(AVURLAsset(url: file), presets, to: output(file, "converted", ext: type == .mp4 ? "mp4" : "mov"), type: type)
        case .trim: return try await trim(file, from: value(0), to: value(1), fast: value(2) == "Fast")
        case .videoToGIF: return try await gif(file, width: Int(value(0)) ?? 480, fps: Int(value(1)) ?? 12)
        case .mute:
            let source = AVURLAsset(url: file)
            let composition = AVMutableComposition()
            try await add(.video, of: source, to: composition)
            return try await export(composition, [AVAssetExportPresetPassthrough, AVAssetExportPresetHighestQuality], to: movieOutput(file, "muted"))
        case .changeSpeed:
            let speed = Double(value(0).dropLast()) ?? 1
            let source = AVURLAsset(url: file)
            let composition = AVMutableComposition()
            try await add(.video, of: source, to: composition)
            try await add(.audio, of: source, to: composition)
            let whole = CMTimeRange(start: .zero, duration: composition.duration)
            composition.scaleTimeRange(whole, toDuration: CMTimeMultiplyByFloat64(whole.duration, multiplier: 1 / speed))
            guard let track = composition.tracks(withMediaType: .video).first else { throw FileConversionError.failedToReadSource }
            // The frame rate it had: at 4× every frame squeezed in would make 120 a second.
            let rate = try await source.loadTracks(withMediaType: .video).first?.load(.nominalFrameRate) ?? 30
            let video = try await AVMutableVideoComposition.videoComposition(withPropertiesOf: composition)
            video.sourceTrackIDForFrameTiming = kCMPersistentTrackID_Invalid
            video.frameDuration = CMTime(value: 600, timescale: CMTimeScale(max(1, rate) * 600))
            return try await export(composition, [AVAssetExportPresetHighestQuality], to: movieOutput(file, value(0)),
                                    range: track.timeRange, composition: video)
        case .compressVideo:
            let preset = switch value(0) {
            case "1080p": AVAssetExportPresetHEVC1920x1080
            case "540p": AVAssetExportPreset960x540
            default: AVAssetExportPreset1280x720
            }
            return try smaller(try await export(AVURLAsset(url: file), [preset], to: output(file, "compressed", ext: "mp4"), type: .mp4), than: file)
        case .resizeVideo:
            let preset = switch value(0) {
            case "1080p": AVAssetExportPreset1920x1080
            case "540p": AVAssetExportPreset960x540
            default: AVAssetExportPreset1280x720
            }
            return try await export(AVURLAsset(url: file), [preset], to: movieOutput(file, value(0)))
        case .extractFrames: return try await frames(file, every: Double(value(0).dropLast(2)) ?? 1)
        case .extractAudio: return try await extractAudio(file, format: audioFormat(value(0)))

        case .resizeImage:
            guard let width = Int(value(0)), let height = Int(value(1)), (1...16_000).contains(width), (1...16_000).contains(height) else {
                throw FileToolError("Width and height must be between 1 and 16000.")
            }
            let image = try load(file)
            var size = CGSize(width: width, height: height)
            if value(2) == "Keep" {
                let scale = min(size.width / CGFloat(image.width), size.height / CGFloat(image.height))
                size = CGSize(width: max(1, (CGFloat(image.width) * scale).rounded()), height: max(1, (CGFloat(image.height) * scale).rounded()))
            }
            return try save(draw(size) { $0.draw(image, in: CGRect(origin: .zero, size: size)) }, like: file, "resized", quality: 0.9)
        case .rotateImage:
            let turn: CGImagePropertyOrientation = switch value(0) {
            case "Left": .left
            case "Upside down": .down
            case "Flip across": .upMirrored
            case "Flip down": .downMirrored
            default: .right
            }
            return try save(render(CIImage(cgImage: load(file)).oriented(turn)), like: file, "rotated", quality: 0.95)
        case .removeBackground: return try removeBackground(file, edge: value(0), softness: value(1))
        case .trimTransparent: return try trimTransparent(file, padding: Int(value(0).dropLast(3)) ?? 0)
        case .removeMetadata:
            // The picture drawn again, the right way up, with nothing else copied over.
            return try save(load(file), like: file, "no metadata", quality: 0.95, keepsMetadata: false)
        case .compressImage:
            let type: UTType = value(0) == "HEIC" ? .heic : .jpeg
            return try smaller(save(load(file), like: file, "compressed", as: type, quality: percent(value(1))), than: file)
        case .watermark: return try watermark(file, text: value(0), place: value(1), strength: percent(value(2)))

        case .splitPDF:
            let document = try openPDF(file)
            let folder = try newFolder(for: file, "pages")
            for index in 0..<document.pageCount {
                try write(document, pages: [index], to: folder.appendingPathComponent("\(stem(file)) - page \(index + 1).pdf"))
            }
            return folder
        case .pdfToImages: return try pdfToImages(file, type: value(0) == "JPEG" ? .jpeg : .png, dpi: Double(value(1).dropLast(4)) ?? 150)
        case .addPassword:
            let target = output(file, "locked", ext: "pdf")
            let options: [PDFDocumentWriteOption: Any] = [.userPasswordOption: value(0), .ownerPasswordOption: value(0)]
            guard try openPDF(file).write(to: target, withOptions: options), PDFDocument(url: target)?.isLocked == true else {
                // Never hand over a file that only looks locked.
                try? FileManager.default.removeItem(at: target)
                throw FileToolError("\(file.lastPathComponent) couldn't be locked.")
            }
            return target
        case .removePassword:
            guard let document = PDFDocument(url: file) else { throw FileConversionError.failedToReadSource }
            guard document.isEncrypted else { throw FileToolError("\(file.lastPathComponent) has no password.") }
            guard !document.isLocked || document.unlock(withPassword: value(0)) else { throw FileToolError("That isn't the password.") }
            // Saving the document itself would keep the password; its pages don't carry one.
            return try write(document, pages: Array(0..<document.pageCount), to: output(file, "unlocked", ext: "pdf"))
        case .compressPDF:
            let document = try openPDF(file)
            // Copied pages: saving the opened document again leaves its pictures as they are.
            return try smaller(write(document, pages: Array(0..<document.pageCount), to: output(file, "compressed", ext: "pdf"),
                                     options: [.saveImagesAsJPEGOption: true, .optimizeImagesForScreenOption: true]), than: file)
        case .deletePages, .extractPages, .organizePages:
            let document = try openPDF(file)
            guard let listed = FileTool.pages(value(0), count: document.pageCount) else {
                throw FileToolError("Type pages from 1 to \(document.pageCount), like 2, 4-6.")
            }
            let rest = (0..<document.pageCount).filter { !listed.contains($0) }
            let pages = tool == .deletePages ? rest : tool == .extractPages ? listed : listed + rest
            guard !pages.isEmpty else { throw FileToolError("That would delete every page.") }
            let name = tool == .deletePages ? "pages removed" : tool == .extractPages ? "pages" : "reordered"
            return try write(document, pages: pages, to: output(file, name, ext: "pdf"))
        case .unzip: return try unzip(file)
        default: throw FileConversionError.unsupportedSourceFormat
        }
    }

    // MARK: Names and files

    private static func stem(_ file: URL) -> String { file.deletingPathExtension().lastPathComponent }

    private static func output(_ file: URL, _ note: String, ext: String) -> URL {
        TrayActions.unique(in: TrayActions.outputFolder(for: file), name: "\(stem(file)) (\(note))", extension: ext)
    }

    /// MP4 stays MP4; anything else becomes MOV, which can hold whatever it had inside.
    private static func movieOutput(_ file: URL, _ note: String) -> URL {
        output(file, note, ext: file.pathExtension.lowercased() == "mov" ? "mov" : "mp4")
    }

    private static func newFolder(for file: URL, _ note: String) throws -> URL {
        let folder = output(file, note, ext: "")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        return folder
    }

    /// Keeps the result only when it's worth having.
    private static func smaller(_ result: URL, than original: URL) throws -> URL {
        func size(_ url: URL) throws -> Int { try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0 }
        guard try size(result) < size(original) else {
            try? FileManager.default.removeItem(at: result)
            throw FileToolError("\(original.lastPathComponent) is already as small as this makes it.")
        }
        return result
    }

    private static func percent(_ text: String) -> Double { (Double(text.dropLast()) ?? 100) / 100 }

    private static func audioFormat(_ name: String) -> FileExportFormat { name == "WAV" ? .wav : name == "AIFF" ? .aiff : .m4a }

    private static func renamedCopies(_ files: [URL], find: String, replace: String, numbered: Bool) throws -> [URL] {
        guard !find.isEmpty || numbered else { throw FileToolError("Type what to find, or number them.") }
        return try files.enumerated().map { index, file in
            var name = find.isEmpty ? stem(file) : stem(file).replacingOccurrences(of: find, with: replace)
            if numbered { name += " \(index + 1)" }
            name = name.replacingOccurrences(of: "/", with: "-")
            guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { throw FileToolError("That leaves no name.") }
            let target = TrayActions.unique(in: TrayActions.outputFolder(for: file), name: name, extension: file.pathExtension)
            try FileManager.default.copyItem(at: file, to: target)
            return target
        }
    }

    /// Opens an archive into a new folder of its own, so nothing already there is written over.
    private static func unzip(_ file: URL) throws -> URL {
        let folder = TrayActions.unique(in: TrayActions.outputFolder(for: file), name: stem(file), extension: "")
        do {
            try TrayActions.ditto(["-x", "-k", file.path, folder.path])
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw FileToolError("\(file.lastPathComponent) couldn't be opened. It may be damaged or need a password.")
        }
        return folder
    }

    private static func qrCode(_ text: String) throws -> URL {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard !text.isEmpty, let code = filter.outputImage else { throw FileToolError("That's too long for a QR code.") }
        // A white edge of four squares: phones need it to find the code.
        let framed = code.composited(over: CIImage(color: .white).cropped(to: code.extent.insetBy(dx: -4, dy: -4)))
        let image = try render(framed.samplingNearest().transformed(by: CGAffineTransform(scaleX: 16, y: 16)))
        let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        let target = TrayActions.unique(in: folder, name: "QR Code", extension: "png")
        try write(image, to: target, type: .png)
        return target
    }

    // MARK: Pictures

    /// The picture the right way up, whichever way the camera was held.
    private static func load(_ file: URL) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, let height = properties[kCGImagePropertyPixelHeight] as? Int,
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: max(width, height),
              ] as CFDictionary) else { throw FileConversionError.failedToReadSource }
        return image
    }

    private static func draw(_ size: CGSize, _ body: (CGContext) -> Void) throws -> CGImage {
        guard let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.displayP3)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw FileConversionError.conversionFailed
        }
        context.interpolationQuality = .high
        body(context)
        guard let image = context.makeImage() else { throw FileConversionError.conversionFailed }
        return image
    }

    private static func render(_ image: CIImage) throws -> CGImage {
        guard let result = CIContext().createCGImage(image, from: image.extent, format: .RGBA8,
                                                     colorSpace: image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!) else {
            throw FileConversionError.conversionFailed
        }
        return result
    }

    /// Saves in the original's own format where this Mac can write it, else PNG. Its date, camera
    /// and place come along unless they're what's being removed.
    private static func save(_ image: CGImage, like file: URL, _ note: String, as wanted: UTType? = nil, quality: Double, keepsMetadata: Bool = true) throws -> URL {
        let source = CGImageSourceCreateWithURL(file as CFURL, nil)
        let own = source.flatMap(CGImageSourceGetType).flatMap { UTType($0 as String) }
        let writable = Set(CGImageDestinationCopyTypeIdentifiers() as? [String] ?? [])
        let type = [wanted, own].compactMap { $0 }.first { writable.contains($0.identifier) } ?? .png
        let ext = type == own ? file.pathExtension : type == .jpeg ? "jpg" : type.preferredFilenameExtension ?? "png"
        var metadata: [CFString: Any] = [:]
        if keepsMetadata, let source, let all = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
            // The picture is already the right way up, so it mustn't be turned again.
            metadata = all.filter { [kCGImagePropertyExifDictionary, kCGImagePropertyGPSDictionary, kCGImagePropertyIPTCDictionary].contains($0.key) }
            if var tiff = all[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
                tiff[kCGImagePropertyTIFFOrientation] = nil
                metadata[kCGImagePropertyTIFFDictionary] = tiff
            }
        }
        let target = output(file, note, ext: ext)
        try write(image, to: target, type: type, properties: metadata.merging([kCGImageDestinationLossyCompressionQuality: quality]) { $1 })
        return target
    }

    private static func write(_ image: CGImage, to target: URL, type: UTType, properties: [CFString: Any] = [:]) throws {
        guard let destination = CGImageDestinationCreateWithURL(target as CFURL, type.identifier as CFString, 1, nil) else {
            throw FileConversionError.failedToCreateDestination
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            try? FileManager.default.removeItem(at: target)
            throw FileConversionError.conversionFailed
        }
    }

    private static func removeBackground(_ file: URL, edge: String, softness: String) throws -> URL {
        let image = try load(file)
        let handler = VNImageRequestHandler(cgImage: image)
        let request = VNGenerateForegroundInstanceMaskRequest()
        try handler.perform([request])
        guard let found = request.results?.first, !found.allInstances.isEmpty else {
            throw FileToolError("Nothing stands out from the background in \(file.lastPathComponent).")
        }
        let picture = CIImage(cgImage: image)
        var mask = CIImage(cvPixelBuffer: try found.generateScaledMaskForImage(forInstances: found.allInstances, from: handler))
        let reach = Float(max(image.width, image.height)) / 400
        if edge == "Tighter" { mask = mask.applyingFilter("CIMorphologyMinimum", parameters: ["inputRadius": reach]) }
        if edge == "Wider" { mask = mask.applyingFilter("CIMorphologyMaximum", parameters: ["inputRadius": reach]) }
        if softness != "None" { mask = mask.clampedToExtent().applyingGaussianBlur(sigma: Double(reach) * (softness == "More" ? 2 : 1)) }
        let blend = CIFilter.blendWithMask()
        blend.inputImage = picture
        blend.backgroundImage = CIImage(color: .clear).cropped(to: picture.extent)
        blend.maskImage = mask.cropped(to: picture.extent)
        guard let result = blend.outputImage?.cropped(to: picture.extent) else { throw FileConversionError.conversionFailed }
        let target = output(file, "no background", ext: "png")
        try write(render(result), to: target, type: .png)
        return target
    }

    private static func trimTransparent(_ file: URL, padding: Int) throws -> URL {
        let image = try load(file)
        let width = image.width, height = image.height
        var alpha = [UInt8](repeating: 0, count: width * height)
        let drawn = alpha.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { throw FileConversionError.conversionFailed }
        var left = width, right = -1, top = height, bottom = -1
        for y in 0..<height {
            for x in 0..<width where alpha[y * width + x] > 8 {
                left = min(left, x); right = max(right, x); top = min(top, y); bottom = max(bottom, y)
            }
        }
        guard right >= 0 else { throw FileToolError("\(file.lastPathComponent) is completely transparent.") }
        let box = CGRect(x: left - padding, y: top - padding, width: right - left + 1 + 2 * padding, height: bottom - top + 1 + 2 * padding)
            .intersection(CGRect(x: 0, y: 0, width: width, height: height))
        guard box.size != CGSize(width: width, height: height) else { throw FileToolError("\(file.lastPathComponent) has no empty edges.") }
        guard let cropped = image.cropping(to: box) else { throw FileConversionError.conversionFailed }
        return try save(cropped, like: file, "trimmed", quality: 0.95)
    }

    private static func watermark(_ file: URL, text: String, place: String, strength: Double) throws -> URL {
        let image = try load(file)
        let size = CGSize(width: image.width, height: image.height)
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.6 * strength)
        shadow.shadowBlurRadius = size.height / 200
        func mark(_ points: CGFloat) -> NSAttributedString {
            NSAttributedString(string: text, attributes: [
                .font: NSFont.systemFont(ofSize: points, weight: .semibold),
                .foregroundColor: NSColor.white.withAlphaComponent(strength), .shadow: shadow,
            ])
        }
        var points = max(10, min(size.width, size.height) * (place == "Center" ? 0.1 : 0.045))
        // Long text shrinks to fit rather than running off the picture.
        points *= min(1, size.width * 0.9 / max(1, mark(points).size().width))
        let label = mark(points), box = label.size(), margin = min(size.width, size.height) * 0.03
        let x = place == "Center" ? (size.width - box.width) / 2 : place.hasSuffix("right") ? size.width - box.width - margin : margin
        let y = place == "Center" ? (size.height - box.height) / 2 : place.hasPrefix("Top") ? size.height - box.height - margin : margin
        let marked = try draw(size) { context in
            context.draw(image, in: CGRect(origin: .zero, size: size))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            label.draw(at: CGPoint(x: x, y: y))
            NSGraphicsContext.restoreGraphicsState()
        }
        return try save(marked, like: file, "watermarked", quality: 0.95)
    }

    // MARK: PDFs

    private static func openPDF(_ file: URL) throws -> PDFDocument {
        guard let document = PDFDocument(url: file) else { throw FileConversionError.failedToReadSource }
        guard !document.isLocked else { throw FileToolError("\(file.lastPathComponent) has a password. Use Remove Password first.") }
        return document
    }

    @discardableResult
    private static func write(_ document: PDFDocument, pages: [Int], to target: URL, options: [PDFDocumentWriteOption: Any] = [:]) throws -> URL {
        let result = PDFDocument()
        for index in pages {
            guard let page = document.page(at: index)?.copy() as? PDFPage else { throw FileConversionError.failedToReadSource }
            result.insert(page, at: result.pageCount)
        }
        if let outline = document.outlineRoot { result.outlineRoot = copy(outline, from: document, pages: pages, to: result) }
        guard result.write(to: target, withOptions: options) else { throw FileConversionError.conversionFailed }
        return target
    }

    /// Bookmarks, pointing at the copied pages. Ones to pages that were left out go.
    private static func copy(_ outline: PDFOutline, from old: PDFDocument, pages: [Int], to new: PDFDocument) -> PDFOutline? {
        let result = PDFOutline()
        var leadsSomewhere = false
        result.label = outline.label
        if let destination = outline.destination, let page = destination.page,
           let index = pages.firstIndex(of: old.index(for: page)), let target = new.page(at: index) {
            result.destination = PDFDestination(page: target, at: destination.point)
            leadsSomewhere = true
        }
        for index in 0..<outline.numberOfChildren {
            guard let child = outline.child(at: index).flatMap({ copy($0, from: old, pages: pages, to: new) }) else { continue }
            result.insertChild(child, at: result.numberOfChildren)
            leadsSomewhere = true
        }
        return leadsSomewhere ? result : nil
    }

    private static func picture(of page: PDFPage, dpi: Double) throws -> CGImage {
        let scale = dpi / 72
        var size = page.bounds(for: .cropBox).size
        if page.rotation % 180 != 0 { size = CGSize(width: size.height, height: size.width) }
        let pixels = CGSize(width: max(1, (size.width * scale).rounded()), height: max(1, (size.height * scale).rounded()))
        guard pixels.width * pixels.height < 400_000_000 else { throw FileToolError("That page is too big at this detail.") }
        return try draw(pixels) { context in
            context.setFillColor(.white)
            context.fill(CGRect(origin: .zero, size: pixels))
            context.scaleBy(x: scale, y: scale)
            page.draw(with: .cropBox, to: context)
        }
    }

    private static func pdfToImages(_ file: URL, type: UTType, dpi: Double) throws -> URL {
        let document = try openPDF(file)
        let folder = try newFolder(for: file, "images")
        for index in 0..<document.pageCount {
            try autoreleasepool {
                guard let page = document.page(at: index) else { return }
                let target = folder.appendingPathComponent("\(stem(file)) - page \(index + 1).\(type == .jpeg ? "jpg" : "png")")
                try write(picture(of: page, dpi: dpi), to: target, type: type,
                          properties: [kCGImageDestinationLossyCompressionQuality: 0.9, kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi])
            }
        }
        return folder
    }

    // MARK: Text and facts

    private static func text(in file: URL) async throws -> String {
        var parts: [String] = []
        switch FileTool.source(of: file) {
        case .pdf:
            let document = try openPDF(file)
            for index in 0..<document.pageCount {
                guard let page = document.page(at: index) else { continue }
                if let text = page.string, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    parts.append(text)
                } else {
                    // A scanned page: read it like a photo.
                    let data = NSMutableData()
                    guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { continue }
                    CGImageDestinationAddImage(destination, try picture(of: page, dpi: 200), nil)
                    guard CGImageDestinationFinalize(destination), let text = await TextRecognizer.text(in: data as Data) else { continue }
                    parts.append(text)
                }
            }
        case .document:
            parts.append(try await MainActor.run { try NSAttributedString(url: file, options: [:], documentAttributes: nil).string })
        default:
            if let text = await TextRecognizer.text(in: try Data(contentsOf: file)) { parts.append(text) }
        }
        guard !parts.isEmpty else { throw FileToolError("No text found in \(file.lastPathComponent).") }
        return parts.joined(separator: "\n\n")
    }

    private static func info(_ file: URL) async throws -> String {
        let bytes = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        let size = Int64(bytes).formatted(.byteCount(style: .file))
        if FileTool.source(of: file) == .image {
            guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
                  let all = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else { throw FileConversionError.failedToReadSource }
            let exif = all[kCGImagePropertyExifDictionary] as? [CFString: Any], tiff = all[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
            let gps = all[kCGImagePropertyGPSDictionary] as? [CFString: Any]
            func coordinate(_ value: CFString, _ side: CFString) -> String? {
                (gps?[value] as? Double).map { String(format: "%.5f° ", $0) + (gps?[side] as? String ?? "") }
            }
            let place = [coordinate(kCGImagePropertyGPSLatitude, kCGImagePropertyGPSLatitudeRef),
                         coordinate(kCGImagePropertyGPSLongitude, kCGImagePropertyGPSLongitudeRef)].compactMap { $0 }.joined(separator: ", ")
            return [
                "\(all[kCGImagePropertyPixelWidth] ?? "?") × \(all[kCGImagePropertyPixelHeight] ?? "?") · \(size)",
                (exif?[kCGImagePropertyExifDateTimeOriginal] as? String).map { "Taken: \($0)" },
                (tiff?[kCGImagePropertyTIFFModel] as? String).map { "Camera: \($0)" },
                place.isEmpty ? "No location inside" : "Location: \(place)",
            ].compactMap { $0 }.joined(separator: "\n")
        }
        let asset = AVURLAsset(url: file)
        var lines = [Duration.seconds(try await asset.load(.duration).seconds).formatted(.time(pattern: .hourMinuteSecond)) + " · \(size)"]
        for track in try await asset.load(.tracks) {
            guard let format = try await track.load(.formatDescriptions).first else { continue }
            let code = format.mediaSubType.description.trimmingCharacters(in: CharacterSet(charactersIn: "' "))
            if track.mediaType == .video {
                let (natural, transform, rate) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate)
                let shown = natural.applying(transform)
                lines.append("Video: \(Int(abs(shown.width))) × \(Int(abs(shown.height))) · \(rate.formatted(.number.precision(.fractionLength(0...2)))) fps · \(codec(code))")
            } else if track.mediaType == .audio, let audio = format.audioStreamBasicDescription {
                lines.append("Sound: \(codec(code)) · \(Int(audio.mSampleRate)) Hz · \(audio.mChannelsPerFrame == 1 ? "mono" : "\(audio.mChannelsPerFrame) channels")")
            }
        }
        return lines.joined(separator: "\n")
    }

    private static func codec(_ code: String) -> String {
        ["avc1": "H.264", "hvc1": "HEVC", "hev1": "HEVC", "aac": "AAC", "lpcm": "uncompressed", ".mp3": "MP3", "alac": "Apple Lossless", "av01": "AV1"][code] ?? code
    }

    // MARK: Video and sound

    /// Saves `asset`, trying each preset in turn: the first that can hold what's inside wins.
    private static func export(_ asset: AVAsset, _ presets: [String], to target: URL, type: AVFileType? = nil,
                               range: CMTimeRange? = nil, composition: AVVideoComposition? = nil) async throws -> URL {
        let type = type ?? (target.pathExtension == "mov" ? .mov : target.pathExtension == "m4a" ? .m4a : .mp4)
        var failure: Error = FileConversionError.conversionFailed
        for preset in presets {
            // MP4 takes almost any sound as it is, but few players play it: that's encoded again.
            if preset == AVAssetExportPresetPassthrough, type == .mp4, try await !playsAnywhere(asset) { continue }
            guard let session = AVAssetExportSession(asset: asset, presetName: preset), session.supportedFileTypes.contains(type) else { continue }
            session.outputURL = target
            session.outputFileType = type
            session.shouldOptimizeForNetworkUse = true
            session.audioTimePitchAlgorithm = .spectral
            if let range { session.timeRange = range }
            session.videoComposition = composition
            await session.export()
            if session.status == .completed { return target }
            failure = session.error ?? failure
            try? FileManager.default.removeItem(at: target)
        }
        throw failure
    }

    /// H.264 or HEVC pictures with AAC sound: what every MP4 player can play.
    private static func playsAnywhere(_ asset: AVAsset) async throws -> Bool {
        for track in try await asset.load(.tracks) where [.video, .audio].contains(track.mediaType) {
            for format in try await track.load(.formatDescriptions)
            where ![.h264, .hevc, .mpeg4AAC].contains(format.mediaSubType) { return false }
        }
        return true
    }

    /// Adds a file's first track of a kind to the end of `composition`, the right way up.
    @discardableResult
    private static func add(_ kind: AVMediaType, of source: AVAsset, to composition: AVMutableComposition, at start: CMTime = .zero, length: CMTime? = nil) async throws -> Bool {
        guard let track = try await source.loadTracks(withMediaType: kind).first else { return false }
        let (range, transform) = try await track.load(.timeRange, .preferredTransform)
        let own = composition.tracks(withMediaType: kind).first
        guard let target = own ?? composition.addMutableTrack(withMediaType: kind, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw FileConversionError.conversionFailed
        }
        try target.insertTimeRange(CMTimeRange(start: range.start, duration: length.map { min($0, range.duration) } ?? range.duration), of: track, at: start)
        if own == nil { target.preferredTransform = transform }
        return true
    }

    private static func trim(_ file: URL, from: String, to: String, fast: Bool) async throws -> URL {
        let asset = AVURLAsset(url: file)
        let length = try await asset.load(.duration).seconds
        let start = from.isEmpty ? 0 : FileTool.seconds(from), end = to.isEmpty ? length : FileTool.seconds(to)
        guard let start, let end, start < min(end, length) else {
            throw FileToolError("Type times like 0:05, with From before To. This one is \(Duration.seconds(length).formatted(.time(pattern: .minuteSecond))) long.")
        }
        let range = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600), end: CMTime(seconds: min(end, length), preferredTimescale: 600))
        if FileTool.source(of: file) == .audio {
            return try await export(asset, [AVAssetExportPresetAppleM4A], to: output(file, "trimmed", ext: "m4a"), range: range)
        }
        if fast { return try await export(asset, [AVAssetExportPresetPassthrough, AVAssetExportPresetHighestQuality], to: movieOutput(file, "trimmed"), range: range) }
        // Drawn again frame by frame: without this the cut part stays hidden inside the file.
        return try await export(asset, [AVAssetExportPresetHighestQuality], to: movieOutput(file, "trimmed"), range: range,
                                composition: AVMutableVideoComposition.videoComposition(withPropertiesOf: asset))
    }

    /// Makes stills at exact times, with the video's length and frames a second.
    private static func frameMaker(_ file: URL) async throws -> (AVAssetImageGenerator, Double, Float) {
        let asset = AVURLAsset(url: file)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw FileConversionError.failedToReadSource }
        let maker = AVAssetImageGenerator(asset: asset)
        maker.appliesPreferredTrackTransform = true
        maker.requestedTimeToleranceBefore = .zero
        maker.requestedTimeToleranceAfter = .zero
        return (maker, try await track.load(.timeRange).duration.seconds, try await track.load(.nominalFrameRate))
    }

    /// At most 30 seconds, and at most 800 MB of frames.
    static func gifFrames(seconds: Double, fps: Int, bytesPerFrame: Int) -> Int {
        max(1, min(Int(min(seconds, 30) * Double(fps)), 800_000_000 / max(bytesPerFrame, 1)))
    }

    private static func gif(_ file: URL, width: Int, fps: Int) async throws -> URL {
        let (maker, length, rate) = try await frameMaker(file)
        maker.maximumSize = CGSize(width: width, height: 0)
        // Asking for more frames than the video has fails.
        let fps = max(1, min(fps, Int(rate)))
        // The first 30 seconds: longer GIFs get too big to send. Every frame stays in memory until
        // it's saved, so a big, smooth one is shorter still.
        let first = try await maker.image(at: .zero).image
        let count = gifFrames(seconds: length, fps: fps, bytesPerFrame: first.bytesPerRow * first.height)
        let target = output(file, "clip", ext: "gif")
        guard let destination = CGImageDestinationCreateWithURL(target as CFURL, UTType.gif.identifier as CFString, count, nil) else {
            throw FileConversionError.failedToCreateDestination
        }
        CGImageDestinationSetProperties(destination, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        let frame = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFUnclampedDelayTime: 1 / Double(fps)]] as CFDictionary
        do {
            var last: CGImage? = first
            for index in 0..<count {
                // Screen recordings skip frames where nothing moved: the one before stands in.
                do { last = try await maker.image(at: CMTime(value: CMTimeValue(index), timescale: CMTimeScale(fps))).image } catch where last != nil {}
                if let last { CGImageDestinationAddImage(destination, last, frame) }
            }
            guard CGImageDestinationFinalize(destination) else { throw FileConversionError.conversionFailed }
        } catch {
            try? FileManager.default.removeItem(at: target)
            throw error
        }
        return target
    }

    private static func frames(_ file: URL, every step: Double) async throws -> URL {
        let (maker, length, _) = try await frameMaker(file)
        let folder = try newFolder(for: file, "frames")
        // The first minute.
        var last: CGImage?
        for (index, time) in stride(from: 0, to: max(min(length, 60), 0.01), by: step).enumerated() {
            // As for a GIF: a frame the recording skipped is the one before.
            do { last = try await maker.image(at: CMTime(seconds: time, preferredTimescale: 600)).image } catch where last != nil {}
            guard let last else { continue }
            try write(last, to: folder.appendingPathComponent(String(format: "%@ - frame %03d.png", stem(file), index + 1)), type: .png)
        }
        return folder
    }

    private static func extractAudio(_ file: URL, format: FileExportFormat) async throws -> URL {
        let asset = AVURLAsset(url: file)
        guard try await !asset.loadTracks(withMediaType: .audio).isEmpty else { throw FileToolError("\(file.lastPathComponent) has no sound.") }
        let target = TrayActions.unique(in: TrayActions.outputFolder(for: file), name: stem(file), extension: format.fileExtension)
        guard format != .m4a else { return try await export(asset, [AVAssetExportPresetAppleM4A], to: target) }
        let sound = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        defer { try? FileManager.default.removeItem(at: sound) }
        _ = try await export(asset, [AVAssetExportPresetPassthrough, AVAssetExportPresetAppleM4A], to: sound, type: .m4a)
        do { try FileConverter.convertAudio(sound, to: target, format: format) } catch {
            try? FileManager.default.removeItem(at: target)
            throw error
        }
        return target
    }

    private static func replaceAudio(of video: URL, with sound: URL, looping: Bool) async throws -> URL {
        let composition = AVMutableComposition()
        guard try await add(.video, of: AVURLAsset(url: video), to: composition) else { throw FileConversionError.failedToReadSource }
        let length = composition.duration
        let source = AVURLAsset(url: sound)
        var at = CMTime.zero
        repeat {
            guard try await add(.audio, of: source, to: composition, at: at, length: length - at),
                  let end = composition.tracks(withMediaType: .audio).first?.timeRange.end, end > at else {
                throw FileToolError("\(sound.lastPathComponent) has no sound.")
            }
            at = end
        } while looping && (length - at).seconds > 0.05
        return try await export(composition, [AVAssetExportPresetPassthrough, AVAssetExportPresetHighestQuality], to: movieOutput(video, "new audio"))
    }

    /// Plays the videos one after another, each fitted into the biggest one's frame.
    private static func mergeVideos(_ files: [URL]) async throws -> URL {
        let composition = AVMutableComposition()
        var clips: [(start: CMTime, size: CGSize, transform: CGAffineTransform)] = []
        for file in files {
            let source = AVURLAsset(url: file)
            guard let track = try await source.loadTracks(withMediaType: .video).first else { continue }
            let (natural, transform) = try await track.load(.naturalSize, .preferredTransform)
            let start = composition.tracks(withMediaType: .video).first?.timeRange.end ?? .zero
            try await add(.video, of: source, to: composition, at: start)
            let end = composition.tracks(withMediaType: .video).first?.timeRange.end ?? start
            // Its sound stops with its picture, so the next clip's stays in step.
            try await add(.audio, of: source, to: composition, at: start, length: end - start)
            // Moved so the turned picture starts at zero.
            let box = CGRect(origin: .zero, size: natural).applying(transform)
            clips.append((start, box.size, transform.concatenating(CGAffineTransform(translationX: -box.minX, y: -box.minY))))
        }
        guard let track = composition.tracks(withMediaType: .video).first else { throw FileConversionError.failedToReadSource }
        track.preferredTransform = .identity
        let biggest = clips.map(\.size).max { $0.width * $0.height < $1.width * $1.height } ?? .zero
        // Video encoders want even sizes.
        let frame = CGSize(width: (biggest.width / 2).rounded() * 2, height: (biggest.height / 2).rounded() * 2)
        let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: track)
        for clip in clips {
            let scale = min(frame.width / clip.size.width, frame.height / clip.size.height)
            let fitted = clip.transform.concatenating(CGAffineTransform(scaleX: scale, y: scale))
                .concatenating(CGAffineTransform(translationX: (frame.width - clip.size.width * scale) / 2, y: (frame.height - clip.size.height * scale) / 2))
            layer.setTransform(fitted, at: clip.start)
        }
        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(start: .zero, duration: composition.duration)
        instruction.layerInstructions = [layer]
        let video = AVMutableVideoComposition()
        video.renderSize = frame
        video.frameDuration = CMTime(value: 1, timescale: 30)
        // One set of colours, so an HDR clip beside a normal one doesn't look washed out.
        video.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
        video.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
        video.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
        video.instructions = [instruction]
        let target = TrayActions.unique(in: TrayActions.outputFolder(for: files[0]), name: "Merged", extension: "mp4")
        return try await export(composition, [AVAssetExportPresetHighestQuality], to: target, composition: video)
    }
}
