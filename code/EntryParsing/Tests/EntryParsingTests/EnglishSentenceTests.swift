import EntryParsing
import Foundation
import Testing

/// Whole English sentences: several movements, mixed cues, and the language API.
@Suite(.tags(.english))
struct EnglishSentenceTests {
    @Test(.tags(.brief))
    func readsTheBriefSentenceInEnglish() {
        let entries = EntryParser(language: .english).parse(englishBriefSentence, context: .briefDay)
        #expect(entries.map(\.kind) == [.expense, .expense, .income])
        #expect(entries.map(\.amountMinorUnits) == [4_200, 1_500, 12_000])
        #expect(entries.map(\.currencyCode) == ["EUR", "EUR", "EUR"])
        #expect(entries.map(\.title) == ["Continente", "Dinner with Rita", "Freelancing"])
        #expect(entries.map(\.category) == [.groceries, .restaurants, .freelance])
        #expect(entries.map(\.daysAgo) == [0, 0, 0])
    }

    @Test func readsTheBriefSentenceInPounds() {
        let sentence = "Today I spent 42 pounds at Tesco, paid 15 for dinner with Rita and got 120 from freelancing."
        let entries = EntryParser(language: .english).parse(sentence, context: .londonDay)
        #expect(entries.map(\.currencyCode) == ["GBP", "GBP", "GBP"])
        #expect(entries.map(\.title) == ["Tesco", "Dinner with Rita", "Freelancing"])
        #expect(entries.map(\.kind) == [.expense, .expense, .income])
    }

    @Test("The sentences of the brief for English", arguments: [
        ("spent 7 euros on coffee", EntryKind.expense, Int64(700), "EUR", String?.some("Coffee")),
        ("paid 40 for petrol", .expense, 4_000, "GBP", "Petrol"),
        ("bought groceries for 32.10 at Tesco", .expense, 3_210, "GBP", "Tesco"),
        ("got paid 1,500 today", .income, 150_000, "GBP", nil),
        ("received my salary, 2,450", .income, 245_000, "GBP", "Salary"),
        ("twelve fifty at Pret", .expense, 1_250, "GBP", "Pret"),
        ("twenty-five pounds for the haircut", .expense, 2_500, "GBP", "Haircut"),
        ("£12.50 at Sainsbury's", .expense, 1_250, "GBP", "Sainsbury's"),
        ("$3 for a coffee at Starbucks", .expense, 300, "USD", "Starbucks"),
        ("12 quid at the pub", .expense, 1_200, "GBP", "Pub"),
    ])
    func readsTheBriefSentences(_ text: String, kind: EntryKind, minorUnits: Int64, currency: String, title: String?) throws {
        let entry = try parseSingleEnglish(text)
        #expect(entry.kind == kind)
        #expect(entry.amountMinorUnits == minorUnits)
        #expect(entry.currencyCode == currency)
        #expect(entry.title == title)
    }

    @Test func readsSeveralMovementsWithTheirOwnDetails() {
        let sentence = "Yesterday I bought groceries for 32.10 at Tesco by card and paid 40 for petrol, then got 50 from Mum"
        let entries = EntryParser(language: .english).parse(sentence, context: .londonDay)
        #expect(entries.map(\.kind) == [.expense, .expense, .income])
        #expect(entries.map(\.amountMinorUnits) == [3_210, 4_000, 5_000])
        #expect(entries.map(\.title) == ["Tesco", "Petrol", "Mum"])
        #expect(entries.map(\.paymentMethod) == [.card, nil, nil])
        #expect(entries.map(\.daysAgo) == [1, 1, 1])
    }

    @Test func readsAListWithoutVerbs() {
        let entries = EntryParser(language: .english).parse("Tesco 42, Lidl 15, coffee 3.50", context: .londonDay)
        #expect(entries.map(\.title) == ["Tesco", "Lidl", "Coffee"])
        #expect(entries.map(\.amountMinorUnits) == [4_200, 1_500, 350])
        #expect(entries.allSatisfy { $0.inferredFields.contains(.kind) })
    }

