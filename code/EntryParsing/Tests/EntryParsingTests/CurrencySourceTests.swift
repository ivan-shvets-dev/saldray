import EntryParsing
import Foundation
import Testing

// Argument lists with explicit types: as literals inside `@Test` they take too long to type-check.

/// Portuguese sentences, said in Portugal: the currencies and how they were given.
private let portugueseSourceCases: [(String, [String], [CurrencySource])] = [
    ("gastei 12 no almoço", ["EUR"], [.assumed]),
    ("gastei 12 euros no almoço", ["EUR"], [.said(.named)]),
    ("gastei 12 € no almoço", ["EUR"], [.said(.named)]),
    ("gastei 20 euros no Continente e 15 no Lidl", ["EUR", "EUR"], [.said(.named), .carried(.named)]),
    ("gastei 20 dólares no Starbucks", ["USD"], [.said(.poundOrDollarWord)]),
    ("gastei $20 no Starbucks", ["USD"], [.said(.poundOrDollarSign)]),
    ("gastei 12 libras no Tesco e 3 no metro", ["GBP", "GBP"], [.said(.poundOrDollarWord), .carried(.poundOrDollarWord)]),
    ("gastei 30 paus no jantar", ["EUR"], [.said(.localSlang)]),
    ("paguei US$ 30 no hotel", ["USD"], [.said(.named)]),
]

/// English sentences, said in the United Kingdom: the currencies and how they were given.
private let englishSourceCases: [(String, [String], [CurrencySource])] = [
    ("spent 12 at Tesco", ["GBP"], [.assumed]),
    ("spent 12 pounds at Tesco", ["GBP"], [.said(.poundOrDollarWord)]),
    ("spent £12 at Tesco", ["GBP"], [.said(.poundOrDollarSign)]),
    ("paid 50p for a bag", ["GBP"], [.said(.poundOrDollarWord)]),
    ("paid GBP 20 for the taxi", ["GBP"], [.said(.named)]),
    ("spent 20 euros at Continente and 15 at Lidl", ["EUR", "EUR"], [.said(.named), .carried(.named)]),
    ("spent $20 at Starbucks and 5 at Target", ["USD", "USD"], [.said(.poundOrDollarSign), .carried(.poundOrDollarSign)]),
    ("spent £20 at Tesco and $15 at Target", ["GBP", "USD"], [.said(.poundOrDollarSign), .said(.poundOrDollarSign)]),
]

/// A currency, minor units, and the hundredths an entry built by hand works out.
private let handMadeHundredthsCases: [(String, Int64, Int64)] = [
    ("JPY", 1_500, 150_000),
    ("KWD", 12_500, 1_250),
    ("CLF", 125_000, 1_250),
    ("EUR", 1_250, 1_250),
    ("jpy", 15, 1_500),
    ("JPY", .max, .max),
    ("JPY", .min, .min),
]

/// A source, then whether it is said, assumed, its wording and whether it is open to correction.
private let sourcePropertyCases: [(CurrencySource, Bool, Bool, CurrencyWording?, Bool)] = [
    (.assumed, false, true, nil, true),
    (.said(.named), true, false, .named, false),
    (.said(.poundOrDollarWord), true, false, .poundOrDollarWord, true),
    (.said(.poundOrDollarSign), true, false, .poundOrDollarSign, true),
    (.said(.localSlang), true, false, .localSlang, false),
    (.carried(.named), false, false, .named, false),
    (.carried(.poundOrDollarSign), false, false, .poundOrDollarSign, true),
]

/// How each entry's currency was given (said, carried or assumed, and in which words), and the
/// assumed currency listed among the guesses when the context asks for it (spec §1.6 B2).
@Suite(.tags(.currency))
struct CurrencySourceTests {
    // MARK: Said, carried, assumed

    @Test("Portuguese: said, carried or assumed", arguments: portugueseSourceCases)
    func portugueseSources(_ text: String, currencies: [String], sources: [CurrencySource]) {
        let entries = EntryParser().parse(text, context: .briefDay)
        #expect(entries.map(\.currencyCode) == currencies)
        #expect(entries.map(\.currencySource) == sources)
    }

