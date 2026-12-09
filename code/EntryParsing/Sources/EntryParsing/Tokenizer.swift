import Foundation

/// A number read from the sentence, in hundredths so "12,5" and "12,50" are both 1250.
struct NumberValue: Sendable, Hashable {
    /// The value times 100: 42 is 4200, 12,5 is 1250.
    var hundredths: Int64
    /// Whether the number had decimals ("12,50").
    var hasFraction: Bool
    /// Whether it was spelled out ("quarenta e dois").
    var isSpelledOut: Bool
    /// Whether the word is money by itself, such as "fiver" (English).
    var isMoneyWord = false

    /// The whole value, when the number has no decimals.
    var integerValue: Int64? {
        hasFraction ? nil : hundredths / 100
    }
}

/// A piece of the sentence: a word, a number, a currency sign, punctuation or a time of day.
struct Token: Sendable, Hashable {
    enum Kind: Sendable, Hashable {
        case word
        case number(NumberValue)
        /// A day written as an English ordinal: "3rd", "21st".
        case ordinal(Int)
        /// "€", "£" or "$".
        case currencySign
        case punctuation
        case time
    }

    var kind: Kind
    /// The text as written, such as "Cartão".
    var text: String
    /// Lower case without diacritics, such as "cartao".
    var folded: String
    /// Where the token sits in the sentence.
    var range: Range<String.Index>

    var number: NumberValue? {
        if case .number(let value) = kind { value } else { nil }
    }

    var ordinal: Int? {
        if case .ordinal(let value) = kind { value } else { nil }
    }

    var isWord: Bool { kind == .word }
    var isPunctuation: Bool { kind == .punctuation }
}

enum Folding {
    private static let locale = Locale(identifier: "pt_PT")

    /// Lower case, without diacritics and with plain apostrophes: "Cartão" becomes "cartao".
    static func fold(_ text: some StringProtocol) -> String {
        String(text)
            .replacingOccurrences(of: "’", with: "'")
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: locale)
    }
}

/// Splits a sentence into tokens and turns spelled-out numbers into number tokens.
enum Tokenizer {
    private static let punctuation: Set<Character> = [",", ";", ".", "!", "?", ":"]
    private static let ignored: Set<Character> = ["\"", "“", "”", "«", "»", "(", ")", "[", "]", "{", "}", "*", "/", "+", "%", "#"]
    private static let currencySigns: Set<Character> = ["€", "£", "$"]

    /// The tokens of `text`, with numbers read as `vocabulary`'s language writes and says them.
    static func tokenize(_ text: String, vocabulary: Vocabulary) -> [Token] {
        let tokens = scan(text, language: vocabulary.language, abbreviations: vocabulary.abbreviations)
        switch vocabulary.language {
        case .portuguese:
            return NumberWords.replaceSpelledOutNumbers(in: tokens)
        case .english:
            // "Five Guys" is a restaurant, not 5 guys.
            var kept: Set<Int> = []
            for match in vocabulary.numberNamedMerchants.matches(in: tokens) {
                kept.formUnion(match.offsets)
            }
            return EnglishNumberWords.replaceSpelledOutNumbers(in: tokens, keeping: kept)
        }
    }

    /// The folded words of a phrase of the lexicon, such as ["pingo", "doce"]. Number words stay
    /// words, and no phrase starts a word with a digit, so both languages read phrases alike.
    static func phraseWords(_ text: String) -> [String] {
        scan(text, language: .portuguese, abbreviations: []).map(\.folded)
    }

