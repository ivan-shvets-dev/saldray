import EntryParsing
import Testing

struct AmountTests {
    @Test("Amounts in digits, words and with a decimal comma", arguments: [
        ("gastei 42 euros no Continente", Int64(4_200)),
        ("gastei 42€ no Continente", 4_200),
        ("gastei € 42 no Continente", 4_200),
        ("paguei 12,50 no café", 1_250),
        ("paguei 12,5 no café", 1_250),
        ("paguei 42.50 no café", 4_250),
        ("paguei 0,80 de uma bica", 80),
        ("recebi 1.480,00 de ordenado", 148_000),
        ("recebi 1480 de ordenado", 148_000),
        ("recebi 1.480 de ordenado", 148_000),
        ("recebi 12 480 euros", 1_248_000),
        ("recebi 12\u{00A0}480,00\u{00A0}€", 1_248_000),
        ("paguei 42 euros e 50 cêntimos no Continente", 4_250),
        ("paguei 42 e 50 cêntimos no Continente", 4_250),
        ("paguei 50 cêntimos de pão", 50),
        ("gastei dois euros e meio no café", 250),
        ("gastei doze e cinquenta no almoço", 1_250),
        ("gastei dez e cinco no talho", 1_005),
        ("gastei quarenta e dois euros no Continente", 4_200),
        ("recebi mil e quinhentos euros de ordenado", 150_000),
        ("recebi cento e vinte do freelance", 12_000),
        ("paguei vinte e cinco euros no ginásio", 2_500),
        ("paguei um euro no café", 100),
        ("paguei 12,505 no café", 1_251),
    ])
    func readsAmount(_ text: String, cents: Int64) throws {
        let entry = try parseSingle(text)
        #expect(entry.amountMinorUnits == cents)
    }

    @Test func eurosAndCentsAtTheEndOfTheSentence() throws {
        let entry = try parseSingle("No talho paguei 23 euros e 40.")
        #expect(entry.amountMinorUnits == 2_340)
    }

    @Test("Euros and cents joined by «e», with more words after them", arguments: [
        ("paguei dois euros e cinquenta no café", Int64(250), "Café"),
        ("paguei 2 euros e 50 no café", 250, "Café"),
        ("paguei 2 € e 50 no café", 250, "Café"),
        ("gastei doze euros e cinquenta no almoço", 1_250, "Almoço"),
        ("paguei um euro e vinte por um café", 120, "Café"),
        ("gastei 12 e 50 no almoço", 1_250, "Almoço"),
    ])
    func readsEurosAndCentsBeforeADescription(_ text: String, cents: Int64, title: String) throws {
        let entry = try parseSingle(text)
        #expect(entry.amountMinorUnits == cents)
        #expect(entry.title == title)
        // The on-device model's reading is checked against these amounts.
        #expect(EntryParser().moneyAmounts(in: text) == [cents])
    }

    @Test func aSecondCurrencyWordMakesASecondAmount() {
        let entries = EntryParser().parse("gastei 42 euros e 15 euros no Lidl")
        #expect(entries.map(\.amountMinorUnits) == [4_200, 1_500])
        #expect(entries.map(\.title) == [nil, "Lidl"])
    }

    @Test("Counts are not money", arguments: [
        ("comprei 2 cafés por 3 euros", Int64(300)),
        ("paguei 1,20 por 1 café", 120),
        ("comprei 3 bilhetes de cinema por 21 euros", 2_100),
        ("paguei 18 euros por uma pizza", 1_800),
        ("paguei 2 euros e 3 cafés", 200),
    ])
    func ignoresCounts(_ text: String, cents: Int64) throws {
        let entry = try parseSingle(text)
        #expect(entry.amountMinorUnits == cents)
    }

    @Test("Days, times and years are not money", arguments: [
        "No dia 15 paguei 30 euros no ginásio",
        "A 19 de novembro de 2026 paguei 30 euros no ginásio",
        "Às 18:40 paguei 30 euros no ginásio",
        "Às 18h paguei 30 euros no ginásio",
        "Há 3 dias paguei 30 euros no ginásio",
        "paguei 30 euros e 40 minutos de estacionamento",
    ])
    func ignoresDatesAndTimes(_ text: String) throws {
        let entry = try parseSingle(text)
        #expect(entry.amountMinorUnits == 3_000)
    }

    @Test("Shorthand without a verb or a currency", arguments: [
        ("42 continente", Int64(4_200), "Continente"),
        ("jantar 15", 1_500, "Jantar"),
        ("Pingo Doce 18,35", 1_835, "Pingo Doce"),
    ])
    func readsShorthand(_ text: String, cents: Int64, title: String) throws {
        let entry = try parseSingle(text)
        #expect(entry.amountMinorUnits == cents)
        #expect(entry.title == title)
        #expect(entry.kind == .expense)
        #expect(entry.inferredFields.contains(.kind))
    }

    @Test(.tags(.edgeCase))
    func rejectsAbsurdAmounts() {
        #expect(EntryParser().parse("gastei 99999999999 euros").isEmpty)
    }

    @Test(.tags(.edgeCase), arguments: ["", "olá", "gastei muito no Continente", "comprei 2 cafés", "uma pizza"])
    func findsNothingWithoutMoney(_ text: String) {
        #expect(EntryParser().parse(text).isEmpty)
    }
}