    @Test("English: said, carried or assumed", .tags(.english), arguments: englishSourceCases)
    func englishSources(_ text: String, currencies: [String], sources: [CurrencySource]) {
        let entries = EntryParser(language: .english).parse(text, context: .londonDay)
        #expect(entries.map(\.currencyCode) == currencies)
        #expect(entries.map(\.currencySource) == sources)
    }

    @Test("A currency said later does not reach back to an earlier amount")
    func aLaterCurrencyLeavesEarlierAmountsAssumed() {
        let entries = EntryParser().parse("gastei 12 no café e 20 libras no Tesco", context: .briefDay)
        #expect(entries.map(\.currencyCode) == ["EUR", "GBP"])
        #expect(entries.map(\.currencySource) == [.assumed, .said(.poundOrDollarWord)])
    }

    // MARK: EntryField.currency

    @Test("Portuguese: only an assumed currency is a guess", arguments: [
        ("paguei 15 do jantar", "EUR", true),
        ("gastei 20 no arrumador", "USD", true),
        ("paguei 15 euros do jantar", "USD", false),
        ("gastei 20 dólares no Starbucks", "EUR", false),
        ("gastei $20 no Starbucks", "EUR", false),
        ("gastei 30 paus no jantar", "EUR", false),
    ])
    func portugueseAssumedCurrencyIsInferred(_ text: String, ledger: String, inferred: Bool) throws {
        let entry = try parseSingle(text, context: .capture(ledger: ledger))
        #expect(entry.inferredFields.contains(.currency) == inferred)
        #expect(entry.currencySource.isAssumed == inferred)
    }

    @Test("English: only an assumed currency is a guess", .tags(.english), arguments: [
        ("spent 12 at Tesco", "GBP", true),
        ("tipped the waiter 5", "USD", true),
        ("spent 12 quid at Tesco", "EUR", false),
        ("spent $12 at Starbucks", "EUR", false),
        ("paid 100 CHF for the hotel", "EUR", false),
    ])
    func englishAssumedCurrencyIsInferred(_ text: String, ledger: String, inferred: Bool) throws {
        let entry = try parseSingleEnglish(text, context: .capture(ledger: ledger))
        #expect(entry.inferredFields.contains(.currency) == inferred)
        #expect(entry.currencySource.isAssumed == inferred)
    }

    @Test func theCurrencyGuessSitsWithTheOtherGuesses() throws {
        let context = ParsingContext.capture(ledger: "EUR")
        // "jantar" makes restaurants a guess; nothing says the currency.
        #expect(try parseSingle("paguei 15 do jantar", context: context).inferredFields == [.category, .currency])
        #expect(try parseSingle("gastei 20 no arrumador", context: context).inferredFields == [.currency])
        #expect(try parseSingleEnglish("tipped the waiter 5", context: context).inferredFields == [.currency])
    }

    @Test("A carried currency is not a guess")
    func aCarriedCurrencyIsNotInferred() {
        let entries = EntryParser().parse(briefSentence, context: .capture(ledger: "USD"))
        #expect(entries.map(\.currencyCode) == ["EUR", "EUR", "EUR"])
        #expect(entries.map(\.currencySource) == [.said(.named), .carried(.named), .carried(.named)])
        #expect(entries.map(\.inferredFields) == [[.category], [.category], []])

        let english = EntryParser(language: .english).parse(englishBriefSentence, context: .capture(ledger: "GBP"))
        #expect(english.map(\.currencyCode) == ["EUR", "EUR", "EUR"])
        #expect(english.allSatisfy { $0.inferredFields.contains(.currency) == false })
    }

    @Test("Every amount of a sentence that names no currency is a guess", .tags(.english))
    func aSentenceWithoutCurrencyMarksEveryAmount() {
        let text = "Today I spent 42 at the supermarket, paid 15 for dinner with Rita and got 120 from freelance work."
        let entries = EntryParser(language: .english).parse(text, context: .capture(ledger: "CHF"))
        #expect(entries.map(\.currencyCode) == ["CHF", "CHF", "CHF"])
        #expect(entries.allSatisfy { $0.inferredFields.contains(.currency) })
        #expect(entries.allSatisfy { $0.currencySource == .assumed })
    }

