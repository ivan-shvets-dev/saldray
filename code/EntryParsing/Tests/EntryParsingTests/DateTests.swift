import EntryParsing
import Testing

/// Dates relative to Thursday 19 November 2026.
struct DateTests {
    @Test("Days before today", arguments: [
        ("hoje gastei 10 no café", 0),
        ("esta manhã gastei 10 no café", 0),
        ("ontem gastei 10 no café", 1),
        ("ontem à noite gastei 10 no café", 1),
        ("anteontem gastei 10 no café", 2),
        ("antes de ontem gastei 10 no café", 2),
        ("há 3 dias gastei 10 no café", 3),
        ("há três dias gastei 10 no café", 3),
        ("há uma semana gastei 10 no café", 7),
        ("na sexta gastei 10 no café", 6),
        ("na sexta-feira gastei 10 no café", 6),
        ("na segunda feira gastei 10 no café", 3),
        ("na quinta passada gastei 10 no café", 7),
        ("no dia 15 gastei 10 no café", 4),
        ("no dia 25 gastei 10 no café", 25),
        ("a 19 de outubro gastei 10 no café", 31),
    ])
    func readsDay(_ text: String, daysAgo: Int) throws {
        let entry = try parseSingle(text)
        #expect(entry.daysAgo == daysAgo)
        #expect(entry.amountMinorUnits == 1_000)
        #expect(entry.title == "Café")
    }

    @Test func withoutADayNothingIsAssumed() throws {
        let entry = try parseSingle("gastei 10 no café")
        #expect(entry.daysAgo == nil)
    }

    @Test func weekdaysNeedToday() throws {
        let entry = try parseSingle("na sexta gastei 10 no café", context: ParsingContext())
        #expect(entry.daysAgo == nil)
        #expect(entry.title == "Café")
    }

    @Test func aDayHoldsForTheMovementsAfterIt() {
        let entries = EntryParser().parse("ontem gastei 42 no Continente e hoje paguei 15 do jantar e 5 do café", context: .briefDay)
        #expect(entries.map(\.daysAgo) == [1, 0, 0])
    }

    @Test func aDayAtTheEndHoldsForTheWholeSentence() {
        let entries = EntryParser().parse("gastei 42 no Continente e 15 no Lidl, ontem", context: .briefDay)
        #expect(entries.map(\.daysAgo) == [1, 1])
    }

    @Test func aDayInTheMiddleOnlyHoldsAfterIt() {
        let entries = EntryParser().parse("gastei 42 no Continente e ontem paguei 15 do jantar", context: .briefDay)
        #expect(entries.map(\.daysAgo) == [nil, 1])
    }
}
