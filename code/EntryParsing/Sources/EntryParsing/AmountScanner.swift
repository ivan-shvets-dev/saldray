/// An amount found in the sentence.
struct AmountMatch: Sendable, Hashable {
    /// Every token of the amount, including "€", "euros" and "cêntimos".
    var tokenRange: Range<Int>
    /// The token of the number itself.
    var numberIndex: Int
    /// The amount in hundredths of the currency's main unit: 42,50 is 4250.
    var hundredths: Int64
    /// Whether it is money, rather than a count such as "2 cafés".
    var isMoney: Bool
    /// The currency said with the amount ("euros", "£", "quid", "EUR"), if any, with its wording.
    var currency: SaidCurrency?
}

/// Finds amounts of money.
///
/// - Portuguese: "42 euros", "12,50 €", "15 do jantar", "doze e cinquenta", "42 euros e 50
///   cêntimos", "2 euros e 50 no café", "dois euros e meio", "50 cêntimos", "20 libras", "EUR
///   12", "USD 20".
/// - English: "42 pounds", "£12.50", "$3", "12 quid", "1,234.56", "twenty-five dollars", "twelve
///   fifty", "two pounds fifty", "2 pounds and 50p", "50p", "99 cents", "a fiver", "2 grand".
enum AmountScanner {
    /// The largest amount accepted: 10 million of the currency's main unit, in hundredths.
    static let maximumHundredths: Int64 = 1_000_000_000

    static func scan(_ tokens: [Token], vocabulary: Vocabulary) -> [AmountMatch] {
        switch vocabulary.language {
        case .portuguese: scanPortuguese(tokens, vocabulary: vocabulary)
        case .english: scanEnglish(tokens, vocabulary: vocabulary)
        }
    }

    // MARK: Portuguese

    private static func scanPortuguese(_ tokens: [Token], vocabulary: Vocabulary) -> [AmountMatch] {
        var matches: [AmountMatch] = []
        var index = 0
        // Tokens before this one belong to an amount already read.
        var readUpTo = 0
        while index < tokens.count {
            guard let number = tokens[index].number, !isPortugueseDateOrTime(tokens, at: index, vocabulary: vocabulary) else {
                index += 1
                continue
            }
            var start = index
            var end = index + 1
            var cents = number.hundredths
            var isStrong = number.hasFraction
            var hasCurrencyWord = false
            var currency: SaidCurrency?

            // "€12", "US$ 30"; and, as in English, a code in capitals not yet read with the amount
            // before: "EUR 12", "USD 20".
            if index > 0, tokens[index - 1].kind == .currencySign || (isCapitalCode(tokens[index - 1]) && index - 1 >= readUpTo),
               let said = vocabulary.saidCurrency(of: tokens[index - 1]) {
                start = index - 1
                isStrong = true
                currency = said
            }
            if end < tokens.count, vocabulary.centWords.contains(tokens[end].folded), let whole = number.integerValue {
                // "50 cêntimos", "50 pence".
                cents = whole
                currency = currency ?? vocabulary.saidCurrency(ofCentWord: tokens[end].folded)
                end += 1
                isStrong = true
            } else {
                if end < tokens.count, let said = vocabulary.saidCurrency(of: tokens[end]) {
                    let isFromThisWord = currency == nil
                    currency = currency ?? said
                    end += 1
                    isStrong = true
                    hasCurrencyWord = true
                    // «francos suíços», «dólares canadianos», «escudos cabo-verdianos».
                    if end < tokens.count, let qualified = vocabulary.qualifiedCurrency(word: tokens[end - 1], qualifier: tokens[end]) {
                        if isFromThisWord { currency = qualified }
                        end += 1
                    }
                }
                if end + 1 < tokens.count, tokens[end].folded == "e", !number.hasFraction {
                    let next = tokens[end + 1]
                    if let centsNumber = next.number, let centsValue = centsNumber.integerValue, (1...99).contains(centsValue) {
                        let after = end + 2
                        let centWordFollows = after < tokens.count && vocabulary.centWords.contains(tokens[after].folded)
                        if centWordFollows {
                            // "42 euros e 50 cêntimos", "42 e 50 cêntimos".
                            cents += centsValue
                            end = after + 1
                            isStrong = true
                        } else if readsAsCents(tokens, at: end + 1, of: number, hasCurrencyWord: hasCurrencyWord, vocabulary: vocabulary) {
                            // "2 euros e 50 no café", "42 euros e 50.", "doze e cinquenta",
                            // "12 e 50 no almoço".
                            cents += centsValue
                            end = after
                        }
                    } else if vocabulary.halfWords.contains(next.folded), hasCurrencyWord || number.isSpelledOut {
                        // "dois euros e meio".
                        cents += 50
                        end += 2
                    }
                }
            }

            if cents > 0, cents <= maximumHundredths {
                let isMoney: Bool = switch whatFollowsInPortuguese(tokens, at: end, number: number, vocabulary: vocabulary) {
                case _ where isStrong: true
                case .count: false
                case .money: true
                case .unclear: isPrecededByMoneyWord(tokens, at: start, vocabulary: vocabulary)
                }
                matches.append(AmountMatch(tokenRange: start..<end, numberIndex: index, hundredths: cents, isMoney: isMoney, currency: currency))
            }
            index = end
            readUpTo = end
        }
        return matches
    }

