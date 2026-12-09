import EntryParsing
import Testing

struct TitleTests {
    @Test("Merchant or description", arguments: [
        ("Hoje gastei 42 euros no Continente", "Continente"),
        ("gastei 18,35 no pingo doce", "Pingo Doce"),
        ("o jantar com a Rita custou 15", "Jantar com a Rita"),
        ("paguei 15 do jantar com a Rita e o João", "Jantar com a Rita e o João"),
        ("gastei uns 20 euros em gasolina", "Gasolina"),
        ("gastei cerca de 20 euros em gasolina", "Gasolina"),
        ("comprei 2 cafés por 3 euros", "2 cafés"),
        ("recebi 20 da Rita", "Rita"),
        ("a Rita pagou-me 20 do jantar", "Jantar"),
        ("paguei 12,50 no café do Sr. Joaquim", "Café do Sr. Joaquim"),
        ("no talho paguei 23 euros", "Talho"),
    ])
    func readsTitle(_ text: String, title: String) throws {
        let entry = try parseSingle(text)
        #expect(entry.title == title)
    }

    @Test func noDescriptionGivesNoTitle() throws {
        #expect(try parseSingle("gastei 20 euros").title == nil)
        #expect(try parseSingle("ontem paguei 20 com cartão").title == nil)
    }

    @Test func aKnownMerchantKeepsTheRestAsANote() throws {
        let entry = try parseSingle("gastei 30 no Continente em fruta e peixe")
        #expect(entry.title == "Continente")
        #expect(entry.note == "Fruta e peixe")

        let shirt = try parseSingle("comprei uma camisola na Zara por 31,50")
        #expect(shirt.title == "Zara")
        #expect(shirt.note == "Camisola")
    }

    @Test(.tags(.edgeCase))
    func longDescriptionsAreCut() throws {
        let entry = try parseSingle("gastei 20 euros em " + String(repeating: "coisas muito diferentes ", count: 8))
        let title = try #require(entry.title)
        #expect(title.count <= 60)
    }
}
