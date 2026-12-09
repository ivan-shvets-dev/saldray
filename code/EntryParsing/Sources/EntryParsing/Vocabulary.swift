import Foundation

/// What a word or phrase says about the direction of a movement (English).
struct DirectionCue: Sendable {
    /// The direction it gives.
    let kind: EntryKind
    /// A copula ("was", "came to") or "got": any other cue, or a clear income noun, wins over it.
    let isWeak: Bool
    /// The payment method it implies ("transferred": a transfer).
    let impliedMethod: PaymentMethodHint?
    /// "got" and "get": income when "from" or "back" follows the amount ("got 20 from Tom").
    let isIncomeBeforeFrom: Bool

    init(_ kind: EntryKind, isWeak: Bool = false, impliedMethod: PaymentMethodHint? = nil, isIncomeBeforeFrom: Bool = false) {
        self.kind = kind
        self.isWeak = isWeak
        self.impliedMethod = impliedMethod
        self.isIncomeBeforeFrom = isIncomeBeforeFrom
    }
}

/// The words and phrases of one language, in the shape the parser's rules read them.
///
/// ``portuguese`` holds ``PortugueseLexicon``'s tables and ``english`` ``EnglishLexicon``'s.
/// The rules that differ between the languages (spelled-out numbers, amounts, the direction and
/// dates) switch on ``language``; the rest reads these tables only.
struct Vocabulary: Sendable {
    let language: ParsingLanguage

    // MARK: Direction

    /// Portuguese: verbs that mean money went out.
    let expenseVerbs: Set<String>
    /// Portuguese: the copulas among ``expenseVerbs`` ("foi", "foram").
    let weakExpenseVerbs: Set<String>
    /// Portuguese: verbs that mean money came in.
    let incomeVerbs: Set<String>
    /// Portuguese: verbs that become income with "me" next to them ("deram me", "me pagou").
    let incomeWithMe: Set<String>
    /// English: words and phrases that give the direction, longest first ("got paid", "paid me").
    let directionCues: PhraseMatcher<DirectionCue>
    /// Income nouns clear enough to outweigh a copula ("o ordenado foi", "my salary was").
    let clearIncomeNouns: Set<String>
    /// Words that make a movement income even without a verb ("ordenado 1480", "salary 2000").
    let incomeNouns: Set<String>
    /// Words before a number that make it money even without a currency ("paguei 15", "paid 15").
    let moneyVerbs: Set<String>
    /// Words that may sit between a money word and its number ("paguei uns 15", "paid about 15").
    let wordsBeforeNumber: Set<String>

    // MARK: Money words

    /// Currency words after a number, by folded word: "euros", "libras", "pounds", "quid".
    let currencyWords: [String: CurrencyMention]
    /// The words that say which currency a currency word means, by folded currency word, then by
    /// folded qualifier: «francos» + «suíços» is CHF, "dollars" + "canadian" is CAD. Portuguese
    /// says them after the currency word («dólares canadianos»), English before it.
    let currencyQualifiers: [String: [String: String]]
    /// Words for the minor unit: "cêntimos", "cents", "pence", "p".
    let centWords: Set<String>
    /// The currency a minor-unit word names: "pence" is a pound's.
    let centWordCurrencies: [String: CurrencyMention]
    /// Portuguese: "meio" and "meia" ("dois euros e meio").
    let halfWords: Set<String>
    /// English: words that multiply a number by a thousand ("2 grand", "5k").
    let thousandWords: Set<String>
    /// Words that may follow an amount of money ("15 do jantar", "15 for dinner").
    let wordsAfterMoney: Set<String>
    /// Portuguese: words that say what the money was for, after "12 e 50" ("no almoço").
    let wordsBeforeDescription: Set<String>
    /// English: nouns that count things although they do not end in "s" ("2 people").
    let countNouns: Set<String>

    // MARK: Clauses and titles

    /// Words that start a new movement ("e", "and").
    let clauseBreakWords: Set<String>
    /// Words kept with the verb and amount after them when a clause is cut ("uns", "I").
    let verbCompanions: Set<String>
    /// Small words trimmed from either end of a title.
    let edgeWords: Set<String>
    /// Words that add nothing to a title.
    let fillerWords: Set<String>
    /// Words about days that say nothing about what the money was for.
    let dateWords: Set<String>
    /// Words that introduce a payment method ("com cartão", "with my card"); trimmed with it.
    let paymentLeadWords: Set<String>
    /// Abbreviations that keep their dot ("Sr.", "Mr.").
    let abbreviations: Set<String>
    /// The locale that capitalizes titles.
    let titleLocale: Locale

