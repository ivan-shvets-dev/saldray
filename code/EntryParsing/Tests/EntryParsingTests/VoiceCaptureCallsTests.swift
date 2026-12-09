import EntryParsing
import Testing

/// The calls voice capture makes (`MoneyApp/Features/Capture/Voice/SentenceReader.swift`): a parser
/// per spoken language, the ledger's currency as the default, and amounts in the same minor units
/// as the entries, which the on-device model's reading is checked against.
///
/// Ported from the design sketch's `ParserIntegrationTests` (`_work/intl/voice-sketch`), where they
/// passed against this parser on 24 Nov 2026.
@Suite(.tags(.currency))
struct VoiceCaptureCallsTests {
    /// The entries `SentenceReader.entries(in:today:)` reads: the brief's day, the ledger's currency.
    private func entries(_ text: String, in language: ParsingLanguage, ledger: String) -> [ParsedEntry] {
        let context = ParsingContext(today: ParsingDay(year: 2026, month: 11, day: 19), defaultCurrencyCode: ledger)
        return EntryParser(language: language).parse(text, context: context)
    }

    /// The amounts `SentenceReader.moneyAmounts(in:)` reads: the ledger's currency, no day.
    private func moneyAmounts(_ text: String, in language: ParsingLanguage, ledger: String) -> [Int64] {
        EntryParser(language: language).moneyAmounts(in: text, context: ParsingContext(defaultCurrencyCode: ledger))
    }

    @Test("The app's spoken languages mirror these raw values")
    func languagesKeepTheirRawValues() {
        #expect(ParsingLanguage.allCases.map(\.rawValue) == ["portuguese", "english"])
    }

    @Test("The ledger currency is the default, and entries and amounts agree on minor units", arguments: [
        ("spent 12 at Tesco", ParsingLanguage.english, "GBP", ["GBP"], [Int64(1_200)]),
        ("I spent 12 pounds at Tesco yesterday", .english, "EUR", ["GBP"], [1_200]),
        ("gastei 12 pounds no Tesco", .portuguese, "EUR", ["GBP"], [1_200]),
        ("gastei 12 no café", .portuguese, "EUR", ["EUR"], [1_200]),
        ("gastei 12 dólares no Uber", .portuguese, "EUR", ["USD"], [1_200]),
        ("spent 20 euros at Continente and 15 at Lidl", .english, "GBP", ["EUR", "EUR"], [2_000, 1_500]),
        ("spent 12.5 at the station", .english, "JPY", ["JPY"], [13]),
    ])
    func ledgerCurrencyFlowsThrough(
        _ text: String,
        language: ParsingLanguage,
        ledger: String,
        currencies: [String],
        minorUnits: [Int64]
    ) {
        let read = entries(text, in: language, ledger: ledger)
        #expect(read.map(\.currencyCode) == currencies)
        #expect(read.map(\.amountMinorUnits) == minorUnits)
        #expect(moneyAmounts(text, in: language, ledger: ledger) == minorUnits)
    }

    @Test("The English demo sentence names the ledger's currency, or none", .tags(.english), arguments: [
        ("EUR", "42 euros"),
        ("GBP", "42 pounds"),
        ("USD", "42 dollars"),
        ("CHF", "42"),
    ])
    func englishDemoSentenceReadsThreeMovements(ledger: String, spent: String) {
        let text = "Today I spent \(spent) at the supermarket, paid 15 for dinner with Rita and got 120 from freelance work."
        let read = entries(text, in: .english, ledger: ledger)
        #expect(read.map(\.kind) == [.expense, .expense, .income])
        #expect(read.map(\.amountMinorUnits) == [4_200, 1_500, 12_000])
        #expect(read.map(\.currencyCode) == [ledger, ledger, ledger])
        #expect(read.map(\.daysAgo) == [0, 0, 0])
    }

    @Test("Known words tell a typed sentence's language apart", arguments: [
        ("gastei 12 no café ontem com cartão", ParsingLanguage.portuguese),
        ("spent 12 at Tesco yesterday by card", .english),
    ])
    func knownWordsSeparateTypedSentences(_ text: String, language: ParsingLanguage) {
        let other: ParsingLanguage = language == .portuguese ? .english : .portuguese
        let ours = EntryParser(language: language).evidence(in: text)
        let theirs = EntryParser(language: other).evidence(in: text)
        #expect(ours.knownWords >= theirs.knownWords + 3)
    }
}