    /// Whether the number after "e", at `index`, is the cents of `number` rather than a second
    /// amount, a count, a day or a time.
    ///
    /// - After "euros" or "€" it is, wherever the sentence goes on: "2 euros e 50 no café" is
    ///   2,50 € and "23 euros e 40." is 23,40 €. "42 euros e 15 euros" stays two amounts, and
    ///   "2 euros e 3 cafés" counts coffees.
    /// - Without a currency, it is when both numbers are spelled out ("doze e cinquenta"), or
    ///   for two-digit cents before a word that says what the money was for ("12 e 50 no
    ///   almoço"). "recebi 120 e 50" stays two movements.
    private static func readsAsCents(
        _ tokens: [Token],
        at index: Int,
        of number: NumberValue,
        hasCurrencyWord: Bool,
        vocabulary: Vocabulary
    ) -> Bool {
        guard let cents = tokens[index].number, let value = cents.integerValue,
              !isPortugueseDateOrTime(tokens, at: index, vocabulary: vocabulary) else {
            return false
        }
        let after = index + 1
        if after < tokens.count, vocabulary.isCurrency(tokens[after]) { return false }
        if whatFollowsInPortuguese(tokens, at: after, number: cents, vocabulary: vocabulary) == .count { return false }
        if hasCurrencyWord { return true }
        if number.isSpelledOut && cents.isSpelledOut { return true }
        let describes = after < tokens.count && vocabulary.wordsBeforeDescription.contains(tokens[after].folded)
        return describes && !cents.isSpelledOut && (10...99).contains(value)
    }

    /// Days and times: "dia 15", "19 de novembro", "há 3 dias", "às 18 horas", "de 2026".
    private static func isPortugueseDateOrTime(_ tokens: [Token], at index: Int, vocabulary: Vocabulary) -> Bool {
        let previous = index > 0 ? tokens[index - 1].folded : ""
        let next = index + 1 < tokens.count ? tokens[index + 1].folded : ""
        let afterNext = index + 2 < tokens.count ? tokens[index + 2].folded : ""
        if previous == "dia" { return true }
        if next == "de", vocabulary.months[afterNext] != nil { return true }
        if previous == "ha", ["dia", "dias", "semana", "semanas", "mes", "meses", "ano", "anos"].contains(next) { return true }
        if ["h", "hora", "horas", "minuto", "minutos", "min"].contains(next) { return true }
        if previous == "de", index >= 2, vocabulary.months[tokens[index - 2].folded] != nil { return true }
        return false
    }

