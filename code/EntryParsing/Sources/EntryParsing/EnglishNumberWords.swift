/// Numbers spelled out in English, from "zero" to "nine hundred and ninety-nine thousand nine
/// hundred and ninety-nine": "forty-two" is 42, "a hundred and twenty" is 120, "twelve hundred"
/// is 1200, "two thousand and five" is 2005, with or without "and" and hyphens.
///
/// "Twelve fifty" stays two numbers, 12 and 50: the amount scanner reads them as 12.50.
enum EnglishNumberWords {
    static let units: [String: Int] = [
        "zero": 0, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7,
        "eight": 8, "nine": 9,
    ]
    static let teens: [String: Int] = [
        "ten": 10, "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15,
        "sixteen": 16, "seventeen": 17, "eighteen": 18, "nineteen": 19,
    ]
    static let tens: [String: Int] = [
        "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "seventy": 70,
        "eighty": 80, "ninety": 90,
    ]

    /// Notes named as money: "a fiver", "a tenner".
    static let moneyNouns: [String: Int] = ["fiver": 5, "tenner": 10]

    /// Words after which a lone "one", "a" or "an" is a quantity of money ("a pound fifty", "one
    /// dollar") rather than an article or a pronoun ("a coffee", "the blue one").
    private static let unitWordsAfterOne: Set<String> = [
        "pound", "pounds", "quid", "dollar", "dollars", "buck", "bucks", "euro", "euros", "cent",
        "cents", "penny", "pence", "grand", "eur", "gbp", "usd",
    ]

    /// 21 to 99 written with a hyphen: "twenty-five".
    static func hyphenated(_ word: String) -> Int? {
        let parts = word.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 2, let ten = tens[String(parts[0])], let unit = units[String(parts[1])], unit > 0 else {
            return nil
        }
        return ten + unit
    }

    /// Whether `word` alone is a number from 10 to 99, the cents in "twelve fifty".
    static func isTwoDigitWord(_ word: String) -> Bool {
        teens[word] != nil || tens[word] != nil || hyphenated(word) != nil
    }

    /// Parses a number spelled out from `start` in `words` (folded), returning its value and the
    /// index after its last word, or `nil` when `words[start]` does not start a number.
    static func parse(_ words: [String], from start: Int) -> (value: Int, end: Int)? {
        guard start < words.count else { return nil }
        var thousands = 0
        var index: Int
        if ["a", "an"].contains(words[start]), start + 1 < words.count, words[start + 1] == "thousand" {
            thousands = 1
            index = start + 2
        } else if let (group, end) = parseBelowThousand(words, from: start) {
            guard group > 0, end < words.count, words[end] == "thousand" else { return (group, end) }
            thousands = group
            index = end + 1
        } else {
            return nil
        }
        var value = thousands * 1000
        if index + 1 < words.count, words[index] == "and", let (rest, end) = parseBelowThousand(words, from: index + 1), rest > 0 {
            value += rest
            index = end
        } else if let (rest, end) = parseBelowThousand(words, from: index), rest > 0 {
            value += rest
            index = end
        }
        return (value, index)
    }

    /// 0 to 999: "nine hundred and ninety-nine", "a hundred", "twelve hundred".
    private static func parseBelowThousand(_ words: [String], from start: Int) -> (Int, Int)? {
        guard start < words.count else { return nil }
        let hundreds: Int
        var index: Int
        if ["a", "an"].contains(words[start]), start + 1 < words.count, words[start + 1] == "hundred" {
            hundreds = 100
            index = start + 2
        } else if let (multiplier, end) = parseBelowHundred(words, from: start), multiplier > 0,
                  end < words.count, words[end] == "hundred" {
            hundreds = multiplier * 100
            index = end + 1
        } else {
            return parseBelowHundred(words, from: start)
        }
        // "a hundred and twenty", "two hundred fifty".
        if index + 1 < words.count, words[index] == "and", let (rest, end) = parseBelowHundred(words, from: index + 1), rest > 0 {
            return (hundreds + rest, end)
        }
        if let (rest, end) = parseBelowHundred(words, from: index), rest > 0 {
            return (hundreds + rest, end)
        }
        return (hundreds, index)
    }

    /// 0 to 99: "ninety-nine", "ninety nine", "fifteen", "seven".
    private static func parseBelowHundred(_ words: [String], from start: Int) -> (Int, Int)? {
        guard start < words.count else { return nil }
        let word = words[start]
        if let value = hyphenated(word) {
            return (value, start + 1)
        }
        if let ten = tens[word] {
            if start + 1 < words.count, let unit = units[words[start + 1]], unit > 0 {
                return (ten + unit, start + 2)
            }
            return (ten, start + 1)
        }
        if let teen = teens[word] {
            return (teen, start + 1)
        }
        if let unit = units[word] {
            return (unit, start + 1)
        }
        return nil
    }

    /// Replaces runs of number words with number tokens: "forty-two pounds" becomes [42,
    /// "pounds"], "a fiver" becomes ["a", 5]. A lone "one", "a" or "an" stays a word unless money
    /// follows it ("a pound", "one fifty"). Tokens at `keeping` offsets stay as they are.
    static func replaceSpelledOutNumbers(in tokens: [Token], keeping: Set<Int>) -> [Token] {
        let words = tokens.indices.map { tokens[$0].isWord && !keeping.contains($0) ? tokens[$0].folded : "\u{0}" }
        var result: [Token] = []
        var index = 0
        while index < tokens.count {
            let word = words[index]
            if let value = moneyNouns[word] {
                let number = NumberValue(hundredths: Int64(value) * 100, hasFraction: false, isSpelledOut: true, isMoneyWord: true)
                result.append(Token(kind: .number(number), text: tokens[index].text, folded: word, range: tokens[index].range))
                index += 1
                continue
            }
            let nextWord = index + 1 < tokens.count ? words[index + 1] : ""
            var parsed = parse(words, from: index)
            if parsed == nil, ["a", "an"].contains(word), unitWordsAfterOne.contains(nextWord) {
                // "a pound fifty", "a grand".
                parsed = (1, index + 1)
            }
            guard let (value, end) = parsed, end > index else {
                result.append(tokens[index])
                index += 1
                continue
            }
            if end == index + 1, word == "one" {
                let after = end < tokens.count ? words[end] : ""
                guard unitWordsAfterOne.contains(after) || isTwoDigitWord(after) else {
                    result.append(tokens[index])
                    index += 1
                    continue
                }
            }
            let first = tokens[index]
            let last = tokens[end - 1]
            let range = first.range.lowerBound..<last.range.upperBound
            let joined = tokens[index..<end].map(\.text).joined(separator: " ")
            let number = NumberValue(hundredths: Int64(value) * 100, hasFraction: false, isSpelledOut: true)
            result.append(Token(kind: .number(number), text: joined, folded: Folding.fold(joined), range: range))
            index = end
        }
        return result
    }
}
