import EntryParsing
import Foundation
import Testing

/// The currency of each amount: the one said, else the one said earlier in the sentence, else the
/// context's default (the device region's, or the ledger's).
@Suite(.tags(.currency))
struct CurrencyTests {
    @Test("Without a spoken currency the amount is in the default currency", arguments: [
        ("GBP", "GBP"),
        ("USD", "USD"),
        ("EUR", "EUR"),
        ("CHF", "CHF"),
        ("gbp", "GBP"),
    ])
    func defaultCurrencyApplies(defaultCode: String, expected: String) throws {
        let context = ParsingContext(today: ParsingDay(year: 2026, month: 11, day: 19), defaultCurrencyCode: defaultCode)
        let entry = try parseSingleEnglish("paid 40 for petrol", context: context)
        #expect(entry.currencyCode == expected)
        #expect(entry.amountMinorUnits == 4_000)
    }

    @Test(.tags(.english), arguments: [
        ("spent 7 euros on coffee", "GBP", "EUR", Int64(700)),
        ("spent €20 at the market", "GBP", "EUR", 2_000),
        ("paid $3 for a coffee", "GBP", "USD", 300),
        ("spent £12.50 at Tesco", "USD", "GBP", 1_250),
        ("spent 12 quid on lunch", "USD", "GBP", 1_200),
        ("spent 5 bucks on coffee", "GBP", "USD", 500),
        ("paid GBP 20 for the taxi", "EUR", "GBP", 2_000),
        ("paid 100 CHF for the hotel", "GBP", "CHF", 10_000),
        ("paid US$ 30 for the hotel", "GBP", "USD", 3_000),
        ("paid 50p for a bag", "EUR", "GBP", 50),
        ("received 1000 yen", "GBP", "JPY", 1_000),
        ("spent 20 pounds sterling on a book", "USD", "GBP", 2_000),
    ])
    func spokenCurrencyWins(_ text: String, defaultCode: String, currency: String, minorUnits: Int64) throws {
        let entry = try parseSingleEnglish(text, context: ParsingContext(defaultCurrencyCode: defaultCode))
        #expect(entry.currencyCode == currency)
        #expect(entry.amountMinorUnits == minorUnits)
    }

    @Test("Pounds and dollars are the region's own when it has one", .tags(.english), arguments: [
        ("spent 5 dollars on coffee", "CAD", "CAD"),
        ("spent $5 on coffee", "AUD", "AUD"),
        ("spent 5 dollars on coffee", "EUR", "USD"),
        ("spent 5 pounds on coffee", "EUR", "GBP"),
        ("spent 5 pounds on coffee", "GBP", "GBP"),
    ])
    func poundsAndDollarsFollowTheRegion(_ text: String, defaultCode: String, currency: String) throws {
        let entry = try parseSingleEnglish(text, context: ParsingContext(defaultCurrencyCode: defaultCode))
        #expect(entry.currencyCode == currency)
    }

    @Test(.tags(.english))
    func aSpokenCurrencyHoldsForTheAmountsAfterIt() {
        let parser = EntryParser(language: .english)
        let euros = parser.parse("spent 20 euros at Continente and 15 at Lidl", context: .londonDay)
        #expect(euros.map(\.currencyCode) == ["EUR", "EUR"])

        let switched = parser.parse("spent £20 at Tesco and $15 at Target", context: .londonDay)
        #expect(switched.map(\.currencyCode) == ["GBP", "USD"])
    }

    @Test("Minor units follow the currency's digits", .tags(.english))
    func minorUnitsFollowTheCurrency() throws {
        let yen = ParsingContext(defaultCurrencyCode: "JPY")
        #expect(try parseSingleEnglish("spent 1000 on lunch", context: yen).amountMinorUnits == 1_000)
        // Yen have no decimals: 12.5 rounds to 13 yen.
        #expect(try parseSingleEnglish("spent 12.5 on lunch", context: yen).amountMinorUnits == 13)
        // The Kuwaiti dinar has three.
        #expect(try parseSingleEnglish("paid 12.5 for lunch", context: ParsingContext(defaultCurrencyCode: "KWD")).amountMinorUnits == 12_500)
        #expect(EntryParser(language: .english).moneyAmounts(in: "spent 1000 yen and 12.50 pounds", context: .londonDay) == [1_000, 1_250])
    }