    /// "15 do jantar", "120." and the shorthand "42 continente" read as money; "1 café" and
    /// "2 bilhetes" count things; a number before another number is unclear.
    private static func whatFollowsInPortuguese(_ tokens: [Token], at end: Int, number: NumberValue, vocabulary: Vocabulary) -> Follower {
        guard end < tokens.count else { return .money }
        let next = tokens[end]
        switch next.kind {
        case .punctuation, .time, .currencySign, .ordinal:
            return .money
        case .number:
            return .unclear
        case .word:
            if vocabulary.wordsAfterMoney.contains(next.folded) { return .money }
            guard let value = number.integerValue else { return .money }
            if value == 1 { return .count }
            let looksPlural = next.folded.hasSuffix("s") && next.folded.count > 2
            return looksPlural && value <= 20 ? .count : .money
        }
    }

    // MARK: English

    private static func scanEnglish(_ tokens: [Token], vocabulary: Vocabulary) -> [AmountMatch] {
        var matches: [AmountMatch] = []
        var index = 0
        while index < tokens.count {
            guard let number = tokens[index].number, !isEnglishDateOrTime(tokens, at: index, vocabulary: vocabulary) else {
                index += 1
                continue
            }
            var start = index
            var end = index + 1
            var hundredths = number.hundredths
            var isStrong = number.hasFraction || number.isMoneyWord
            var currency: SaidCurrency?
            var isWhole = !number.hasFraction

            // "£12.50", "$3", "GBP 12".
            if index > 0, tokens[index - 1].kind == .currencySign || isCapitalCode(tokens[index - 1]),
               let said = vocabulary.saidCurrency(of: tokens[index - 1]) {
                start = index - 1
                isStrong = true
                currency = said
            }
            // "2 grand", "1.5k".
            if end < tokens.count, tokens[end].isWord, vocabulary.thousandWords.contains(tokens[end].folded) {
                hundredths *= 1000
                end += 1
                isStrong = true
                isWhole = false
            }
            if end == index + 1, end < tokens.count, vocabulary.centWords.contains(tokens[end].folded), let whole = number.integerValue {
                // "50p", "50 pence", "99 cents".
                hundredths = whole
                currency = currency ?? vocabulary.saidCurrency(ofCentWord: tokens[end].folded)
                end += 1
                isStrong = true
            } else {
                var afterCurrency = start < index
                if end + 1 < tokens.count, let qualified = vocabulary.qualifiedCurrency(word: tokens[end + 1], qualifier: tokens[end]) {
                    // "70 swiss francs", "30 canadian dollars".
                    currency = currency ?? qualified
                    end += 2
                    isStrong = true
                    afterCurrency = true
                } else if end < tokens.count, let said = vocabulary.saidCurrency(of: tokens[end]) {
                    // "12 pounds", "7 euros", "12 quid", "3 bucks", "20 GBP", "20 pounds sterling".
                    currency = currency ?? said
                    end += 1
                    isStrong = true
                    afterCurrency = true
                    if end < tokens.count, tokens[end].folded == "sterling" {
                        end += 1
                    }
                }
                if isWhole, let cents = englishCents(tokens, at: end, of: number, afterCurrency: afterCurrency, vocabulary: vocabulary) {
                    hundredths += cents.hundredths
                    end = cents.end
                    isStrong = isStrong || cents.isStrong
                    currency = currency ?? cents.currency
                    // "twelve fifty pounds".
                    if !afterCurrency, end < tokens.count, let said = vocabulary.saidCurrency(of: tokens[end]) {
                        currency = currency ?? said
                        end += 1
                        isStrong = true
                    }
                }
            }

            if hundredths > 0, hundredths <= maximumHundredths {
                let isMoney: Bool = switch whatFollowsInEnglish(tokens, at: end, number: number, vocabulary: vocabulary) {
                case _ where isStrong: true
                case .count: false
                case .money: true
                // A number right before another counts things after "for": "dinner for two 45".
                case .unclear: isPrecededByMoneyWord(tokens, at: start, vocabulary: vocabulary, ignoring: ["for"])
                }
                matches.append(AmountMatch(tokenRange: start..<end, numberIndex: index, hundredths: hundredths, isMoney: isMoney, currency: currency))
            }
            index = end
        }
        return matches
    }

    private static func isCapitalCode(_ token: Token) -> Bool {
        token.isWord && Vocabulary.capitalCurrencyCodes.contains(token.text)
    }