    private static func scan(_ text: String, language: ParsingLanguage, abbreviations: Set<String>) -> [Token] {
        var tokens: [Token] = []
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            if character.isWhitespace || ignored.contains(character) {
                index = text.index(after: index)
            } else if currencySigns.contains(character) {
                let next = text.index(after: index)
                tokens.append(Token(kind: .currencySign, text: String(character), folded: String(character), range: index..<next))
                index = next
            } else if let next = prefixedDollarEnd(in: text, from: index) {
                // "US$", "R$", "A$": one sign, so "US" is never read as a word ("paid us").
                let raw = String(text[index..<next])
                tokens.append(Token(kind: .currencySign, text: raw, folded: raw, range: index..<next))
                index = next
            } else if punctuation.contains(character) {
                let next = text.index(after: index)
                tokens.append(Token(kind: .punctuation, text: String(character), folded: String(character), range: index..<next))
                index = next
            } else if isDigit(character) {
                let (token, next) = scanNumber(in: text, from: index, language: language)
                tokens.append(token)
                index = next
            } else if character.isLetter {
                let (token, next) = scanWord(in: text, from: index, language: language, abbreviations: abbreviations)
                tokens.append(token)
                index = next
            } else {
                // Symbols such as "-" on their own carry no meaning here.
                index = text.index(after: index)
            }
        }
        return tokens
    }

    private static func isDigit(_ character: Character) -> Bool {
        character.isASCII && character.isNumber
    }

    /// Dollar signs written with the country's capital letters, as in "US$ 30" or "30 R$".
    static let prefixedDollarSigns: Set<String> = ["US$", "R$", "CA$", "C$", "AU$", "A$", "NZ$", "HK$", "S$"]

    /// The end of a prefixed dollar sign ("US$") that starts a word at `start`, if one does.
    private static func prefixedDollarEnd(in text: String, from start: String.Index) -> String.Index? {
        guard text[start].isUppercase else { return nil }
        if start > text.startIndex, text[text.index(before: start)].isLetter { return nil }
        var end = start
        while end < text.endIndex, text[end].isUppercase, text.distance(from: start, to: end) < 2 {
            end = text.index(after: end)
        }
        guard end < text.endIndex, text[end] == "$" else { return nil }
        let next = text.index(after: end)
        return prefixedDollarSigns.contains(String(text[start..<next])) ? next : nil
    }

    /// Reads "42", "12,50", "1.480,00", "1,234.56", times such as "18:40", "18h40" and (in
    /// English) "6pm" or "6:30pm", and English ordinals such as "3rd".
    private static func scanNumber(in text: String, from start: String.Index, language: ParsingLanguage) -> (Token, String.Index) {
        var end = start
        while end < text.endIndex, isDigit(text[end]) {
            end = text.index(after: end)
        }
        // Time of day: "18:40", "18h40", "18h".
        if end < text.endIndex {
            let marker = text[end]
            if marker == ":" || marker == "h" || marker == "H" {
                var timeEnd = text.index(after: end)
                var minuteDigits = 0
                while timeEnd < text.endIndex, isDigit(text[timeEnd]), minuteDigits < 2 {
                    timeEnd = text.index(after: timeEnd)
                    minuteDigits += 1
                }
                let endsCleanly = timeEnd == text.endIndex || !text[timeEnd].isLetter
                var isTime = marker == ":" ? minuteDigits == 2 : endsCleanly
                // "6:30pm".
                if language == .english, marker == ":", minuteDigits == 2, let meridiemEnd = meridiemEnd(in: text, from: timeEnd) {
                    timeEnd = meridiemEnd
                    isTime = true
                }
                if isTime {
                    return (timeToken(in: text, start..<timeEnd), timeEnd)
                }
            }
        }
        if language == .english, end < text.endIndex, text[end].isLetter {
            // "6pm", "11am".
            if let meridiemEnd = meridiemEnd(in: text, from: end) {
                return (timeToken(in: text, start..<meridiemEnd), meridiemEnd)
            }
            // "3rd", "21st".
            if let ordinalEnd = ordinalEnd(in: text, from: end), text.distance(from: start, to: end) <= 4,
               let value = Int(text[start..<end]) {
                let raw = String(text[start..<ordinalEnd])
                return (Token(kind: .ordinal(value), text: raw, folded: Folding.fold(raw), range: start..<ordinalEnd), ordinalEnd)
            }
        }
        // Thousands grouped with a space, as pt-PT writes them ("12 480,00 €"): one to three
        // digits, then groups of exactly three after a space or no-break space. English groups
        // with commas, so there only the no-break spaces of formatted text count.
        let groupSpaces: Set<Character> = language == .portuguese ? [" ", "\u{00A0}", "\u{202F}"] : ["\u{00A0}", "\u{202F}"]
        if text.distance(from: start, to: end) <= 3 {
            var groupedEnd = end
            while groupedEnd < text.endIndex, groupSpaces.contains(text[groupedEnd]) {
                var groupEnd = text.index(after: groupedEnd)
                var digits = 0
                while groupEnd < text.endIndex, isDigit(text[groupEnd]) {
                    groupEnd = text.index(after: groupEnd)
                    digits += 1
                }
                guard digits == 3 else { break }
                groupedEnd = groupEnd
            }
            end = groupedEnd
        }
        // Separators followed by a digit belong to the number.
        while end < text.endIndex, text[end] == "," || text[end] == "." {
            let afterSeparator = text.index(after: end)
            guard afterSeparator < text.endIndex, isDigit(text[afterSeparator]) else { break }
            end = afterSeparator
            while end < text.endIndex, isDigit(text[end]) {
                end = text.index(after: end)
            }
        }
        // "6.30pm".
        if language == .english, let meridiemEnd = meridiemEnd(in: text, from: end) {
            return (timeToken(in: text, start..<meridiemEnd), meridiemEnd)
        }
        let raw = String(text[start..<end])
        if let value = parseDigits(raw, language: language) {
            return (Token(kind: .number(value), text: raw, folded: raw, range: start..<end), end)
        }
        // Too long to be money: keep it as a word so it cannot become an amount.
        return (Token(kind: .word, text: raw, folded: raw, range: start..<end), end)
    }

    private static func timeToken(in text: String, _ range: Range<String.Index>) -> Token {
        let raw = String(text[range])
        return Token(kind: .time, text: raw, folded: Folding.fold(raw), range: range)
    }

    /// The end of "am", "pm", "a.m." or "p.m." written right at `index`, when no letter follows.
    private static func meridiemEnd(in text: String, from index: String.Index) -> String.Index? {
        guard index < text.endIndex, ["a", "p"].contains(text[index].lowercased()) else { return nil }
        var end = text.index(after: index)
        if end < text.endIndex, text[end] == "." { end = text.index(after: end) }
        guard end < text.endIndex, text[end].lowercased() == "m" else { return nil }
        end = text.index(after: end)
        if end < text.endIndex, text[end] == "." { end = text.index(after: end) }
        guard end == text.endIndex || !text[end].isLetter else { return nil }
        return end
    }

    /// The end of "st", "nd", "rd" or "th" written right at `index`, when no letter follows.
    private static func ordinalEnd(in text: String, from index: String.Index) -> String.Index? {
        guard let second = text.index(index, offsetBy: 2, limitedBy: text.endIndex) else { return nil }
        guard ["st", "nd", "rd", "th"].contains(text[index..<second].lowercased()) else { return nil }
        guard second == text.endIndex || !text[second].isLetter else { return nil }
        return second
    }

    /// A word: letters, digits after a letter, and inner hyphens, apostrophes or ampersands
    /// ("deram-me", "d'água", "H&M", "Sainsbury's"). English "a.m." and "p.m." are one word.
    private static func scanWord(
        in text: String,
        from start: String.Index,
        language: ParsingLanguage,
        abbreviations: Set<String>
    ) -> (Token, String.Index) {
        var end = text.index(after: start)
        while end < text.endIndex {
            let character = text[end]
            if character.isLetter || isDigit(character) {
                end = text.index(after: end)
            } else if character == "-" || character == "'" || character == "’" || character == "&" {
                let next = text.index(after: end)
                guard next < text.endIndex, text[next].isLetter || isDigit(text[next]) else { break }
                end = next
            } else {
                break
            }
        }
        if language == .english, text.distance(from: start, to: end) == 1, text[end...].hasPrefix("."),
           let meridiemEnd = meridiemEnd(in: text, from: start) {
            let raw = String(text[start..<meridiemEnd])
            let folded = text[start].lowercased() == "a" ? "am" : "pm"
            return (Token(kind: .word, text: raw, folded: folded, range: start..<meridiemEnd), meridiemEnd)
        }
        // Abbreviations keep their dot, so "Sr. Joaquim" is not cut in two.
        if end < text.endIndex, text[end] == ".", abbreviations.contains(Folding.fold(text[start..<end])) {
            end = text.index(after: end)
        }
        let raw = String(text[start..<end])
        return (Token(kind: .word, text: raw, folded: Folding.fold(raw), range: start..<end), end)
    }

    /// Reads digits with optional separators as hundredths.
    ///
    /// - A lone comma is the decimal separator in Portuguese ("12,5", "12,50"). In English it
    ///   groups thousands before exactly three digits ("1,250") and is otherwise a decimal comma
    ///   ("12,50"), as the app reads typed amounts.
    /// - A lone dot groups thousands before exactly three digits in Portuguese ("1.480") and is
    ///   otherwise a decimal point ("42.50", as some transcriptions write it). In English it is
    ///   always the decimal point.
    /// - Repeated separators group thousands: "1.234.567", "1,234,567".
    /// - With both, the last one is the decimal separator: "1.480,00", "1,480.00".
    static func parseDigits(_ raw: String, language: ParsingLanguage) -> NumberValue? {
        let characters = Array(raw)
        let separatorOffsets = characters.indices.filter { characters[$0] == "," || characters[$0] == "." }
        var integerDigits = String(characters.filter { $0.isNumber })
        var fractionDigits = ""
        if let last = separatorOffsets.last {
            let digitsAfterLast = characters.count - last - 1
            let separatorKinds = Set(separatorOffsets.map { characters[$0] })
            let lastIsDecimal: Bool
            if separatorKinds.count > 1 {
                lastIsDecimal = true
            } else if separatorOffsets.count == 1 {
                let decimalMark: Character = language == .portuguese ? "," : "."
                lastIsDecimal = characters[last] == decimalMark || digitsAfterLast != 3
            } else {
                lastIsDecimal = false
            }
            if lastIsDecimal {
                integerDigits = String(characters[..<last].filter { $0.isNumber })
                fractionDigits = String(characters[(last + 1)...])
            }
        }
        guard !integerDigits.isEmpty, integerDigits.count <= 11, let whole = Int64(integerDigits) else {
            return nil
        }
        var hundredths = whole * 100
        if !fractionDigits.isEmpty {
            // Cents: "5" is 50, "50" is 50, and extra digits round half up ("12,505" is 12,51).
            let digits = fractionDigits.compactMap(\.wholeNumberValue)
            let first = digits.first ?? 0
            let second = digits.count > 1 ? digits[1] : 0
            let roundsUp = digits.count > 2 && digits[2] >= 5
            hundredths += Int64(first * 10 + second + (roundsUp ? 1 : 0))
        }
        return NumberValue(hundredths: hundredths, hasFraction: !fractionDigits.isEmpty, isSpelledOut: false)
    }
}
