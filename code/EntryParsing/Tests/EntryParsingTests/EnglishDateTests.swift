import EntryParsing
import Testing

/// English dates relative to Thursday 19 November 2026.
@Suite(.tags(.english))
struct EnglishDateTests {
    @Test("Days before today", arguments: [
        ("today I spent 10 on coffee", 0),
        ("this morning I spent 10 on coffee", 0),
        ("tonight I spent 10 on coffee", 0),
        ("yesterday I spent 10 on coffee", 1),
        ("yesterday evening I spent 10 on coffee", 1),
        ("last night I spent 10 on coffee", 1),
        ("the day before yesterday I spent 10 on coffee", 2),
        ("3 days ago I spent 10 on coffee", 3),
        ("three days ago I spent 10 on coffee", 3),
        ("a couple of days ago I spent 10 on coffee", 2),
        ("a week ago I spent 10 on coffee", 7),
        ("two weeks ago I spent 10 on coffee", 14),
        ("on Friday I spent 10 on coffee", 6),
        ("on Monday I spent 10 on coffee", 3),
        ("last Monday I spent 10 on coffee", 3),
        ("on Monday night I spent 10 on coffee", 3),
        ("on Thursday I spent 10 on coffee", 0),
        ("last Thursday I spent 10 on coffee", 7),
        ("on the 15th I spent 10 on coffee", 4),
        ("on the 25th I spent 10 on coffee", 25),
        ("on the third I spent 10 on coffee", 16),
        ("on 3 November I spent 10 on coffee", 16),
        ("on the 3rd of November I spent 10 on coffee", 16),
        ("November 3rd I spent 10 on coffee", 16),
        ("on November the third I spent 10 on coffee", 16),
        ("Nov 3 I spent 10 on coffee", 16),
        ("on November 3, 2026 I spent 10 on coffee", 16),
        ("on 19 October I spent 10 on coffee", 31),
        ("on 3 December I spent 10 on coffee", 351),
    ])
    func readsDay(_ text: String, daysAgo: Int) throws {
        let entry = try parseSingleEnglish(text)
        #expect(entry.daysAgo == daysAgo)
        #expect(entry.amountMinorUnits == 1_000)
        #expect(entry.title == "Coffee")
    }

    @Test("A month and day before today's date this year", arguments: [
        "December 3rd I spent 10 on coffee",
        "on the 3rd of December I spent 10 on coffee",
        "on 3 Dec I spent 10 on coffee",
        "on December 3 I spent 10 on coffee",
    ])
    func readsMonthDays(_ text: String) throws {
        let entry = try parseSingleEnglish(text, context: .decemberDay)
        #expect(entry.daysAgo == 7)
        #expect(entry.title == "Coffee")
    }

    @Test func spelledOrdinalsAfterTheMonth() throws {
        let twentyFirst = try parseSingleEnglish("on November twenty-first I spent 10 on coffee", context: .decemberDay)
        #expect(twentyFirst.daysAgo == 19)
        let spaced = try parseSingleEnglish("on November twenty first I spent 10 on coffee", context: .decemberDay)
        #expect(spaced.daysAgo == 19)
        #expect(spaced.amountMinorUnits == 1_000)
    }

    @Test func withoutADayNothingIsAssumed() throws {
        #expect(try parseSingleEnglish("spent 10 on coffee").daysAgo == nil)
    }

    @Test func timesAreNotDays() throws {
        let entry = try parseSingleEnglish("at 6pm I spent 10 on coffee")
        #expect(entry.daysAgo == nil)
        #expect(entry.title == "Coffee")
    }

    @Test func weekdaysNeedToday() throws {
        let entry = try parseSingleEnglish("on Friday I spent 10 on coffee", context: ParsingContext(defaultCurrencyCode: "GBP"))
        #expect(entry.daysAgo == nil)
        #expect(entry.title == "Coffee")
    }

    @Test func aDayHoldsForTheMovementsAfterIt() {
        let entries = EntryParser(language: .english)
            .parse("yesterday I spent 42 at Tesco and today paid 15 for lunch and 5 for coffee", context: .londonDay)
        #expect(entries.map(\.daysAgo) == [1, 0, 0])
    }

    @Test func aDayAtTheEndHoldsForTheWholeSentence() {
        let entries = EntryParser(language: .english).parse("spent 42 at Tesco and 15 at Lidl yesterday", context: .londonDay)
        #expect(entries.map(\.daysAgo) == [1, 1])
    }

    @Test func aDayInTheMiddleOnlyHoldsAfterIt() {
        let entries = EntryParser(language: .english).parse("spent 42 at Tesco and yesterday paid 15 for dinner", context: .londonDay)
        #expect(entries.map(\.daysAgo) == [nil, 1])
    }
}
