import Accelerate
import Foundation
import Observation

/// Turns a short run of audio into how loud each frequency band is, for the music bars.
public enum FFTProcessor {
    /// One range per music bar, spaced evenly on a log scale like hearing: sub-bass (kick),
    /// bass, low mids, mids (voice), presence and air (hi-hats).
    public static let barBands: [ClosedRange<Double>] = [
        40...100,
        100...250,
        250...700,
        700...2000,
        2000...5000,
        5000...14000,
    ]

    /// Music has much less energy in the highs, so higher bands are lifted to move as much.
    public static let barTilt: [Double] = [0, 1, 3, 6, 10, 14]

    /// The Visualizer page's 32 bands from 40 Hz to 16 kHz, evenly spaced in mels (how pitch is
    /// heard), so even the lowest band is a few FFT bins wide and never sits dead.
    public static let wideBands: [ClosedRange<Double>] = {
        func mel(_ f: Double) -> Double { 2595 * log10(1 + f / 700) }
        func hz(_ m: Double) -> Double { 700 * (pow(10, m / 2595) - 1) }
        let low = mel(40), high = mel(16000)
        return (0..<32).map { i in
            hz(low + (high - low) * Double(i) / 32)...hz(low + (high - low) * Double(i + 1) / 32)
        }
    }()
    /// The same lift as the bars, spread smoothly across the 32 bands.
    public static let wideTilt: [Double] = (0..<32).map { 14 * pow(Double($0) / 31, 1.6) }

    /// Quieter than this shows as an empty bar.
    static let floorDecibels = -70.0
    /// Loudness from the floor to full scale, in decibels.
    static let rangeDecibels = 60.0

    /// Each band's level from 0 (silent) to 1 (very loud), on a decibel scale. Uses the largest
    /// power of two of `samples` that fits.
    public static func computeBands(
        samples: [Float],
        sampleRate: Double = 48000,
        bandRanges: [ClosedRange<Double>] = barBands,
        tilt: [Double] = barTilt
    ) -> [Double] {
        guard samples.count >= 16, sampleRate > 0, let meter = SpectrumMeter(size: samples.count) else {
            return Array(repeating: 0, count: bandRanges.count)
        }
        return meter.bands(samples, sampleRate: sampleRate, bandRanges: bandRanges, tilt: tilt)
    }
}

/// The FFT set-up, window and buffers for one window size, made once and reused, so measuring 30
/// times a second allocates nothing. Use it from one thread at a time.
final class SpectrumMeter {
    let size: Int
    private let log2n: vDSP_Length
    private let setup: FFTSetup
    private var window: [Float]
    private var windowed: [Float]
    private var real: [Float]
    private var imag: [Float]
    private var magnitudes: [Float]

    /// The largest power of two up to `size`; nil below 16 samples.
    init?(size: Int) {
        guard size >= 16 else { return nil }
        log2n = vDSP_Length(log2(Double(size)).rounded(.down))
        self.size = 1 << log2n
        guard let setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else { return nil }
        self.setup = setup
        window = [Float](repeating: 0, count: self.size)
        vDSP_hann_window(&window, vDSP_Length(self.size), Int32(vDSP_HANN_NORM))
        windowed = [Float](repeating: 0, count: self.size)
        real = [Float](repeating: 0, count: self.size / 2)
        imag = [Float](repeating: 0, count: self.size / 2)
        magnitudes = [Float](repeating: 0, count: self.size / 2)
    }

    deinit { vDSP_destroy_fftsetup(setup) }

    /// Measures the last `size` samples.
    func bands(
        _ samples: [Float],
        sampleRate: Double,
        bandRanges: [ClosedRange<Double>] = FFTProcessor.barBands,
        tilt: [Double] = FFTProcessor.barTilt
    ) -> [Double] {
        guard analyze(samples) else { return Array(repeating: 0, count: bandRanges.count) }
        return levels(sampleRate: sampleRate, bandRanges: bandRanges, tilt: tilt)
    }

    /// Runs the FFT on the last `size` samples; read the result with `levels` and `chroma`.
    @discardableResult
    func analyze(_ samples: [Float]) -> Bool {
        guard samples.count >= size else { return false }
        let n = size
        let halfN = n / 2
        samples.withUnsafeBufferPointer { buffer in
            vDSP_vmul(buffer.baseAddress! + (samples.count - n), 1, window, 1, &windowed, 1, vDSP_Length(n))
        }
        real.withUnsafeMutableBufferPointer { realPointer in
            imag.withUnsafeMutableBufferPointer { imagPointer in
                var split = DSPSplitComplex(realp: realPointer.baseAddress!, imagp: imagPointer.baseAddress!)
                windowed.withUnsafeBytes { raw in
                    vDSP_ctoz(raw.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, vDSP_Length(halfN))
                }
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvmags(&split, 1, &magnitudes, 1, vDSP_Length(halfN))
            }
        }
        return true
    }

