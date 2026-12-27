import Foundation

/// Something Ask can do with what you typed. The first one runs on Return.
public enum AskOffer: Equatable, Sendable {
    /// A sum or a conversion, worked out: what was asked and the answer to copy.
    case result(question: String, answer: String)
    case timer(seconds: TimeInterval)
    case focus
    case todo(String)
    case note(String)
    case tool(LauncherItem)
    case app(AskApp)
    case clip(ClipboardHistory.Entry)
    case file(URL)
    case grabText
    /// Ask Apple's on-device model.
    case question(String)
}

/// Reads plain words. Everything here is worked out on the spot, without the language model.
public enum AskEngine {
    public static let limit = 5

    public static func offers(for query: String, tools: [LauncherItem] = [], apps: [AskApp] = [],
                              clips: [ClipboardHistory.Entry] = [], files: [URL] = []) -> [AskOffer] {
        let text = String(query.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
        guard !text.isEmpty else { return [] }
        let lower = text.lowercased()
        var offers: [AskOffer] = []

        if let answer = calculate(text) ?? convert(text) { offers.append(.result(question: text, answer: answer)) }
        if let seconds = timer(lower) { offers.append(.timer(seconds: seconds)) }
        if lower == "focus" || lower == "pomodoro" { offers.append(.focus) }
        if let rest = after(["todo ", "to-do ", "to do ", "remind me to ", "task "], in: text) { offers.append(.todo(rest)) }
        if let rest = after(["note ", "write down "], in: text) { offers.append(.note(rest)) }
        if ["grab text", "copy text", "ocr", "read text"].contains(where: { $0.hasPrefix(lower) && lower.count >= 3 }) { offers.append(.grabText) }

        let question = AskOffer.question(text)
        if looksLikeQuestion(lower) { offers.append(question) }

        let name = after(["open ", "launch ", "start ", "show "], in: text)?.lowercased() ?? lower
        offers += best(tools, name) { [$0.title, $0.shortTitle] }.prefix(2).map(AskOffer.tool)
        offers += best(apps, name) { [$0.name] }.prefix(2).map(AskOffer.app)
        if text.count >= 3 {
            offers += files.filter { $0.lastPathComponent.localizedCaseInsensitiveContains(text) }.prefix(2).map(AskOffer.file)
            offers += clips.filter { $0.text.localizedCaseInsensitiveContains(text) }.prefix(2).map(AskOffer.clip)
            if !offers.contains(question) {
                // Always there to click, so it's never pushed off the end of the list.
                offers = Array(offers.prefix(limit - 1)) + [question]
            }
        }
        return Array(offers.prefix(limit))
    }

    /// Names with a word starting the way you typed, whole-name matches first.
    private static func best<T>(_ items: [T], _ typed: String, names: (T) -> [String]) -> [T] {
        let matches = items.compactMap { item -> (T, Int)? in
            let ranks = names(item).map { name -> Int in
                let name = name.lowercased()
                if name == typed { return 0 }
                if name.hasPrefix(typed) { return 1 }
                return typed.count >= 2 && name.split(separator: " ").contains { $0.hasPrefix(typed) } ? 2 : 9
            }
            return ranks.min().flatMap { $0 < 9 ? (item, $0) : nil }
        }
        return (0...2).flatMap { rank in matches.filter { $0.1 == rank }.map(\.0) }
    }

    private static func after(_ starts: [String], in text: String) -> String? {
        for start in starts where text.lowercased().hasPrefix(start) {
            let rest = text.dropFirst(start.count).trimmingCharacters(in: .whitespaces)
            return rest.isEmpty ? nil : rest
        }
        return nil
    }

    static func looksLikeQuestion(_ lower: String) -> Bool {
        guard lower.contains(" ") else { return false }
        let first = lower.prefix { $0 != " " && $0 != "'" && $0 != "’" }
        return lower.hasSuffix("?") || ["what", "how", "why", "who", "when", "where", "which", "is", "are", "can", "does", "do",
                                       "should", "explain", "write", "translate", "suggest"].contains(String(first))
    }

    // MARK: Timer

    /// "timer 10", "10 min", "timer 1h 30m", "25 minute timer". A bare number needs the word timer.
    static func timer(_ lower: String) -> TimeInterval? {
        let saysTimer = lower.contains("timer")
        var seconds = 0.0, found = false
        for word in lower.matches(of: /(\d+(?:\.\d+)?)\s*([a-z]*)/) {
            guard let value = Double(word.1) else { return nil }
            switch String(word.2) {
            case "h", "hr", "hrs", "hour", "hours": seconds += value * 3600
            case "m", "min", "mins", "minute", "minutes": seconds += value * 60
            case "s", "sec", "secs", "second", "seconds": seconds += value
            case "" where saysTimer, "timer" where saysTimer: seconds += value * 60
            default: return nil
            }
            found = true
        }
        // Only times, "timer" and small words: "10 min walk to the station" isn't one.
        let rest = lower.replacing(/(\d+(?:\.\d+)?)\s*([a-z]*)/, with: "").split(whereSeparator: { " ,".contains($0) })
        guard found, rest.allSatisfy({ ["timer", "set", "start", "a", "an", "for", "and", "of"].contains($0) }),
              seconds >= 1, seconds <= 24 * 3600 else { return nil }
        return seconds
    }

    // MARK: Sums

    /// "12*(3+4)", "20% of 80", "2^10", "5 x 3". Nil unless it's a whole sum.
    static func calculate(_ text: String) -> String? {
        let sum = text.lowercased().replacingOccurrences(of: ",", with: "").replacingOccurrences(of: "of", with: "*")
            .replacingOccurrences(of: "×", with: "*").replacingOccurrences(of: "x", with: "*")
            .replacingOccurrences(of: "÷", with: "/").replacingOccurrences(of: "−", with: "-")
            .replacingOccurrences(of: "=", with: "").filter { !$0.isWhitespace }
        // "-5" and "2026" aren't sums; neither is a date or a phone number like 020-7946.
        guard sum.dropFirst().contains(where: { "+-*/^%".contains($0) }), sum.allSatisfy({ "0123456789.+-*/^%()".contains($0) }),
              text.wholeMatch(of: /\s*\d+([-\/])\d+(\1\d+)+\s*/) == nil else { return nil }
        var reader = SumReader(Array(sum))
        guard let value = reader.sum(), reader.isDone, value.isFinite else { return nil }
        return format(value)
    }

    private struct SumReader {
        let characters: [Character]
        var index = 0
        init(_ characters: [Character]) { self.characters = characters }
        var isDone: Bool { index == characters.count }

        private mutating func take(_ options: String) -> Character? {
            guard index < characters.count, options.contains(characters[index]) else { return nil }
            defer { index += 1 }
            return characters[index]
        }

        mutating func sum() -> Double? {
            guard var value = product() else { return nil }
            while let sign = take("+-") {
                guard let next = product() else { return nil }
                value = sign == "+" ? value + next : value - next
            }
            return value
        }

        private mutating func product() -> Double? {
            guard var value = signed() else { return nil }
            while let sign = take("*/") {
                guard let next = signed() else { return nil }
                value = sign == "*" ? value * next : value / next
            }
            return value
        }

        private mutating func signed() -> Double? {
            if take("-") != nil { return signed().map { -$0 } }
            return power()
        }

        /// 2^3^2 is 2^(3^2), and -2^2 is -4.
        private mutating func power() -> Double? {
            guard var value = atom() else { return nil }
            while take("%") != nil { value /= 100 }
            guard take("^") != nil else { return value }
            return signed().map { pow(value, $0) }
        }

        private mutating func atom() -> Double? {
            if take("(") != nil {
                guard let value = sum(), take(")") != nil else { return nil }
                return value
            }
            var digits = ""
            while let digit = take("0123456789.") { digits.append(digit) }
            return Double(digits)
        }
    }

    static func format(_ value: Double) -> String {
        value.formatted(.number.precision(.significantDigits(1...10)).grouping(.automatic))
    }

    // MARK: Units

    /// "10 km in miles", "70f to c", "3 gb to mb".
    static func convert(_ text: String) -> String? {
        guard let match = text.lowercased().wholeMatch(of: /\s*(-?[\d.,]+)\s*°?\s*([a-z]+)\s+(?:to|in|into|as)\s+°?\s*([a-z]+)\s*/),
              let value = Double(match.1.replacingOccurrences(of: ",", with: "")),
              let from = units[String(match.2)], let to = units[String(match.3)], type(of: from) == type(of: to) else { return nil }
        let converted = to.converter.value(fromBaseUnitValue: from.converter.baseUnitValue(fromValue: value))
        return converted.formatted(.number.precision(.significantDigits(1...6))) + " " + to.symbol
    }

    private static let units: [String: Dimension] = {
        let names: [(String, Dimension)] = [
            ("mm millimetre millimeter", UnitLength.millimeters), ("cm centimetre centimeter", UnitLength.centimeters),
            ("m metre meter", UnitLength.meters), ("km kilometre kilometer", UnitLength.kilometers), ("inch inches", UnitLength.inches),
            ("ft foot feet", UnitLength.feet), ("yd yard", UnitLength.yards), ("mi mile", UnitLength.miles),
            ("g gram", UnitMass.grams), ("kg kilo kilogram", UnitMass.kilograms), ("oz ounce", UnitMass.ounces),
            ("lb pound", UnitMass.pounds), ("st stone", UnitMass.stones),
            ("c celsius", UnitTemperature.celsius), ("f fahrenheit", UnitTemperature.fahrenheit), ("k kelvin", UnitTemperature.kelvin),
            ("ml millilitre milliliter", UnitVolume.milliliters), ("l litre liter", UnitVolume.liters), ("cup", UnitVolume.cups),
            ("pint", UnitVolume.imperialPints), ("gallon", UnitVolume.imperialGallons),
            ("kph kmh", UnitSpeed.kilometersPerHour), ("mph", UnitSpeed.milesPerHour), ("knot", UnitSpeed.knots),
            ("kb kilobyte", UnitInformationStorage.kilobytes), ("mb megabyte", UnitInformationStorage.megabytes),
            ("gb gigabyte", UnitInformationStorage.gigabytes), ("tb terabyte", UnitInformationStorage.terabytes),
            ("s sec second", UnitDuration.seconds), ("min minute", UnitDuration.minutes), ("h hr hour", UnitDuration.hours),
        ]
        var all: [String: Dimension] = [:]
        for (words, unit) in names {
            for word in words.split(separator: " ") { all[String(word)] = unit; if word.count > 1 { all[word + "s"] = unit } }
        }
        return all
    }()
}
