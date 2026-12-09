import EntryParsing
import Testing

struct PaymentMethodTests {
    @Test("Payment methods said in the sentence", arguments: [
        ("paguei 15 do jantar com MB WAY", PaymentMethodHint.mbway),
        ("paguei 15 do jantar por mbway", .mbway),
        ("paguei 15 do jantar com MB Way", .mbway),
        ("paguei 15 do jantar com cartão", .card),
        ("paguei 15 do jantar com o cartão de crédito", .card),
        ("paguei 15 do jantar em dinheiro", .cash),
        ("paguei 15 do jantar em numerário", .cash),
        ("paguei 15 do jantar com o cartão refeição", .mealCard),
        ("paguei 15 do jantar com cartão de refeição", .mealCard),
        ("paguei 15 do jantar por transferência", .transfer),
        ("paguei 15 do jantar no Multibanco", .multibanco),
        ("paguei 15 do jantar com Apple Pay", .applePay),
        ("paguei 15 do jantar por débito direto", .directDebit),
    ])
    func readsPaymentMethod(_ text: String, method: PaymentMethodHint) throws {
        let entry = try parseSingle(text)
        #expect(entry.paymentMethod == method)
        // The method never ends up in the title, and "cartão refeição" is no restaurant hint.
        #expect(entry.title == "Jantar")
        #expect(entry.category == .restaurants)
    }

    @Test func transferiImpliesATransfer() throws {
        let entry = try parseSingle("transferi 50 euros para a Rita")
        #expect(entry.paymentMethod == .transfer)
        #expect(entry.kind == .expense)
        #expect(entry.title == "Rita")
    }

    @Test func methodInTheMiddleKeepsTheTitle() throws {
        let entry = try parseSingle("paguei 15 com MB WAY do jantar com a Rita")
        #expect(entry.paymentMethod == .mbway)
        #expect(entry.title == "Jantar com a Rita")
    }

    @Test func comAPersonIsNotAPaymentMethod() throws {
        let entry = try parseSingle("paguei 15 do jantar com a Rita")
        #expect(entry.paymentMethod == nil)
    }

    @Test func eachMovementKeepsItsOwnMethod() {
        let entries = EntryParser().parse("gastei 42 no Continente com cartão e 15 do jantar com MB WAY")
        #expect(entries.map(\.paymentMethod) == [.card, .mbway])
        #expect(entries.map(\.title) == ["Continente", "Jantar"])
    }

    @Test func aMethodSaidAfterwardsJoinsThePreviousMovement() {
        let entries = EntryParser().parse("gastei 42 no Continente, com cartão, e recebi 120 do freelance")
        #expect(entries.map(\.paymentMethod) == [.card, nil])
    }
}