    /// The cents after a whole number, at `index`:
    ///
    /// - after a currency: "two pounds fifty", "a pound fifty", "2 pounds 50p", "2 pounds and 50
    ///   pence", "2 dollars and 50 cents", "23 pounds and 40." at the end of the sentence, "two
    ///   pounds and a half";
    /// - without one: "twelve fifty" (both spelled out), "42 and 50 cents", "two and a half
    ///   pounds".
    ///
    /// "20 pounds and 15 at Lidl" stays two amounts, and "2 pounds 3 coffees" counts coffees.
    private static func englishCents(
        _ tokens: [Token],
        at index: Int,
        of number: NumberValue,
        afterCurrency: Bool,
        vocabulary: Vocabulary
    ) -> (hundredths: Int64, end: Int, isStrong: Bool, currency: SaidCurrency?)? {
        func cents(at position: Int) -> Int64? {
            guard position < tokens.count, let value = tokens[position].number?.integerValue, (1...99).contains(value),
                  !isEnglishDateOrTime(tokens, at: position, vocabulary: vocabulary) else { return nil }
            return value
        }
        func centWord(at position: Int) -> Bool {
            position < tokens.count && vocabulary.centWords.contains(tokens[position].folded)
        }
        func isAndAHalf(at position: Int) -> Bool {
            position + 2 < tokens.count && tokens[position].folded == "and" && tokens[position + 1].folded == "a"
                && tokens[position + 2].folded == "half"
        }
        let endsSentence = { (position: Int) in position >= tokens.count || tokens[position].isPunctuation }

        if afterCurrency {
            // Only a currency word takes the cents right after it: "two pounds fifty", not "£2 50".
            let followsCurrencyWord = index > 0 && tokens[index - 1].isWord && vocabulary.isCurrency(tokens[index - 1])
            if followsCurrencyWord, let value = cents(at: index) {
                let after = index + 1
                if centWord(at: after) {
                    return (value, after + 1, true, vocabulary.saidCurrency(ofCentWord: tokens[after].folded))
                }
                let isCurrencyNext = after < tokens.count && vocabulary.isCurrency(tokens[after])
                let isCount = tokens[index].number.map { whatFollowsInEnglish(tokens, at: after, number: $0, vocabulary: vocabulary) == .count } ?? false
                if !isCurrencyNext && !isCount {
                    return (value, after, true, nil)
                }
                return nil
            }
            if index + 1 < tokens.count, tokens[index].folded == "and", let value = cents(at: index + 1) {
                let after = index + 2
                if centWord(at: after) {
                    return (value, after + 1, true, vocabulary.saidCurrency(ofCentWord: tokens[after].folded))
                }
                if endsSentence(after) {
                    return (value, after, true, nil)
                }
                return nil
            }
            if isAndAHalf(at: index) {
                return (50, index + 3, true, nil)
            }
            return nil
        }

        // "twelve fifty", "four ninety-nine".
        if number.isSpelledOut, !number.isMoneyWord, index < tokens.count, let next = tokens[index].number,
           next.isSpelledOut, !next.isMoneyWord, let value = cents(at: index), value >= 10 {
            if whatFollowsInEnglish(tokens, at: index + 1, number: next, vocabulary: vocabulary) != .count {
                return (value, index + 1, false, nil)
            }
        }
        // "42 and 50 cents".
        if index + 2 < tokens.count, tokens[index].folded == "and", let value = cents(at: index + 1), centWord(at: index + 2) {
            return (value, index + 3, true, vocabulary.saidCurrency(ofCentWord: tokens[index + 2].folded))
        }
        // "two and a half pounds".
        if isAndAHalf(at: index), index + 3 < tokens.count, vocabulary.isCurrency(tokens[index + 3]) {
            return (50, index + 3, true, nil)
        }
        return nil
    }

