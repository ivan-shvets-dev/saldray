import EntryParsing
import Testing

// Argument lists with explicit types: as literals inside `@Test` they take too long to type-check.

/// A sentence, its language, the words of its first amount, its currency and how it was given.
private let wordingCases: [(String, ParsingLanguage, String, String, CurrencySource)] = [
    ("gastei 12 € no almoço", .portuguese, "12 €", "EUR", .said(.named)),
    ("gastei doze euros e cinquenta no almoço", .portuguese, "doze euros e cinquenta", "EUR", .said(.named)),
    ("spent $12 at Starbucks", .english, "$12", "USD", .said(.poundOrDollarSign)),
    ("spent US$ 12 at Starbucks", .english, "US$ 12", "USD", .said(.named)),
    ("spent 12 dollars at Starbucks", .english, "12 dollars", "USD", .said(.poundOrDollarWord)),
    ("spent £12.50 at Tesco", .english, "£12.50", "GBP", .said(.poundOrDollarSign)),
    ("paid 50p for a bag", .english, "50p", "GBP", .said(.poundOrDollarWord)),
]

/// A sentence, the ledger's currency, then the entry's currency and how it was given.
private let bareSignCases: [(String, String, String, CurrencySource)] = [
    ("paid $20 for the taxi", "EUR", "USD", .said(.poundOrDollarSign)),
    ("paid $20 for the taxi", "CAD", "CAD", .said(.poundOrDollarSign)),
    ("paid $20 for the taxi", "USD", "USD", .said(.poundOrDollarSign)),
    ("paid US$ 20 for the taxi", "CAD", "USD", .said(.named)),
    ("paid 20 dollars for the taxi", "EUR", "USD", .said(.poundOrDollarWord)),
]

/// Mentions that suggest nothing for "Gastei 12 no almoço" on a euro ledger.
private let noSuggestionCases: [MoneyMention] = [
    // Another amount.
    MoneyMention(hundredths: 1_500, minorUnits: 1_500, currencyCode: "USD", currencySource: .said(.poundOrDollarSign)),
    // The same currency.
    MoneyMention(hundredths: 1_200, minorUnits: 1_200, currencyCode: "EUR", currencySource: .said(.named)),
    // Carried from an earlier amount, not said with this one.
    MoneyMention(hundredths: 1_200, minorUnits: 1_200, currencyCode: "USD", currencySource: .carried(.poundOrDollarWord)),
    // Assumed: the other transcript said none either.
    MoneyMention(hundredths: 1_200, minorUnits: 1_200, currencyCode: "USD", currencySource: .assumed),
]

/// The money mentions of a sentence: each amount with its currency and how it was said, which
/// voice capture uses to give the on-device model's amounts their currency (spec §1.6 F1), to
/// compare the two transcripts of the same audio (C1) and to doubt a bare "$" (C2).
@Suite(.tags(.currency))
struct MoneyMentionTests {
    // MARK: What a mention holds

