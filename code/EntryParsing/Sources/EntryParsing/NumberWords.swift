/// Numbers spelled out in Portuguese, from "zero" to "novecentos e noventa e nove mil
/// novecentos e noventa e nove": "quarenta e dois" is 42, "mil e quinhentos" is 1500.
///
/// Both European and Brazilian spellings are accepted ("dezasseis" and "dezesseis"), because the
/// transcriber and people typing use either.
enum NumberWords {
    static let units: [String: Int] = [
        "zero": 0, "um": 1, "uma": 1, "dois": 2, "duas": 2, "tres": 3, "quatro": 4,
        "cinco": 5, "seis": 6, "sete": 7, "oito": 8, "nove": 9,
    ]
    static let teens: [String: Int] = [
        "dez": 10, "onze": 11, "doze": 12, "treze": 13, "catorze": 14, "quatorze": 14,
        "quinze": 15, "dezasseis": 16, "dezesseis": 16, "dezassete": 17, "dezessete": 17,
        "dezoito": 18, "dezanove": 19, "dezenove": 19,
    ]
    static let tens: [String: Int] = [
        "vinte": 20, "trinta": 30, "quarenta": 40, "cinquenta": 50, "sessenta": 60,
        "setenta": 70, "oitenta": 80, "noventa": 90,
    ]
    static let hundreds: [String: Int] = [
        "cem": 100, "cento": 100, "duzentos": 200, "duzentas": 200, "trezentos": 300,
        "trezentas": 300, "quatrocentos": 400, "quatrocentas": 400, "quinhentos": 500,
        "quinhentas": 500, "seiscentos": 600, "seiscentas": 600, "setecentos": 700,
        "setecentas": 700, "oitocentos": 800, "oitocentas": 800, "novecentos": 900,
        "novecentas": 900,
    ]

    /// Words after which a lone "um" or "uma" is a quantity of money ("um euro") rather than an
    /// article ("uma pizza").
    private static let unitWordsAfterOne: Set<String> = [
        "euro", "euros", "€", "centimo", "centimos", "mil",
    ]

    /// Parses a number spelled out from `start` in `words` (folded), returning its value and the
    /// index after its last word, or `nil` when `words[start]` does not start a number.
    static func parse(_ words: [String], from start: Int) -> (value: Int, end: Int)? {
        guard start < words.count else { return nil }
        if words[start] == "mil" {
            var value = 1000
            var end = start + 1
            if let (rest, restEnd) = parseThousandsRemainder(words, from: end) {
                value += rest
                end = restEnd
            }
            return (value, end)
        }
        guard let (group, groupEnd) = parseBelowThousand(words, from: start) else { return nil }
        guard groupEnd < words.count, words[groupEnd] == "mil" else { return (group, groupEnd) }
        var value = group * 1000
        var end = groupEnd + 1
        if let (rest, restEnd) = parseThousandsRemainder(words, from: end) {
            value += rest
            end = restEnd
        }
        return (value, end)
    }

    /// The part after "mil": "e quinhentos", "duzentos e cinco" or "e vinte".
    private static func parseThousandsRemainder(_ words: [String], from start: Int) -> (Int, Int)? {
        if start < words.count, words[start] == "e", let (value, end) = parseBelowThousand(words, from: start + 1) {
            return (value, end)
        }
        if start < words.count, hundreds[words[start]] != nil, let (value, end) = parseBelowThousand(words, from: start) {
            return (value, end)
        }
        return nil
    }

    /// 0 to 999: "novecentos e noventa e nove".
    private static func parseBelowThousand(_ words: [String], from start: Int) -> (Int, Int)? {
        var index = start
        var value = 0
        guard index < words.count else { return nil }
        if let hundred = hundreds[words[index]] {
            value = hundred
            index += 1
            // "cento e vinte": continue only when "e" is followed by more number words.
            guard index + 1 < words.count, words[index] == "e", startsBelowHundred(words[index + 1]) else {
                return (value, index)
            }
            index += 1
        }
        if let ten = tens[words[index]] {
            value += ten
            index += 1
            if index + 1 < words.count, words[index] == "e", let unit = units[words[index + 1]], unit > 0 {
                value += unit
                index += 2
            }
            return (value, index)
        }
        if let teen = teens[words[index]] {
            return (value + teen, index + 1)
        }
        if let unit = units[words[index]] {
            return (value + unit, index + 1)
        }
        return value > 0 ? (value, index) : nil
    }

    private static func startsBelowHundred(_ word: String) -> Bool {
        tens[word] != nil || teens[word] != nil || (units[word].map { $0 > 0 } ?? false)
    }

    /// Replaces runs of number words with number tokens: "quarenta e dois euros" becomes
    /// [42, "euros"]. A lone "um" or "uma" stays a word unless money follows it.
    static func replaceSpelledOutNumbers(in tokens: [Token]) -> [Token] {
        let words = tokens.map { $0.isWord ? $0.folded : "\u{0}" }
        var result: [Token] = []
        var index = 0
        while index < tokens.count {
            guard tokens[index].isWord, let (value, end) = parse(words, from: index), end > index else {
                result.append(tokens[index])
                index += 1
                continue
            }
            let isLoneOne = end == index + 1 && (words[index] == "um" || words[index] == "uma")
            let nextWord = end < tokens.count ? tokens[end].folded : ""
            if isLoneOne && !unitWordsAfterOne.contains(nextWord) {
                result.append(tokens[index])
                index += 1
                continue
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