    // MARK: Phrases

    let payment: PhraseMatcher<PaymentMethodHint>
    let merchants: PhraseMatcher<CategoryHint>
    /// English: the merchants whose names hold number words ("Five Guys"), kept as words.
    let numberNamedMerchants: PhraseMatcher<CategoryHint>
    let categories: PhraseMatcher<CategoryMeaning>
    /// Parts of the day, which do not change the date ("à noite"), and those that set it.
    let timeOfDay: PhraseMatcher<Int?>
    let fillers: PhraseMatcher<Bool>

    // MARK: Dates

    /// Weekdays, numbered as `Calendar` does: Sunday is 1.
    let weekdays: [String: Int]
    let months: [String: Int]

    static func of(_ language: ParsingLanguage) -> Vocabulary {
        switch language {
        case .portuguese: portuguese
        case .english: english
        }
    }

    // MARK: Questions the rules ask

    /// The currency a token names: a sign, a currency word, or an ISO 4217 code written in
    /// capitals ("CHF").
    func currencyMention(of token: Token) -> CurrencyMention? {
        switch token.kind {
        case .currencySign:
            return Self.currencySigns[token.text]
        case .word:
            if let mention = currencyWords[token.folded] { return mention }
            if token.text.count == 3, Self.capitalCurrencyCodes.contains(token.text) { return .code(token.text) }
            return nil
        default:
            return nil
        }
    }

    /// The currency `token` names, with how it names it: "€" and "USD" name one currency, "$" and
    /// "£" are bare signs, "pounds" and "dólares" words for any pound or dollar.
    func saidCurrency(of token: Token) -> SaidCurrency? {
        currencyMention(of: token).map { SaidCurrency($0, isSign: token.kind == .currencySign) }
    }

    /// The one currency `word` names with `qualifier` («francos» «suíços», "canadian"
    /// "dollars"), when `word` is a currency word and `qualifier` says which of its currencies.
    func qualifiedCurrency(word: Token, qualifier: Token) -> SaidCurrency? {
        guard word.kind == .word, qualifier.kind == .word,
              let code = currencyQualifiers[word.folded]?[qualifier.folded]
        else { return nil }
        return SaidCurrency(.code(code), isSign: false)
    }

    /// The currency a minor-unit word names ("pence" is a pound's), if it names one.
    func saidCurrency(ofCentWord word: String) -> SaidCurrency? {
        centWordCurrencies[word].map { SaidCurrency($0, isSign: false) }
    }

    func isCurrency(_ token: Token) -> Bool {
        currencyMention(of: token) != nil
    }

    /// Whether `word` (folded) says nothing about what the money was for: small words, verbs,
    /// money words and days.
    func isFunctionalWord(_ word: String) -> Bool {
        edgeWords.contains(word)
            || fillerWords.contains(word)
            || moneyVerbs.contains(word)
            || currencyWords[word] != nil
            || centWords.contains(word)
            || clauseBreakWords.contains(word)
            || weekdays[word] != nil
            || dateWords.contains(word)
    }

    /// Currency signs and what they say. A dollar sign with a country's letters names that
    /// country's dollar ("US$", "A$") or the real ("R$").
    static let currencySigns: [String: CurrencyMention] = [
        "€": .code("EUR"), "£": .pound, "$": .dollar,
        "US$": .code("USD"), "R$": .code("BRL"), "CA$": .code("CAD"), "C$": .code("CAD"),
        "AU$": .code("AUD"), "A$": .code("AUD"), "NZ$": .code("NZD"), "HK$": .code("HKD"),
        "S$": .code("SGD"),
    ]

    /// ISO 4217 codes read as currencies when written in capitals after or before an amount
    /// ("100 CHF"). In lower case they could be words ("ron", "cad").
    static let capitalCurrencyCodes: Set<String> = [
        "EUR", "GBP", "USD", "CHF", "CAD", "AUD", "NZD", "JPY", "CNY", "BRL", "SEK", "NOK", "DKK",
        "PLN", "CZK", "HUF", "RON", "BGN", "INR", "ZAR", "MXN", "SGD", "HKD", "AOA", "MZN", "CVE",
        "ILS", "AED", "KRW", "THB", "ISK",
    ]
}