    @Test("Without the context's flag nothing new is listed, but the source still says assumed")
    func withoutTheFlagInferredFieldsAreUnchanged() throws {
        let plain = ParsingContext(today: ParsingDay(year: 2026, month: 11, day: 19), defaultCurrencyCode: "USD")
        #expect(plain.marksDefaultCurrencyAsInferred == false)
        let entry = try parseSingle("gastei 20 no arrumador", context: plain)
        #expect(entry.inferredFields.isEmpty)
        #expect(entry.currencySource == .assumed)
        #expect(entry.currencyCode == "USD")
    }

    // MARK: Hundredths

    @Test("Entries keep the amount as said, whatever the currency's digits", arguments: [
        ("spent 12.5 on lunch", "JPY", Int64(13), Int64(1_250)),
        ("spent 1500 yen on sushi", "EUR", 1_500, 150_000),
        ("paid 12.5 for lunch", "KWD", 12_500, 1_250),
        ("spent 12.50 on lunch", "GBP", 1_250, 1_250),
    ])
    func entriesKeepHundredths(_ text: String, ledger: String, minorUnits: Int64, hundredths: Int64) throws {
        let entry = try parseSingleEnglish(text, context: ParsingContext(defaultCurrencyCode: ledger))
        #expect(entry.amountMinorUnits == minorUnits)
        #expect(entry.amountHundredths == hundredths)
    }

    // MARK: The types

    @Test("What a source says about itself", arguments: sourcePropertyCases)
    func sourceProperties(_ source: CurrencySource, isSaid: Bool, isAssumed: Bool, wording: CurrencyWording?, isOpen: Bool) {
        #expect(source.isSaid == isSaid)
        #expect(source.isAssumed == isAssumed)
        #expect(source.wording == wording)
        #expect(source.isOpenToCorrection == isOpen)
    }

    @Test("Sources survive encoding", arguments: [
        .assumed, .said(.named), .said(.poundOrDollarSign), .carried(.poundOrDollarWord), .said(.localSlang),
    ] as [CurrencySource])
    func sourcesRoundTrip(_ source: CurrencySource) throws {
        let data = try JSONEncoder().encode(source)
        #expect(try JSONDecoder().decode(CurrencySource.self, from: data) == source)
    }

    @Test func theNewFieldComesLastWithItsOwnName() {
        #expect(EntryField.allCases.map(\.rawValue) == ["kind", "title", "category", "paymentMethod", "date", "currency"])
        #expect(CurrencyWording.allCases.map(\.rawValue) == ["named", "poundOrDollarWord", "poundOrDollarSign", "localSlang", "currencyFamilyWord"])
    }

    @Test func theFlagIsPartOfTheContext() {
        let marked = ParsingContext(defaultCurrencyCode: "usd", marksDefaultCurrencyAsInferred: true)
        #expect(marked.defaultCurrencyCode == "USD")
        #expect(marked.marksDefaultCurrencyAsInferred)
        #expect(marked != ParsingContext(defaultCurrencyCode: "USD"))
        var plain = ParsingContext(defaultCurrencyCode: "USD")
        plain.marksDefaultCurrencyAsInferred = true
        #expect(plain == marked)
    }

    // MARK: Entries built by hand

    @Test("Entries built by hand state their currency, unless it is listed as a guess")
    func handMadeEntriesDeriveTheirSource() {
        let stated = ParsedEntry(kind: .expense, amountMinorUnits: 1_200)
        #expect(stated.currencySource == .said(.named))
        #expect(stated.amountHundredths == 1_200)

        let guessed = ParsedEntry(kind: .expense, amountMinorUnits: 1_200, currencyCode: "USD", inferredFields: [.currency])
        #expect(guessed.currencySource == .assumed)

        let given = ParsedEntry(
            kind: .expense,
            amountMinorUnits: 13,
            currencyCode: "JPY",
            currencySource: .carried(.named),
            amountHundredths: 1_250
        )
        #expect(given.currencySource == .carried(.named))
        #expect(given.amountHundredths == 1_250)
    }

    @Test("Hand-made hundredths follow the currency's digits", .tags(.edgeCase), arguments: handMadeHundredthsCases)
    func handMadeHundredths(currency: String, minorUnits: Int64, hundredths: Int64) {
        let entry = ParsedEntry(kind: .expense, amountMinorUnits: minorUnits, currencyCode: currency)
        #expect(entry.amountHundredths == hundredths)
    }
}