    /// Each band's level from the last `analyze`, 0 to 1.
    func levels(sampleRate: Double, bandRanges: [ClosedRange<Double>], tilt: [Double]) -> [Double] {
        guard sampleRate > 0 else { return Array(repeating: 0, count: bandRanges.count) }
        let n = size
        let halfN = n / 2
        // The real FFT comes back doubled and summed over n samples: this makes a full-scale
        // sine about 0 dB.
        let scale = 1 / Double(n)
        let binWidth = sampleRate / Double(n)
        return bandRanges.enumerated().map { index, range in
            let first = max(1, Int((range.lowerBound / binWidth).rounded(.up)))
            let last = min(halfN - 1, Int((range.upperBound / binWidth).rounded(.down)))
            guard first <= last else { return 0 }
            // The loudest bin, so a band of many bins isn't drowned by its quiet ones.
            let peak = magnitudes[first...last].max() ?? 0
            let amplitude = Double(peak).squareRoot() * scale
            let decibels = 20 * log10(max(amplitude, 1e-9)) + (tilt.indices.contains(index) ? tilt[index] : 0)
            return min(max((decibels - FFTProcessor.floorDecibels) / FFTProcessor.rangeDecibels, 0), 1)
        }
    }

    /// How much of each of the twelve notes (C to B) the last `analyze` heard, from about C2 to
    /// C7, for guessing the key.
    func chroma(sampleRate: Double) -> [Double] {
        var chroma = [Double](repeating: 0, count: 12)
        let binWidth = sampleRate / Double(size)
        guard binWidth > 0 else { return chroma }
        let first = max(1, Int(65 / binWidth)), last = min(size / 2 - 1, Int(2100 / binWidth))
        guard first <= last else { return chroma }
        for bin in first...last {
            let note = Int((69 + 12 * log2(Double(bin) * binWidth / 440)).rounded())
            chroma[((note % 12) + 12) % 12] += Double(magnitudes[bin]).squareRoot()
        }
        return chroma
    }
}

/// The music bars' levels, smoothed so they rise quickly and fall gently, like a real meter.
@MainActor
@Observable
public final class AudioSpectrumAnalyzer {
    public private(set) var bands: [Double]
    /// True while real levels are coming in. A tap that only hears silence (macOS access was
    /// refused, or a quiet passage) turns it off after a moment, so the bars go back to their
    /// own motion instead of lying flat.
    public private(set) var isCapturing = false
    @ObservationIgnored private var silentSince: Date?
    /// The levels at full rate; `bands` is what's shown of them.
    @ObservationIgnored private var smoothed: [Double]
    /// Shows every so many updates. Small bars glide between levels by themselves, so half the
    /// updates look the same and cost half as much.
    @ObservationIgnored private let publishEvery: Int
    @ObservationIgnored private var updates = 0
    /// Each band's recent loudest level. Bars show the top of the range below it, so a loud,
    /// heavily mastered song still pumps with the beat instead of sitting at the top.
    @ObservationIgnored private var ceilings: [Double]

    /// How much of the range under the recent peak the bars span (about 18 dB).
    static let window = 0.3
    /// How fast the peak falls back per update (about 30 a second, so about 3.6 dB a second):
    /// slow enough to hold between beats, quick enough that quiet parts fill the bars again.
    static let ceilingFall = 0.002

    /// How long silence lasts before the bars stop following the sound.
    static let silenceTimeout: TimeInterval = 2

    public init(barCount: Int = FFTProcessor.barBands.count, publishEvery: Int = 1) {
        self.publishEvery = publishEvery
        smoothed = Array(repeating: 0, count: barCount)
        bands = Array(repeating: 0, count: barCount)
        ceilings = Array(repeating: Self.window, count: barCount)
    }

    public func update(levels: [Double], now: Date = Date()) {
        if levels.allSatisfy({ $0 < 0.02 }) {
            let since = silentSince ?? now
            silentSince = since
            if now.timeIntervalSince(since) >= Self.silenceTimeout {
                if isCapturing { reset() }
                return
            }
        } else {
            silentSince = nil
            if !isCapturing { isCapturing = true }
        }
        for index in 0..<min(smoothed.count, levels.count) {
            ceilings[index] = max(levels[index], ceilings[index] - Self.ceilingFall, Self.window)
            let shown = min(max((levels[index] - ceilings[index] + Self.window) / Self.window, 0), 1)
            let rising = shown > smoothed[index]
            let weight = rising ? 0.7 : 0.35
            smoothed[index] += (shown - smoothed[index]) * weight
        }
        updates &+= 1
        if updates % publishEvery == 0 { bands = smoothed }
    }

    public func reset() {
        smoothed = Array(repeating: 0, count: bands.count)
        bands = smoothed
        ceilings = Array(repeating: Self.window, count: bands.count)
        isCapturing = false
        silentSince = nil
    }
}