    @Test func portugueseMentions() {
        let mentions = EntryParser().moneyMentions(in: "gastei 20 dólares no Starbucks e 5 no metro", context: .briefDay)
        #expect(mentions == [
            MoneyMention(hundredths: 2_000, minorUnits: 2_000, currencyCode: "USD", currencySource: .said(.poundOrDollarWord), text: "20 dólares"),
            MoneyMention(hundredths: 500, minorUnits: 500, currencyCode: "USD", currencySource: .carried(.poundOrDollarWord), text: "5"),
        ])
        #expect(mentions.map(\.isCurrencySaid) == [true, false])
        #expect(mentions.map(\.saidCurrencyCode) == ["USD", nil])
    }

    @Test func anAmountWithoutCurrencyIsAssumed() {
        let mentions = EntryParser().moneyMentions(in: "gastei 12 no almoço", context: .briefDay)
        #expect(mentions == [MoneyMention(hundredths: 1_200, minorUnits: 1_200, currencyCode: "EUR", currencySource: .assumed, text: "12")])
        #expect(mentions.map(\.saidCurrencyCode) == [nil])
    }

    @Test("Mentions say how the currency was written", arguments: wordingCases)
    func mentionWording(_ text: String, language: ParsingLanguage, said: String, currency: String, source: CurrencySource) throws {
        let mention = try #require(EntryParser(language: language).moneyMentions(in: text, context: .briefDay).first)
        #expect(mention.text == said)
        #expect(mention.currencyCode == currency)
        #expect(mention.currencySource == source)
    }

    @Test("Hundredths do not depend on the currency; minor units do", arguments: [
        ("spent 1500 yen on sushi", "EUR", Int64(150_000), Int64(1_500), "JPY"),
        ("spent 12.5 on lunch", "JPY", 1_250, 13, "JPY"),
        ("paid 12.5 for lunch", "KWD", 1_250, 12_500, "KWD"),
        ("spent 12.50 on lunch", "EUR", 1_250, 1_250, "EUR"),
    ])
    func hundredthsAndMinorUnits(_ text: String, ledger: String, hundredths: Int64, minorUnits: Int64, currency: String) throws {
        let mention = try #require(
            EntryParser(language: .english).moneyMentions(in: text, context: ParsingContext(defaultCurrencyCode: ledger)).first
        )
        #expect(mention.hundredths == hundredths)
        #expect(mention.minorUnits == minorUnits)
        #expect(mention.currencyCode == currency)
    }

    @Test("Amounts that round to nothing are left out, as in the amounts list", .tags(.edgeCase))
    func zeroMinorUnitsAreLeftOut() {
        let parser = EntryParser(language: .english)
        let yen = ParsingContext(defaultCurrencyCode: "JPY")
        #expect(parser.moneyMentions(in: "paid 0.40 for a sweet", context: yen).isEmpty)
        #expect(parser.moneyAmounts(in: "paid 0.40 for a sweet", context: yen).isEmpty)
        #expect(EntryParser().moneyMentions(in: "comprei 2 cafés", context: .briefDay).isEmpty)
    }

    // MARK: Agreement with entries and amounts

    @Test("Mentions agree with the amounts list and with the entries", arguments: [
        (briefSentence, ParsingLanguage.portuguese, "EUR"),
        (englishBriefSentence, .english, "GBP"),
        ("gastei 12 euros no Tesco ontem e 20 pounds no Boots", .portuguese, "EUR"),
        ("spent £20 at Tesco and $15 at Target", .english, "GBP"),
        ("gastei 12 no café e 20 libras no Tesco", .portuguese, "USD"),
        ("spent 1000 yen and 12.50 pounds", .english, "GBP"),
        ("spent 12.5 at the station", .english, "JPY"),
        ("gastei EUR 12 no Continente e USD 20 no hotel", .portuguese, "GBP"),
    ])
    func mentionsAgreeWithEntriesAndAmounts(_ text: String, language: ParsingLanguage, ledger: String) {
        let parser = EntryParser(language: language)
        let context = ParsingContext.capture(ledger: ledger)
        let mentions = parser.moneyMentions(in: text, context: context)
        let entries = parser.parse(text, context: context)
        #expect(mentions.map(\.minorUnits) == parser.moneyAmounts(in: text, context: context))
        #expect(mentions.map(\.minorUnits) == entries.map(\.amountMinorUnits))
        #expect(mentions.map(\.hundredths) == entries.map(\.amountHundredths))
        #expect(mentions.map(\.currencyCode) == entries.map(\.currencyCode))
        #expect(mentions.map(\.currencySource) == entries.map(\.currencySource))
        #expect(entries.map { $0.inferredFields.contains(.currency) } == mentions.map(\.currencySource.isAssumed))
    }

    // MARK: F1: the on-device model's amounts take the mentions' currencies

    /// What `EntryInterpreter.merge` does with each amount the model read: claim the mention with
    /// the same minor units, and take its currency.
    private func currencies(ofModelAmounts amounts: [Int64], in mentions: [MoneyMention]) -> [String?] {
        var unclaimed = mentions
        return amounts.map { amount in
            unclaimed.firstIndex { $0.minorUnits == amount }.map { unclaimed.remove(at: $0).currencyCode }
        }
    }

    @Test("Each amount the model read gets the currency said with it, in any order")
    func modelAmountsTakeTheirMentionsCurrency() {
        let mentions = EntryParser().moneyMentions(in: "gastei 20 dólares no Starbucks e 15 euros no táxi", context: .briefDay)
        #expect(currencies(ofModelAmounts: [1_500, 2_000], in: mentions) == ["EUR", "USD"])
        #expect(currencies(ofModelAmounts: [2_000, 1_500], in: mentions) == ["USD", "EUR"])
    }

    @Test("An amount the rules did not split the same way still gets its own currency")
    func modelSplitsDoNotLoseTheCurrency() {
        // The rules read one movement of 12 £ and one of 3 £ (carried); whatever movements the
        // model makes of them, each amount keeps sterling, not the ledger's euros.
        let mentions = EntryParser().moneyMentions(in: "gastei 12 libras no Tesco e 3 no metro", context: .briefDay)
        #expect(currencies(ofModelAmounts: [300, 1_200], in: mentions) == ["GBP", "GBP"])
        #expect(mentions.map(\.currencySource) == [.said(.poundOrDollarWord), .carried(.poundOrDollarWord)])
    }

    @Test("Equal amounts are claimed one at a time")
    func equalAmountsAreClaimedInOrder() {
        let mentions = EntryParser(language: .english).moneyMentions(in: "spent $10 at Target and 10 euros at Lidl", context: .londonDay)
        #expect(currencies(ofModelAmounts: [1_000, 1_000, 1_000], in: mentions) == ["USD", "EUR", nil])
    }

    // MARK: C1: the other transcript of the same audio

    @Test("A bare dollar sign meets a euro sign for the same amount")
    func bareDollarMeetsEuroSign() throws {
        let english = try parseSingleEnglish("I spent $12 on lunch", context: .capture(ledger: "EUR"))
        let portuguese = EntryParser().moneyMentions(in: "Gastei 12 € no almoço", context: .capture(ledger: "EUR"))
        #expect(english.currencyCode == "USD")
        #expect(english.currencySource.isOpenToCorrection)
        let other = try #require(portuguese.first { $0.suggestsOtherCurrency(for: english) })
        #expect(other.currencyCode == "EUR")
        #expect(other.currencySource == .said(.named))
    }

    @Test("A currency named outright is never open to correction")
    func aNamedCurrencyStays() throws {
        let portuguese = try parseSingle("Gastei 12 € no almoço", context: .capture(ledger: "EUR"))
        #expect(portuguese.currencySource.isOpenToCorrection == false)
        let english = try parseSingleEnglish("I spent 12 euros on lunch", context: .capture(ledger: "EUR"))
        #expect(english.currencySource.isOpenToCorrection == false)
    }

    @Test("An assumed currency meets a currency said in the other transcript", arguments: [
        ("I spent 12 dollars on lunch", "USD"),
        ("I spent $12 on lunch", "USD"),
        ("I spent 12 pounds on lunch", "GBP"),
    ])
    func assumedMeetsSaid(_ otherText: String, currency: String) throws {
        let portuguese = try parseSingle("Gastei 12 no almoço", context: .capture(ledger: "EUR"))
        #expect(portuguese.currencySource == .assumed)
        #expect(portuguese.currencySource.isOpenToCorrection)
        let mentions = EntryParser(language: .english).moneyMentions(in: otherText, context: .capture(ledger: "EUR"))
        #expect(mentions.first { $0.suggestsOtherCurrency(for: portuguese) }?.currencyCode == currency)
    }

    @Test("The same amount in yen and in a euro ledger compares by hundredths")
    func yenComparesByHundredths() throws {
        // The Portuguese transcript lost the currency word (since build 9 «ienes» is read as yen,
        // so the sentence leaves it out to keep the case).
        let portuguese = try parseSingle("gastei 1500 no sushi", context: .capture(ledger: "EUR"))
        #expect(portuguese.amountMinorUnits == 150_000)
        let english = EntryParser(language: .english).moneyMentions(in: "spent 1500 yen on sushi", context: .capture(ledger: "EUR"))
        let yen = try #require(english.first)
        #expect(yen.minorUnits == 1_500)
        #expect(yen.suggestsOtherCurrency(for: portuguese))
    }

    @Test("No suggestion without the same amount, a different currency, and one said with it", arguments: noSuggestionCases)
    func noSuggestion(_ mention: MoneyMention) throws {
        let entry = try parseSingle("Gastei 12 no almoço", context: .capture(ledger: "EUR"))
        #expect(mention.suggestsOtherCurrency(for: entry) == false)
    }

    // MARK: C2: a bare dollar sign

    @Test("A bare dollar sign is the ledger's own dollar, else the US dollar", arguments: bareSignCases)
    func bareDollarSign(_ text: String, ledger: String, currency: String, source: CurrencySource) throws {
        let entry = try parseSingleEnglish(text, context: .capture(ledger: ledger))
        #expect(entry.currencyCode == currency)
        #expect(entry.currencySource == source)
        // Said, so never listed as a guess by the parser: the app decides (spec C2).
        #expect(entry.inferredFields.contains(.currency) == false)
    }

    @Test("Portuguese reads the bare sign the same way")
    func portugueseBareDollarSign() throws {
        let entry = try parseSingle("gastei $20 no Uber", context: .capture(ledger: "EUR"))
        #expect(entry.currencyCode == "USD")
        #expect(entry.currencySource == .said(.poundOrDollarSign))
    }
}
