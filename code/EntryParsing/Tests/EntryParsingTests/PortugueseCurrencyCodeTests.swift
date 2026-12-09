import EntryParsing
import Testing

/// Portuguese reads an ISO 4217 code in capitals before the number, as English does ("EUR 12",
/// "USD 20"), so a code there no longer falls back to the ledger's currency (spec §1.6 E1).
@Suite(.tags(.currency))
struct PortugueseCurrencyCodeTests {
    @Test("A code in capitals before the number names the currency", arguments: [
        ("gastei EUR 12 no café", "EUR", Int64(1_200)),
        ("paguei USD 20 no hotel", "USD", 2_000),
        ("paguei GBP 12,50 no táxi", "GBP", 1_250),
        ("gastei CHF 100 no hotel", "CHF", 10_000),
        ("paguei BRL 40 no restaurante", "BRL", 4_000),
        ("gastei JPY 1500 no sushi", "JPY", 1_500),
    ])
    func codeBeforeTheNumber(_ text: String, currency: String, minorUnits: Int64) throws {
        // On a dollar ledger, so that falling back to the default would show.
        let entry = try parseSingle(text, context: .newYorkDay)
        #expect(entry.currencyCode == currency)
        #expect(entry.amountMinorUnits == minorUnits)
        #expect(entry.currencySource == .said(.named))
        #expect(entry.kind == .expense)
    }

    @Test func theCodeIsNotATitle() throws {
        let entry = try parseSingle("paguei USD 20 no hotel")
        #expect(entry.title == "Hotel")
        #expect(entry.clause == "paguei USD 20 no hotel")
    }

    @Test func eurBeforeTheNumberIsEurosOnAnyLedger() throws {
        for ledger in ["USD", "GBP", "CHF", "EUR"] {
            let entry = try parseSingle("EUR 12 no almoço", context: .capture(ledger: ledger))
            #expect(entry.currencyCode == "EUR", "ledger \(ledger)")
            #expect(entry.inferredFields.contains(.currency) == false, "ledger \(ledger)")
        }
    }

    @Test func eachAmountCanHaveItsOwnCode() {
        let entries = EntryParser().parse("gastei EUR 12 no Continente e USD 20 no hotel", context: .briefDay)
        #expect(entries.map(\.currencyCode) == ["EUR", "USD"])
        #expect(entries.map(\.amountMinorUnits) == [1_200, 2_000])
        #expect(entries.map(\.title) == ["Continente", "Hotel"])
        #expect(entries.map(\.currencySource) == [.said(.named), .said(.named)])
    }

    @Test("A code after an amount stays that amount's: the next one carries it", .tags(.edgeCase))
    func aCodeIsReadOnce() {
        let entries = EntryParser().parse("gastei 12 EUR 5 no café", context: .newYorkDay)
        #expect(entries.map(\.amountMinorUnits) == [1_200, 500])
        #expect(entries.map(\.currencyCode) == ["EUR", "EUR"])
        #expect(entries.map(\.currencySource) == [.said(.named), .carried(.named)])
    }

    @Test("A code in lower case before the number is not read, as in English", .tags(.edgeCase))
    func lowerCaseCodesBeforeTheNumberAreNotRead() throws {
        let entry = try parseSingle("paguei usd 20 no hotel")
        #expect(entry.currencyCode == "EUR")
        #expect(entry.currencySource == .assumed)
        #expect(EntryParser(language: .english).parse("paid usd 20 for the hotel", context: .briefDay).map(\.currencyCode) == ["EUR"])
    }

    @Test("Codes and signs after the number read as before", arguments: [
        ("gastei 12 EUR no café", "EUR"),
        ("paguei 20 USD no hotel", "USD"),
        ("paguei 30 US$ no hotel", "USD"),
        ("gastei €12 no café", "EUR"),
        ("paguei R$ 40 no restaurante", "BRL"),
    ])
    func otherPlacesStillRead(_ text: String, currency: String) throws {
        #expect(try parseSingle(text, context: .newYorkDay).currencyCode == currency)
    }

    @Test("English reads codes before the number as before", .tags(.english), arguments: [
        ("paid EUR 12 for lunch", "EUR"),
        ("paid USD 20 for the taxi", "USD"),
    ])
    func englishStillReadsCodesFirst(_ text: String, currency: String) throws {
        let entry = try parseSingleEnglish(text, context: .londonDay)
        #expect(entry.currencyCode == currency)
        #expect(entry.currencySource == .said(.named))
    }

    @Test func theAmountsListReadsTheCodeToo() {
        let parser = EntryParser()
        #expect(parser.moneyAmounts(in: "gastei JPY 1500 no sushi", context: .briefDay) == [1_500])
        #expect(parser.moneyMentions(in: "paguei USD 20 no hotel", context: .briefDay).map(\.text) == ["USD 20"])
    }
}
