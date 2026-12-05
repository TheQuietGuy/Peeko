import Foundation
import NaturalLanguage

/// Lyrics in Korean, Chinese or Japanese kana, spelled in Latin letters so you can sing along.
public enum Romanization {
    /// Nil when the text needs none, or can't be done well: Japanese mixing kana and kanji reads
    /// the kanji as Chinese, so it's left as it is.
    /// Every line of a song at once: in a Japanese song (any kana), lines of kanji alone are
    /// left too, since they'd get Chinese readings.
    public static func lines(_ lines: [String]) -> [String?] {
        let japanese = lines.contains { $0.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) } }
        return lines.map { line in
            if japanese, !line.unicodeScalars.contains(where: { (0x3040...0x30FF).contains($0.value) }),
               line.unicodeScalars.contains(where: { (0x4E00...0x9FFF).contains($0.value) || (0x3400...0x4DBF).contains($0.value) }) {
                return nil
            }
            return latin(line)
        }
    }

    public static func latin(_ text: String) -> String? {
        var hangul = false, han = false, kana = false
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0xAC00...0xD7AF, 0x1100...0x11FF, 0x3130...0x318F: hangul = true
            case 0x4E00...0x9FFF, 0x3400...0x4DBF: han = true
            case 0x3040...0x30FF: kana = true
            default: break
            }
        }
        guard hangul || han || kana, !(han && kana) else { return nil }
        let latin = NSMutableString(string: text)
        CFStringTransform(latin, nil, kCFStringTransformToLatin, false)
        // Tone marks and accents make lines harder to sing at a glance.
        CFStringTransform(latin, nil, kCFStringTransformStripCombiningMarks, false)
        let result = (latin as String).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return result == text ? nil : result
    }
}


/// Which language a song's lyrics are in, so they're only offered for translation when it isn't
/// the language you read.
public enum LyricsLanguage {
    /// A BCP-47 code such as "ko" or "es"; nil when it can't tell.
    public static func detect(_ lyrics: SyncedLyrics) -> String? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(lyrics.lines.map(\.text).joined(separator: "\n"))
        guard let (language, confidence) = recognizer.languageHypotheses(withMaximum: 1).first, confidence > 0.6 else { return nil }
        return language.rawValue
    }

    /// Whether lyrics in `code` need translating for someone reading `reader` (e.g. "en-GB").
    public static func needsTranslation(_ code: String, for reader: String = Locale.preferredLanguages.first ?? "en") -> Bool {
        Locale.Language(identifier: code).languageCode != Locale.Language(identifier: reader).languageCode
    }
}
