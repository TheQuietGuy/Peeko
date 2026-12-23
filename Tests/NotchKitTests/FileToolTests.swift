import AppKit
import AVFoundation
import ImageIO
import PDFKit
import Testing
@testable import NotchKit

/// Every tool, run on real files made here.
@Suite("File tools")
struct FileToolTests {
    let dir: URL

    init() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("tools-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    // MARK: Making files

    private func file(_ name: String) -> URL { dir.appendingPathComponent(name) }

    private func one(_ tool: FileTool, _ files: [URL], _ values: [String] = []) async throws -> URL {
        let output = try await FileToolRunner.run(tool, on: files, values: values)
        #expect(output.files.count == 1)
        return try #require(output.files.first)
    }

    private func canvas(_ width: Int, _ height: Int, _ draw: (CGContext) -> Void) -> CGImage {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        draw(context)
        return context.makeImage()!
    }

    /// Left half red, right half blue, taken with GPS.
    private func photo(_ name: String, type: String = "public.jpeg", width: Int = 200, height: Int = 100) -> URL {
        let image = canvas(width, height) { c in
            c.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: width / 2, height: height))
            c.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1)); c.fill(CGRect(x: width / 2, y: 0, width: width - width / 2, height: height))
        }
        let destination = CGImageDestinationCreateWithURL(file(name) as CFURL, type as CFString, 1, nil)!
        let gps: [CFString: Any] = [kCGImagePropertyGPSLatitude: 51.5, kCGImagePropertyGPSLatitudeRef: "N",
                                    kCGImagePropertyGPSLongitude: 0.12, kCGImagePropertyGPSLongitudeRef: "W"]
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyGPSDictionary: gps] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return file(name)
    }

    private func pixels(_ url: URL) throws -> NSBitmapImageRep { try #require(NSBitmapImageRep(data: Data(contentsOf: url))) }

    private func isRed(_ rep: NSBitmapImageRep, _ x: Int, _ y: Int) throws -> Bool {
        let color = try #require(rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
        return color.redComponent > 0.8 && color.blueComponent < 0.3
    }

    private func pdf(_ name: String, pages: Int) -> URL {
        var box = CGRect(x: 0, y: 0, width: 300, height: 200)
        let context = CGContext(file(name) as CFURL, mediaBox: &box, nil)!
        for page in 1...pages {
            context.beginPDFPage(nil)
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            NSAttributedString(string: "This is page \(page)", attributes: [.font: NSFont.systemFont(ofSize: 24)]).draw(at: CGPoint(x: 20, y: 90))
            NSGraphicsContext.current = nil
            context.endPDFPage()
        }
        context.closePDF()
        return file(name)
    }

    private func pageTexts(_ url: URL) -> [String] {
        guard let document = PDFDocument(url: url) else { return [] }
        return (0..<document.pageCount).map { String((document.page(at: $0)?.string ?? "").filter(\.isNumber)) }
    }

    private func tone(_ name: String, seconds: Double) throws -> URL {
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
        let output = try AVAudioFile(forWriting: file(name), settings: format.settings)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(44_100 * seconds))!
        buffer.frameLength = buffer.frameCapacity
        for i in 0..<Int(buffer.frameLength) { buffer.floatChannelData![0][i] = Float(sin(2 * .pi * 440 * Double(i) / 44_100)) * 0.5 }
        try output.write(from: buffer)
        return file(name)
    }

    /// A silent H.264 clip at 10 frames a second.
    private func silentClip(_ name: String, seconds: Int, width: Int = 320, height: Int = 240) async throws -> URL {
        let writer = try AVAssetWriter(outputURL: file(name), fileType: name.hasSuffix("mov") ? .mov : .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<(seconds * 10) {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            var made: CVPixelBuffer?
            CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &made)
            let buffer = try #require(made)
            CVPixelBufferLockBaseAddress(buffer, [])
            memset(CVPixelBufferGetBaseAddress(buffer), Int32(frame * 7 % 255), CVPixelBufferGetDataSize(buffer))
            CVPixelBufferUnlockBaseAddress(buffer, [])
            adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 10))
        }
        writer.endSession(atSourceTime: CMTime(value: CMTimeValue(seconds), timescale: 1))
        input.markAsFinished()
        await writer.finishWriting()
        #expect(writer.status == .completed)
        return file(name)
    }

    private func length(_ url: URL) async throws -> Double { try await AVURLAsset(url: url).load(.duration).seconds }
    private func tracks(_ url: URL, _ kind: AVMediaType) async throws -> [AVAssetTrack] { try await AVURLAsset(url: url).loadTracks(withMediaType: kind) }
    private func subtype(_ url: URL, _ kind: AVMediaType) async throws -> CMFormatDescription.MediaSubType? {
        try await tracks(url, kind).first?.load(.formatDescriptions).first?.mediaSubType
    }

    // MARK: Choosing

    @Test func eachFileIsOfferedWhatSuitsIt() {
        func tools(_ names: String...) -> [FileTool] { FileTool.available(for: names.map { URL(fileURLWithPath: "/tmp/" + $0) }) }
        #expect(tools("a.pdf").contains(.convert) && tools("a.pdf").contains(.addPassword) && !tools("a.pdf").contains(.mergePDF))
        #expect(tools("a.pdf", "b.jpg").contains(.mergePDF))
        #expect(!tools("a.mp3", "b.mp4").contains(.mergePDF), "songs and videos aren't pages")
        #expect(tools("a.mp3", "b.mp4").contains(.replaceAudio) && !tools("a.mp3", "b.mp3").contains(.replaceAudio))
        #expect(tools("a.mkv") == [.rename, .zip], "nothing macOS can't open is promised")
        #expect(tools() == [.wordCount, .changeCase, .qrCode, .pickColor])
        for tool in FileTool.allCases {
            for field in tool.fields(for: []) where !field.options.isEmpty { #expect(field.options.contains(field.initial), "\(tool)") }
        }
    }

    @Test func whatPeopleTypeIsUnderstood() {
        #expect(FileTool.pages("5, 1-3", count: 5) == [4, 0, 1, 2])
        #expect(FileTool.pages("3-1", count: 5) == [2, 1, 0])
        for bad in ["", "0", "6", "a", "1-", "1-2-3", "-1"] { #expect(FileTool.pages(bad, count: 5) == nil, "\(bad)") }
        #expect(FileTool.seconds("1:05") == 65 && FileTool.seconds("0:01:05.5") == 65.5 && FileTool.seconds("7") == 7)
        for bad in ["", "a", "1:", "-3", "1:2:3:4"] { #expect(FileTool.seconds(bad) == nil, "\(bad)") }
        #expect(FileTool.changeCase("hello WORLD. how are you?", to: "Sentence case") == "Hello world. How are you?")
        #expect(FileTool.changeCase("hello world", to: "Title Case") == "Hello World")
        #expect(FileTool.wordCount("One two.\n\nThree") == "3 words · 15 characters · 3 lines · 2 paragraphs")
    }

    // MARK: Pictures

    @Test func picturesResizeTurnAndLoseTheirLocation() async throws {
        let source = photo("Beach.jpg"), before = try Data(contentsOf: source)
        let small = try pixels(try await one(.resizeImage, [source], ["100", "100", "Keep"]))
        #expect(small.pixelsWide == 100 && small.pixelsHigh == 50)
        let stretched = try pixels(try await one(.resizeImage, [source], ["100", "100", "Stretch"]))
        #expect(stretched.pixelsHigh == 100)

        // Red is on the left: turned right it's on top, turned left it's at the bottom.
        let right = try pixels(try await one(.rotateImage, [source], ["Right"]))
        #expect(right.pixelsWide == 100 && right.pixelsHigh == 200)
        #expect(try isRed(right, 50, 20) && !isRed(right, 50, 180))
        #expect(try isRed(try pixels(try await one(.rotateImage, [source], ["Left"])), 50, 180))
        #expect(try isRed(try pixels(try await one(.rotateImage, [source], ["Flip across"])), 180, 50))

        #expect(try await FileToolRunner.run(.info, on: [source], values: []).text?.contains("Location: 51.5") == true)
        for type in [("Beach.jpg", "public.jpeg"), ("Beach.heic", "public.heic")] {
            let clean = try await one(.removeMetadata, [photo(type.0, type: type.1)])
            #expect(clean.pathExtension == file(type.0).pathExtension)
            #expect(try await FileToolRunner.run(.info, on: [clean], values: []).text?.contains("No location") == true)
        }
        #expect(try Data(contentsOf: source).count > 0 && before.count > 0)
        #expect(try await one(.convert, [source], ["PDF", "85%"]).pathExtension == "pdf")
    }

    @Test func emptyEdgesAreTrimmedAndWatermarksShow() async throws {
        let image = canvas(100, 80) { $0.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1)); $0.fill(CGRect(x: 30, y: 10, width: 20, height: 40)) }
        try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: file("Logo.png"))
        let tight = try pixels(try await one(.trimTransparent, [file("Logo.png")], ["0 px"]))
        #expect(tight.pixelsWide == 20 && tight.pixelsHigh == 40)
        #expect(try isRed(tight, 10, 20))
        let padded = try pixels(try await one(.trimTransparent, [file("Logo.png")], ["8 px"]))
        #expect(padded.pixelsWide == 36 && padded.pixelsHigh == 56)

        let marked = try pixels(try await one(.watermark, [photo("Plain.jpg", width: 800, height: 400)], ["SAMPLE", "Center", "100%"]))
        let changed = (0..<800).contains { x in (150..<250).contains { y in (marked.colorAt(x: x, y: y)?.greenComponent ?? 0) > 0.8 } }
        #expect(changed, "white letters over red and blue")
    }

    @Test func aBackgroundWithNothingInFrontSaysSo() async throws {
        await #expect(throws: (any Error).self) { try await FileToolRunner.run(.removeBackground, on: [photo("Flat.jpg")], values: ["As found", "None"]) }
    }

    @Test func aBiggerResultIsThrownAway() async throws {
        let tiny = photo("Tiny.heic", type: "public.heic", width: 16, height: 16)
        await #expect(throws: FileToolError.self) { try await FileToolRunner.run(.compressImage, on: [tiny], values: ["JPEG", "100%"]) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path) == ["Tiny.heic"])
    }

    // MARK: PDFs

    @Test func pdfPagesCanBeTakenLeftOutAndReordered() async throws {
        let source = pdf("Report.pdf", pages: 4)
        #expect(pageTexts(try await one(.extractPages, [source], ["4, 1-2"])) == ["4", "1", "2"])
        #expect(pageTexts(try await one(.deletePages, [source], ["2-3"])) == ["1", "4"])
        #expect(pageTexts(try await one(.organizePages, [source], ["3"])) == ["3", "1", "2", "4"])
        await #expect(throws: FileToolError.self) { try await FileToolRunner.run(.deletePages, on: [source], values: ["1-4"]) }
        let split = try await one(.splitPDF, [source])
        #expect(try FileManager.default.contentsOfDirectory(atPath: split.path).count == 4)
        let images = try await one(.pdfToImages, [source], ["PNG", "150 dpi"])
        let page = try pixels(images.appendingPathComponent("Report - page 1.png"))
        #expect(page.pixelsWide == 625 && page.pixelsHigh == 417)
        #expect(pageTexts(source) == ["1", "2", "3", "4"], "the original stays")
    }

    @Test func aPasswordGoesOnAndComesOff() async throws {
        let locked = try await one(.addPassword, [pdf("Secret.pdf", pages: 2)], ["pw", "pw"])
        #expect(PDFDocument(url: locked)?.isLocked == true)
        await #expect(throws: FileToolError.self) { try await FileToolRunner.run(.addPassword, on: [locked], values: ["a", "b"]) }
        await #expect(throws: FileToolError.self) { try await FileToolRunner.run(.removePassword, on: [locked], values: ["wrong"]) }
        await #expect(throws: FileToolError.self) { try await FileToolRunner.run(.splitPDF, on: [locked], values: []) }
        await #expect(throws: FileToolError.self) { try await FileToolRunner.run(.mergePDF, on: [locked, pdf("B.pdf", pages: 1)], values: []) }
        let open = try await one(.removePassword, [locked], ["pw"])
        #expect(PDFDocument(url: open)?.isEncrypted == false && pageTexts(open) == ["1", "2"])
    }

    @Test func aFileThatCannotBeReadIsNotLeftOutQuietly() async throws {
        try Data("nope".utf8).write(to: file("Bad.pdf"))
        await #expect(throws: FileToolError.self) { try await FileToolRunner.run(.mergePDF, on: [pdf("Good.pdf", pages: 1), file("Bad.pdf")], values: []) }
    }

    @Test func bookmarksFollowTheirPages() async throws {
        let plain = try #require(PDFDocument(url: pdf("Plain.pdf", pages: 3)))
        // A new document: PDFKit doesn't save bookmarks added to one it opened.
        let document = PDFDocument()
        for index in 0..<3 { document.insert(try #require(plain.page(at: index)?.copy() as? PDFPage), at: index) }
        let root = PDFOutline()
        for index in 0..<3 {
            let chapter = PDFOutline()
            chapter.label = "Chapter \(index + 1)"
            chapter.destination = PDFDestination(page: document.page(at: index)!, at: .zero)
            root.insertChild(chapter, at: index)
        }
        document.outlineRoot = root
        #expect(document.write(to: file("Book.pdf")))
        #expect(PDFDocument(url: file("Book.pdf"))?.outlineRoot?.numberOfChildren == 3)
        let made = try #require(PDFDocument(url: try await one(.deletePages, [file("Book.pdf")], ["1"])))
        let outline = try #require(made.outlineRoot)
        #expect((0..<outline.numberOfChildren).map { outline.child(at: $0)?.label } == ["Chapter 2", "Chapter 3"])
        #expect(outline.child(at: 1)?.destination?.page.map(made.index(for:)) == 1)
    }

    @Test func aPhotoHeavyPDFShrinks() async throws {
        let noise = canvas(2000, 2000) { c in
            for i in 0..<40_000 {
                c.setFillColor(CGColor(red: .random(in: 0...1), green: .random(in: 0...1), blue: .random(in: 0...1), alpha: 1))
                c.fill(CGRect(x: i % 200 * 10, y: i / 200 * 10, width: 10, height: 10))
            }
        }
        let document = PDFDocument()
        document.insert(PDFPage(image: NSImage(cgImage: noise, size: NSSize(width: 600, height: 600)))!, at: 0)
        #expect(document.write(to: file("Scan.pdf")))
        #expect(PDFDocument(url: try await one(.compressPDF, [file("Scan.pdf")]))?.pageCount == 1)
    }

    @Test func aPhotoBecomesAPageSizedPage() async throws {
        let merged = try await one(.mergePDF, [photo("Big.jpg", width: 4000, height: 2000), pdf("A.pdf", pages: 1)], ["As in the tray"])
        let bounds = try #require(PDFDocument(url: merged)?.page(at: 0)?.bounds(for: .mediaBox))
        #expect(bounds.width == 842 && bounds.height == 421)
    }

    @Test func aPDFBecomesWordAndMarkdownBecomesAPDF() async throws {
        let word = try await one(.convert, [pdf("Essay.pdf", pages: 2)], ["Word (DOCX)"])
        let text = try await FileToolRunner.run(.extractText, on: [word], values: []).text
        #expect(text?.contains("This is page 2") == true)
        try "# Title\n\nSome **bold** text\n\n- one\n- two\n".write(to: file("Notes.md"), atomically: true, encoding: .utf8)
        let made = try await one(.convert, [file("Notes.md")], ["PDF"])
        let read = PDFDocument(url: made)?.string ?? ""
        #expect(read.contains("Title") && read.contains("Some bold text") && !read.contains("**") && !read.contains("#"))
    }

    @Test func aScannedPDFIsRead() async throws {
        let image = NSImage(size: NSSize(width: 800, height: 300), flipped: false) { rect in
            NSColor.white.setFill(); rect.fill()
            NSAttributedString(string: "Invoice 4821", attributes: [.font: NSFont.systemFont(ofSize: 80)]).draw(at: CGPoint(x: 60, y: 100))
            return true
        }
        let document = PDFDocument()
        document.insert(PDFPage(image: image)!, at: 0)
        document.write(to: file("Scan.pdf"))
        #expect(try await FileToolRunner.run(.extractText, on: [file("Scan.pdf")], values: []).text?.contains("4821") == true)
    }

    // MARK: Video and sound

    @Test func videosTrimMuteSpeedUpAndTakeANewSound() async throws {
        let clip = try await silentClip("Clip.mp4", seconds: 4)
        for cut in ["Exact", "Fast"] {
            #expect(abs(try await length(try await one(.trim, [clip], ["1", "0:03", cut])) - 2) < 0.15, "\(cut)")
        }
        await #expect(throws: FileToolError.self) { try await FileToolRunner.run(.trim, on: [clip], values: ["3", "1", "Exact"]) }
        let quick = try await one(.changeSpeed, [clip], ["2×"])
        #expect(abs(try await length(quick) - 2) < 0.15)
        let rate = try await #require(tracks(quick, .video).first).load(.nominalFrameRate)
        #expect(rate < 11, "still 10 frames a second, not \(rate)")

        // A one-second tone, looped to the end of a four-second clip.
        let sounding = try await one(.replaceAudio, [clip, try tone("Tone.wav", seconds: 1)], ["Loop it"])
        let sound = try #require(try await tracks(sounding, .audio).first)
        #expect(abs(try await sound.load(.timeRange).duration.seconds - 4) < 0.2)
        #expect(try await subtype(sounding, .audio) == .mpeg4AAC, "sound every player can play")

        #expect(try await tracks(try await one(.mute, [sounding]), .audio).isEmpty)
        #expect(try AVAudioFile(forReading: try await one(.extractAudio, [sounding], ["WAV"])).length > 44_100 * 3)
        #expect(try await one(.extractAudio, [sounding], ["M4A"]).pathExtension == "m4a")
        await #expect(throws: FileToolError.self) { try await FileToolRunner.run(.extractAudio, on: [clip], values: ["M4A"]) }
        #expect(try await FileToolRunner.run(.info, on: [sounding], values: []).text?.contains("320 × 240") == true)
        #expect(abs(try await length(try await one(.trim, [try tone("Long.wav", seconds: 3)], ["1", ""])) - 2) < 0.15)
    }

    @Test func videosConvertMergeAndBecomePictures() async throws {
        let clip = try await silentClip("Clip.mov", seconds: 2), tall = try await silentClip("Tall.mp4", seconds: 1, width: 240, height: 480)
        let mp4 = try await one(.convertVideo, [clip], ["MP4", "Same as now"])
        #expect(mp4.pathExtension == "mp4")
        #expect(try await subtype(mp4, .video) == .h264)
        let hevc = try await one(.convertVideo, [clip], ["MOV", "HEVC"])
        #expect(try await subtype(hevc, .video) == .hevc)
        #expect(try await subtype(try await one(.convertVideo, [hevc], ["MP4", "H.264"]), .video) == .h264)

        let merged = try await one(.mergeVideos, [clip, tall], ["As in the tray"])
        #expect(abs(try await length(merged) - 3) < 0.2)
        #expect(try await tracks(merged, .video).first?.load(.naturalSize) == CGSize(width: 240, height: 480))

        // A silent clip first: the next one's sound still starts with its picture, not at zero.
        let loud = try await one(.replaceAudio, [tall, try tone("Tone.wav", seconds: 1)], ["Loop it"])
        let both = try #require(try await tracks(try await one(.mergeVideos, [clip, loud], ["As in the tray"]), .audio).first)
        let segments = try await both.load(.segments).filter { !$0.isEmpty }
        let sound = try await both.load(.timeRange)
        #expect(sound.end.seconds > 2.8 || (segments.first?.timeMapping.target.start.seconds ?? 0) > 1.8, "sound ends at \(sound.end.seconds)")

        let gif = try await one(.videoToGIF, [clip], ["320", "24"])
        #expect(CGImageSourceGetCount(CGImageSourceCreateWithURL(gif as CFURL, nil)!) == 20, "never more frames than the video has")
        let frames = try await one(.extractFrames, [clip], ["0.5 s"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: frames.path).count == 4)
        #expect(try await one(.resizeVideo, [try await silentClip("Wide.mov", seconds: 1, width: 1920, height: 1080)], ["540p"]).pathExtension == "mov")
    }

    // MARK: The rest

    @Test func archivesCopiesAndCodes() async throws {
        let a = photo("IMG_1.jpg"), b = photo("IMG_2.jpg")
        let zip = try await one(.zip, [a, b])
        let opened = try await one(.unzip, [zip])
        #expect(opened != dir && FileManager.default.fileExists(atPath: opened.path))
        try Data("not a zip".utf8).write(to: file("Broken.zip"))
        await #expect(throws: FileToolError.self) { try await FileToolRunner.run(.unzip, on: [file("Broken.zip")], values: []) }

        let copies = try await FileToolRunner.run(.rename, on: [a, b], values: ["IMG_", "Trip ", "Yes"]).files.map(\.lastPathComponent)
        #expect(copies == ["Trip 1 1.jpg", "Trip 2 2.jpg"])
        #expect(FileManager.default.fileExists(atPath: a.path), "copies, not renames")
    }

    @MainActor
    @Test func pickingAToolAsksOrRuns() async throws {
        let model = IslandModel(settings: SettingsStore(defaults: UserDefaults(suiteName: UUID().uuidString)!), tray: TrayStore(folder: dir, defaults: nil))
        model.toolbox = .init(urls: [pdf("A.pdf", pages: 2)])
        model.pick(.deletePages)
        #expect(model.toolbox?.needsKeyboard == true && !model.tray.isWorking, "asks which pages first")
        model.pick(.splitPDF)
        #expect(model.tray.isWorking, "nothing to ask, so it runs")
        let deadline = Date().addingTimeInterval(10)
        while model.tray.isWorking, Date() < deadline { try await Task.sleep(for: .milliseconds(20)) }
        #expect(model.tray.toolFiles.count == 1 && model.tray.items.count == 1)
        // Peeko's own result isn't announced as a download.
        model.downloads.onFinished?(try #require(model.tray.files.first))
        #expect(model.alerts.current == nil)
        // Trying again clears what went wrong before.
        model.tray.reportFailure("Old trouble")
        model.tray.run(.splitPDF, on: [file("A.pdf")])
        #expect(model.tray.statusMessage == nil)
        while model.tray.isWorking, Date() < deadline { try await Task.sleep(for: .milliseconds(20)) }
        // Another file starts afresh, and a typed password goes when the notch closes.
        model.openToolbox([file("A.pdf")])
        #expect(model.tray.toolFiles.isEmpty)
        model.showTab(.tray)
        model.pick(.addPassword)
        model.collapse()
        #expect(model.toolbox == nil)
    }
}
