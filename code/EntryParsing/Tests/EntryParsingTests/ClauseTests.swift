import EntryParsing
import Testing

struct ClauseTests {
    @Test func splitsAtEAndCommas() {
        let entries = EntryParser().parse("gastei 42 no Continente e 15 no Lidl, 4,20 na pastelaria")
        #expect(entries.map(\.amountMinorUnits) == [4_200, 1_500, 420])
        #expect(entries.map(\.title) == ["Continente", "Lidl", "Pastelaria"])
    }

    @Test func splitsWithoutSeparators() {
        let entries = EntryParser().parse("gastei 42 no Continente 15 no Lidl")
        #expect(entries.map(\.amountMinorUnits) == [4_200, 1_500])
        #expect(entries.map(\.title) == ["Continente", "Lidl"])
    }

    @Test func keepsVerbsWithTheirAmount() {
        let entries = EntryParser().parse("gastei 42 no Continente paguei 15 do jantar recebi 120 do freelance")
        #expect(entries.map(\.kind) == [.expense, .expense, .income])
        #expect(entries.map(\.title) == ["Continente", "Jantar", "Freelance"])
    }

    @Test func descriptionsBeforeTheAmountFindTheirMovement() {
        let entries = EntryParser().parse("comprei pão, 3 euros, e leite, 1 euro")
        #expect(entries.map(\.amountMinorUnits) == [300, 100])
        #expect(entries.map(\.title) == ["Pão", "Leite"])
    }

    @Test func detailsJoinTheMovementBeforeThem() {
        let entries = EntryParser().parse("gastei 42 euros, no Continente, com cartão, e ontem 15 no Lidl")
        #expect(entries.map(\.title) == ["Continente", "Lidl"])
        #expect(entries.map(\.paymentMethod) == [.card, nil])
    }

    @Test func eInsideAnAmountDoesNotSplit() {
        let entries = EntryParser().parse("paguei 42 euros e 50 cêntimos no Continente e 3 no café")
        #expect(entries.map(\.amountMinorUnits) == [4_250, 300])
    }

    @Test func eInsideADescriptionDoesNotSplit() throws {
        let entry = try parseSingle("paguei 30 do jantar com a Rita e o Miguel")
        #expect(entry.title == "Jantar com a Rita e o Miguel")
    }

    @Test func movementsWithoutWordsBetweenThem() {
        let entries = EntryParser().parse("recebi 120 e 50")
        #expect(entries.map(\.amountMinorUnits) == [12_000, 5_000])
        #expect(entries.map(\.kind) == [.income, .income])
    }
}