    @Test func readsMixedExpensesAndIncome() {
        let sentence = "paid 20 quid for petrol, 5 for parking and got 30 back from Dave"
        let entries = EntryParser(language: .english).parse(sentence, context: .londonDay)
        #expect(entries.map(\.kind) == [.expense, .expense, .income])
        #expect(entries.map(\.title) == ["Petrol", "Parking", "Dave"])
        #expect(entries.map(\.currencyCode) == ["GBP", "GBP", "GBP"])
    }

    @Test(.tags(.edgeCase), arguments: [
        "got paid",
        "received my salary",
        "spent nothing today",
        "spent 0 on coffee",
        "half a dozen eggs",
    ])
    func sentencesWithoutAnAmountGiveNothing(_ text: String) {
        #expect(EntryParser(language: .english).parse(text, context: .londonDay).isEmpty)
    }

    @Test(.tags(.edgeCase))
    func usDollarsAreNotPaidUs() throws {
        let entry = try parseSingleEnglish("paid US$ 30 for the hotel")
        #expect(entry.kind == .expense)
        #expect(entry.currencyCode == "USD")
        #expect(entry.title == "Hotel")
    }

    @Test(.tags(.edgeCase))
    func aCountBeforeTheAmountIsNotMoney() throws {
        let entry = try parseSingleEnglish("dinner for two 45")
        #expect(entry.amountMinorUnits == 4_500)
    }

    // MARK: The language API

    @Test("The language of a locale", arguments: [
        ("pt_PT", ParsingLanguage.portuguese),
        ("pt_BR", .portuguese),
        ("en_GB", .english),
        ("en_US", .english),
        ("fr_FR", .english),
        ("de", .english),
    ])
    func languageOfLocale(identifier: String, language: ParsingLanguage) {
        #expect(ParsingLanguage(locale: Locale(identifier: identifier)) == language)
        #expect(EntryParser(locale: Locale(identifier: identifier)).language == language)
    }

    @Test("The language of a BCP 47 tag", arguments: [
        ("pt-PT", ParsingLanguage?.some(.portuguese)),
        ("en-GB", .english),
        ("en", .english),
        ("fr", nil),
    ])
    func languageOfTag(tag: String, language: ParsingLanguage?) {
        #expect(ParsingLanguage(languageTag: tag) == language)
    }

    @Test func theDefaultParserStillReadsPortuguese() {
        #expect(EntryParser().language == .portuguese)
        #expect(EntryParser().parse(briefSentence, context: .briefDay) == EntryParser(language: .portuguese).parse(briefSentence, context: .briefDay))
    }

    // MARK: Evidence for the spoken-language decision

    @Test(arguments: [
        ("gastei 7 euros no café ontem", ParsingLanguage.portuguese),
        ("spent 7 euros on coffee yesterday", .english),
        ("gastei 12 pounds no Tesco", .portuguese),
        ("spent 12 pounds at Tesco", .english),
        ("recebi o ordenado, 1480 euros", .portuguese),
        ("got paid 1,500 today", .english),
    ])
    func eachLanguageUnderstandsItsOwnSentencesBetter(_ text: String, language: ParsingLanguage) {
        let own = EntryParser(language: language).evidence(in: text, context: .briefDay)
        let other = EntryParser(language: language == .english ? .portuguese : .english).evidence(in: text, context: .briefDay)
        #expect(own.directionWords > other.directionWords)
        #expect(own.knownWords > other.knownWords)
    }

    @Test(.tags(.edgeCase))
    func aSentenceWithoutWordsOfEitherLanguageIsATie() {
        let portuguese = EntryParser(language: .portuguese).evidence(in: "Uber 12", context: .briefDay)
        let english = EntryParser(language: .english).evidence(in: "Uber 12", context: .briefDay)
        #expect(portuguese == english)
        #expect(english == ParsingEvidence(amounts: 1, directionWords: 0, titles: 1, details: 0, knownWords: 0))
    }
}
