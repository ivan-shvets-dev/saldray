import EntryParsing
import Testing

/// "Foi" and "foram" only say "it was": a clear income noun decides the direction (finding
/// logic-tests#9). And the operator "NOS" keeps its title although "nos" is a small word the
/// title is trimmed of (finding logic-tests#15).
struct CopulaAndOperatorTests {
    @Test("A clear income noun outweighs «foi»", arguments: [
        "o ordenado foi 1480 euros",
        "o subsídio de natal foi 900 euros",
        "o vencimento foi de 1480",
        "o reembolso do IRS foi de 300 euros",
    ])
    func copulaWithAnIncomeNounIsIncome(_ text: String) throws {
        let entry = try parseSingle(text)
        #expect(entry.kind == .income)
        #expect(entry.inferredFields.contains(.kind) == false)
    }

    @Test("Without a clear income noun «foi» and «foram» still mean spending", arguments: [
        "foram 15 euros de jantar",
        // "Entrada" is a ticket here, not income.
        "a entrada foi 10 euros",
    ])
    func copulaAloneIsAnExpense(_ text: String) throws {
        #expect(try parseSingle(text).kind == .expense)
    }

    @Test func theIncomeNounHoldsForItsOwnMovementOnly() {
        let entries = EntryParser().parse("o ordenado foi 1480 euros e o jantar 15 euros", context: .briefDay)
        #expect(entries.map(\.kind) == [.income, .expense])
    }

    @Test("The operator NOS is the title", arguments: [
        "paguei 30 à NOS",
        "paguei 30 euros na NOS",
        "paguei 30 euros da NOS",
    ])
    func operatorKeepsItsTitle(_ text: String) throws {
        let entry = try parseSingle(text)
        #expect(entry.title == "NOS")
        #expect(entry.category == .telecom)
    }

    @Test(.tags(.edgeCase))
    func lowerCaseNosIsNotTheOperator() throws {
        let entry = try parseSingle("gastei 20 euros nos correios")
        #expect(entry.title == "Correios")
        #expect(entry.category != .telecom)
    }
}
