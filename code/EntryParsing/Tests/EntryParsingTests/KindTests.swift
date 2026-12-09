import EntryParsing
import Testing

struct KindTests {
    @Test("Income verbs and nouns", arguments: [
        "recebi 120 do freelance",
        "ganhei 50 euros numa aposta",
        "a Rita pagou-me 20 do jantar",
        "a Rita deu-me 20 euros",
        "a Rita me pagou 20 euros",
        "deram me 20 euros de prenda",
        "devolveram-me 12 euros da Fnac",
        "entrou o ordenado, 1480 euros",
        "ordenado 1480",
        "vendi 30 euros no Vinted",
    ])
    func readsIncome(_ text: String) throws {
        let entry = try parseSingle(text)
        #expect(entry.kind == .income)
        #expect(entry.inferredFields.contains(.kind) == false)
    }

    @Test("Expense verbs", arguments: [
        "gastei 42 euros no Continente",
        "paguei 15 do jantar",
        "comprei uns ténis por 60 euros",
        "o jantar custou 15 euros",
        "foram 15 euros de jantar",
        "dei 5 euros ao arrumador",
        "abasteci 45 euros na Galp",
        "pagou 12 no café",
    ])
    func readsExpenses(_ text: String) throws {
        let entry = try parseSingle(text)
        #expect(entry.kind == .expense)
        #expect(entry.inferredFields.contains(.kind) == false)
    }

    @Test func withoutAVerbItIsAGuessedExpense() throws {
        let entry = try parseSingle("42 no Continente")
        #expect(entry.kind == .expense)
        #expect(entry.inferredFields.contains(.kind))
    }

    @Test func withoutAVerbAnIncomeCategoryMakesIncome() throws {
        let entry = try parseSingle("freelance 120")
        #expect(entry.kind == .income)
        #expect(entry.category == .freelance)
        #expect(entry.inferredFields.contains(.kind))
    }

    @Test func aVerbHoldsForTheMovementsAfterIt() {
        let entries = EntryParser().parse("recebi 120 do freelance e 50 da Rita")
        #expect(entries.map(\.kind) == [.income, .income])

        let spent = EntryParser().parse("gastei 42 no Continente e 15 no Lidl")
        #expect(spent.map(\.kind) == [.expense, .expense])
    }

    @Test func eachVerbStartsItsOwnDirection() {
        let entries = EntryParser().parse("gastei 42 no Continente, recebi 120 do freelance e paguei 15 do jantar")
        #expect(entries.map(\.kind) == [.expense, .income, .expense])
    }
}
