import AppKit
import AVFoundation
import Foundation
import ImageIO
import Testing
@testable import NotchKit

@Suite("Convert anything")
struct ConvertAnythingTests {
    private func folder() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("convert-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test func eachKindOffersItsOwnFormats() {
        func formats(_ name: String) -> [FileExportFormat] {
            FileConverter.availableExportFormats(for: URL(fileURLWithPath: "/tmp/\(name)"), writable: FileExportFormat.allCases)
        }
        #expect(formats("song.mp3") == [.m4a, .wav, .aiff])
        #expect(formats("take.aif") == [.m4a, .wav], "AIF is AIFF already")
        #expect(formats("clip.mov") == [.m4a, .mp4], "a video's sound on its own, or the other container")
        #expect(formats("notes.docx") == [.rtf, .html, .txt, .odt])
        #expect(formats("page.htm") == [.docx, .rtf, .txt, .odt])
        #expect(formats("archive.zip").isEmpty)
    }

    @Test func soundConvertsBothWaysAndKeepsItsLength() throws {
        let dir = try folder()
        let wav = dir.appendingPathComponent("tone.wav")
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
        do {
            let file = try AVAudioFile(forWriting: wav, settings: format.settings)
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44_100)!
            buffer.frameLength = 44_100
            for i in 0..<44_100 { buffer.floatChannelData![0][i] = Float(sin(2 * .pi * 440 * Double(i) / 44_100)) * 0.5 }
            try file.write(from: buffer)
        }
        let m4a = try FileConverter.convert(at: wav, to: .m4a, destinationFolder: dir)
        #expect(m4a.pathExtension == "m4a")
        let back = try FileConverter.convert(at: m4a, to: .aiff, destinationFolder: dir)
        let seconds = Double(try AVAudioFile(forReading: back).length) / 44_100
        #expect(abs(seconds - 1) < 0.1, "one second in, about one second out")
        #expect(FileManager.default.fileExists(atPath: wav.path), "the original stays")
    }

    @MainActor
    @Test func documentsChangeFormatAndKeepTheirWords() throws {
        let dir = try folder()
        let rtf = dir.appendingPathComponent("Letter.rtf")
        let text = NSAttributedString(string: "Dear Sam, the notch now plays music.", attributes: [.font: NSFont.boldSystemFont(ofSize: 14)])
        try text.data(from: NSRange(location: 0, length: text.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
            .write(to: rtf)
        let docx = try FileConverter.convert(at: rtf, to: .docx, destinationFolder: dir)
        let txt = try FileConverter.convert(at: docx, to: .txt, destinationFolder: dir)
        #expect(try String(contentsOf: txt, encoding: .utf8).contains("the notch now plays music"))
        let again = try FileConverter.convert(at: rtf, to: .docx, destinationFolder: dir)
        #expect(again.lastPathComponent == "Letter 2.docx", "never writes over an earlier copy")
    }

    @Test func aPhotoStaysTheRightWayUp() throws {
        let dir = try folder()
        let jpeg = dir.appendingPathComponent("Portrait.jpg")
        let context = CGContext(data: nil, width: 8, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 8, height: 4))
        let destination = CGImageDestinationCreateWithURL(jpeg as CFURL, "public.jpeg" as CFString, 1, nil)!
        // Taken with the phone on its side: "turn this 90° to view it".
        CGImageDestinationAddImage(destination, context.makeImage()!, [kCGImagePropertyOrientation: 6] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))

        let png = try FileConverter.convert(at: jpeg, to: .png, destinationFolder: dir)
        let properties = CGImageSourceCopyPropertiesAtIndex(CGImageSourceCreateWithURL(png as CFURL, nil)!, 0, nil) as? [CFString: Any]
        #expect(properties?[kCGImagePropertyOrientation] as? Int == 6)
    }

    @Test func aVideoChangesContainerWithoutReencoding() async throws {
        let dir = try folder()
        let mp4 = dir.appendingPathComponent("Clip.mp4")
        let writer = try AVAssetWriter(outputURL: mp4, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64,
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<10 {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, 64, 64, kCVPixelFormatType_32BGRA, nil, &buffer)
            adaptor.append(buffer!, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 10))
        }
        input.markAsFinished()
        await writer.finishWriting()
        #expect(writer.status == .completed)

        let mov = try FileConverter.convert(at: mp4, to: .mov, destinationFolder: dir)
        #expect(mov.pathExtension == "mov")
        let tracks = try await AVURLAsset(url: mov).loadTracks(withMediaType: .video)
        #expect(tracks.count == 1)
    }
}