    /// Days and times: "6pm", "6 o'clock", "3 days ago", "3 December", "December 3", "the 3 of
    /// December", "on the 15", "in 2026", "December 3, 2026", "for 2 hours".
    static func isEnglishDateOrTime(_ tokens: [Token], at index: Int, vocabulary: Vocabulary) -> Bool {
        let folded = { (position: Int) in tokens.indices.contains(position) ? tokens[position].folded : "" }
        let previous = folded(index - 1)
        let next = folded(index + 1)
        guard let value = tokens[index].number?.integerValue else {
            return Self.timeWords.contains(next)
        }
        if Self.timeWords.contains(next) || Self.durationWords.contains(next) { return true }
        let isDay = (1...31).contains(value)
        if isDay, vocabulary.months[next] != nil { return true }
        if isDay, next == "of", vocabulary.months[folded(index + 2)] != nil { return true }
        if isDay || Self.isYear(value), vocabulary.months[previous] != nil { return true }
        if isDay, previous == "the", vocabulary.months[folded(index - 2)] != nil || folded(index - 2) == "on" { return true }
        if Self.isYear(value) {
            // "in 2026", but not "my salary came in 2000" or "paid in 2000".
            if previous == "in", !Self.verbsBeforeIn.contains(folded(index - 2)) { return true }
            // "December 3 2026", "3rd December, 2026", "December 3, 2026".
            let dayBefore = previous == "," ? index - 2 : index - 1
            if tokens.indices.contains(dayBefore), Self.isDayToken(tokens[dayBefore]),
               vocabulary.months[folded(dayBefore - 1)] != nil { return true }
            if previous == ",", vocabulary.months[folded(index - 2)] != nil { return true }
        }
        return false
    }

    private static let timeWords: Set<String> = [
        "am", "pm", "o'clock", "oclock", "h", "hr", "hrs", "hour", "hours", "min", "mins", "minute",
        "minutes",
    ]
    private static let durationWords: Set<String> = ["day", "days", "week", "weeks", "month", "months", "year", "years"]

    /// Verbs that take "in" before an amount: "came in 2000", "paid in 1500".
    private static let verbsBeforeIn: Set<String> = ["came", "comes", "come", "paid", "pay", "pays", "put", "cashed"]

    private static func isYear(_ value: Int64) -> Bool {
        (1900...2099).contains(value)
    }

    private static func isDayToken(_ token: Token) -> Bool {
        if let ordinal = token.ordinal { return (1...31).contains(ordinal) }
        if let value = token.number?.integerValue { return (1...31).contains(value) }
        return false
    }

    /// "15 for dinner", "15." and the shorthand "42 tesco" read as money; "1 coffee", "2 tickets"
    /// and "2 people" count things; a number before another number is unclear.
    private static func whatFollowsInEnglish(_ tokens: [Token], at end: Int, number: NumberValue, vocabulary: Vocabulary) -> Follower {
        guard end < tokens.count else { return .money }
        let next = tokens[end]
        switch next.kind {
        case .punctuation, .time, .currencySign, .ordinal:
            return .money
        case .number:
            return .unclear
        case .word:
            let word = next.folded
            if vocabulary.wordsAfterMoney.contains(word) { return .money }
            // "20 Greggs", "15 Sainsbury's".
            if vocabulary.merchants.match(in: tokens, at: end) != nil || word.hasSuffix("'s") { return .money }
            guard let value = number.integerValue else { return .money }
            if value == 1 { return .count }
            if vocabulary.countNouns.contains(word) { return .count }
            let looksPlural = word.hasSuffix("s") && word.count > 2
            return looksPlural && value <= 20 ? .count : .money
        }
    }

    // MARK: Both

    /// "paguei 15", "recebi uns 120", "custou cerca de 20"; "paid 15", "spent about 20".
    /// Money words in `ignoring` do not count ("for" in English, before a number followed by
    /// another number).
    private static func isPrecededByMoneyWord(
        _ tokens: [Token],
        at start: Int,
        vocabulary: Vocabulary,
        ignoring: Set<String> = []
    ) -> Bool {
        var index = start - 1
        var skipped = 0
        while index >= 0, skipped <= 3 {
            let word = tokens[index].folded
            if vocabulary.moneyVerbs.contains(word), !ignoring.contains(word) { return true }
            guard tokens[index].isWord, vocabulary.wordsBeforeNumber.contains(word) else { return false }
            index -= 1
            skipped += 1
        }
        return false
    }

    private enum Follower {
        case money
        case count
        case unclear
    }
}