    @Test(.tags(.edgeCase))
    func theDefaultCodeIsNormalized() {
        #expect(ParsingContext(defaultCurrencyCode: "usd").defaultCurrencyCode == "USD")
        #expect(ParsingContext(defaultCurrencyCode: "pounds").defaultCurrencyCode == "EUR")
        #expect(ParsingContext(defaultCurrencyCode: "").defaultCurrencyCode == "EUR")
        // Source compatible: the old initialiser still means euros.
        #expect(ParsingContext().defaultCurrencyCode == "EUR")
        #expect(ParsingContext(today: ParsingDay(year: 2026, month: 11, day: 19)).defaultCurrencyCode == "EUR")
    }

    @Test("The default currency from a locale's region", arguments: [
        ("en_GB", "GBP"),
        ("en_US", "USD"),
        ("pt_PT", "EUR"),
        ("fr_FR", "EUR"),
        ("en_IE", "EUR"),
        ("ja_JP", "JPY"),
        ("en", "EUR"),
    ])
    func defaultCurrencyFromLocale(identifier: String, currency: String) {
        #expect(ParsingContext(locale: Locale(identifier: identifier)).defaultCurrencyCode == currency)
    }

    // MARK: Portuguese sentences with foreign money

    @Test("Portuguese reads pounds, dollars and their signs", arguments: [
        ("gastei 12 pounds no Tesco", "GBP", Int64(1_200)),
        ("paguei 20 quid no pub", "GBP", 2_000),
        ("gastei 20 libras no Sainsbury's", "GBP", 2_000),
        ("gastei £12,50 no Tesco", "GBP", 1_250),
        ("paguei 50 pence pelo saco", "GBP", 50),
        ("gastei 5 dollars no café", "USD", 500),
        ("paguei 10 bucks no Uber", "USD", 1_000),
        ("paguei 3 dólares por um café", "USD", 300),
        ("gastei $3 num café", "USD", 300),
        ("paguei US$ 30 no hotel", "USD", 3_000),
        ("paguei 30 US$ no hotel", "USD", 3_000),
        ("paguei R$ 40 no restaurante", "BRL", 4_000),
        ("gastei 100 CHF no hotel", "CHF", 10_000),
    ])
    func portugueseReadsForeignMoney(_ text: String, currency: String, minorUnits: Int64) throws {
        let entry = try parseSingle(text)
        #expect(entry.currencyCode == currency)
        #expect(entry.amountMinorUnits == minorUnits)
        #expect(entry.kind == .expense)
    }

    @Test func portugueseUsesTheDefaultCurrencyToo() throws {
        let london = try parseSingle("gastei 20 no café", context: .londonDay)
        #expect(london.currencyCode == "GBP")
        let euros = try parseSingle("gastei 20 euros no café", context: .londonDay)
        #expect(euros.currencyCode == "EUR")
        // Without a context nothing changes: euros, as before.
        #expect(try #require(EntryParser().parse("gastei 20 no café").first).currencyCode == "EUR")
    }

    @Test func aPortugueseSentenceCanMixCurrencies() {
        let entries = EntryParser().parse("gastei 12 euros no Tesco ontem e 20 pounds no Boots", context: .briefDay)
        #expect(entries.map(\.currencyCode) == ["EUR", "GBP"])
        #expect(entries.map(\.category) == [.groceries, .health])
        #expect(entries.map(\.daysAgo) == [1, 1])
    }

    @Test func portugueseMerchantsAbroadHaveCategories() throws {
        #expect(try parseSingle("gastei 30 no Walmart", context: .newYorkDay).category == .groceries)
        #expect(try parseSingle("comprei sapatos na Nike por 89,99").title == "Nike")
        // A surname is not a merchant.
        #expect(try parseSingle("jantar com a Ana Costa 30 euros").title == "Jantar com a Ana Costa")
    }
}
