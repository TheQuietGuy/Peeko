import Foundation
import NaturalLanguage

/// Lyrics in Korean, Chinese, Japanese kana or Arabic, spelled in Latin letters so you can sing along.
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
        if text.unicodeScalars.contains(where: { ArabicLatin.isArabicLetter($0) }) { return ArabicLatin.sing(text) }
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


/// Arabic in Latin letters, the way people text it ("habibi ya nour"). The system's transform
/// gives only consonants ("hbyby"), since written Arabic leaves out short vowels, so this uses
/// the vowel marks when a word has them and otherwise guesses an "a" where a word can't be said
/// without one. shortcut: guessed vowels are often not the sung ones ("qalbi" is right,
/// "bahbak" for "bahebbak" isn't); a real fix needs a diacritiser.
enum ArabicLatin {
    static func isArabicLetter(_ scalar: Unicode.Scalar) -> Bool {
        (0x0621...0x064A).contains(scalar.value) || (0x0671...0x06D3).contains(scalar.value)
    }

    private static let consonants: [Character: String] = [
        "ء": "'", "ب": "b", "ت": "t", "ث": "th", "ج": "j", "ح": "h", "خ": "kh", "د": "d", "ذ": "dh",
        "ر": "r", "ز": "z", "س": "s", "ش": "sh", "ص": "s", "ض": "d", "ط": "t", "ظ": "z", "ع": "'",
        "غ": "gh", "ف": "f", "ق": "q", "ك": "k", "ل": "l", "م": "m", "ن": "n", "ه": "h",
        // Persian and Urdu letters, so those songs come out too.
        "پ": "p", "چ": "ch", "ژ": "zh", "گ": "g", "ک": "k",
    ]
    private static let vowels: [Character: String] = ["ا": "a", "أ": "a", "إ": "i", "آ": "aa", "ى": "a", "ة": "a", "ؤ": "u", "ئ": "i"]
    private static let marks: [Character: String] = ["\u{064E}": "a", "\u{0650}": "i", "\u{064F}": "u", "\u{064B}": "an", "\u{064D}": "in", "\u{064C}": "un", "\u{0652}": ""]
    private static let punctuation: [Character: String] = ["،": ",", "؟": "?", "؛": ";"]

    static func sing(_ text: String) -> String? {
        let words = text.split(separator: " ", omittingEmptySubsequences: true).map { word(String($0)) }
        let result = words.joined(separator: " ")
        return result == text ? nil : result
    }

    /// One word as pieces of sound, each a consonant or a vowel.
    private static func word(_ text: String) -> String {
        // By scalar: as Characters, a letter and its vowel mark are one.
        var letters = text.unicodeScalars.map(Character.init)
        let marked = letters.contains { marks[$0] != nil || $0 == "\u{0651}" }
        var prefix = ""
        if letters.count > 3, letters[0] == "ا", letters[1] == "ل" {
            prefix = "al-"
            letters.removeFirst(2)
        }
        var pieces: [(text: String, vowel: Bool)] = []
        for (index, letter) in letters.enumerated() {
            let next = index + 1 < letters.count ? letters[index + 1] : nil
            if let sound = marks[letter] {
                if !sound.isEmpty { pieces.append((sound, true)) }
            } else if letter == "\u{0651}", let last = pieces.last, !last.vowel {
                pieces.append(last)  // shadda doubles the consonant
            } else if letter == "و" || letter == "ي" || letter == "ی" {
                // A consonant at the start or before a vowel letter, a long vowel otherwise.
                let consonant = pieces.isEmpty || next.map { vowels[$0] != nil } == true
                pieces.append(consonant ? (letter == "و" ? "w" : "y", false) : (letter == "و" ? "ou" : "i", true))
            } else if let sound = vowels[letter] {
                pieces.append((sound, true))
            } else if let sound = consonants[letter] {
                pieces.append((sound, false))
            } else {
                pieces.append((punctuation[letter] ?? String(letter), true))
            }
        }
        if !marked {
            // Every word starts with a consonant and a vowel, and can't end on two consonants.
            if pieces.count >= 2, !pieces[0].vowel, !pieces[1].vowel { pieces.insert(("a", true), at: 1) }
            let n = pieces.count
            if n >= 3, !pieces[n - 1].vowel, !pieces[n - 2].vowel { pieces.insert(("a", true), at: n - 1) }
        }
        return prefix + pieces.map(\.text).joined()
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
