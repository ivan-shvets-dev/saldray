import Foundation
import Testing
@testable import EntryParsing

/// Build 9: currencies said by name. The owner said «gastei 50 kwanzas» and «70 francos suíços»
/// to the voice capture of build 8 and got euros: the Portuguese lexicon knew only euros, pounds,
/// dollars and reais, so any other currency fell back to the ledger's.
@Suite struct SpokenCurrencyNameTests {
    // MARK: Portuguese

    @Test("Portuguese reads currencies said by name", arguments: [
        // The owner's two sentences.
        ("gastei 50 kwanzas no mercado", "AOA", Int64(5_000)),
        // Build 12: how the owner's iPhone transcribed the same sentence on TestFlight 11.
        ("gastei 50 kuanzas no mercado", "AOA", 5_000),
        ("gastei 50 kuanzas angolanos", "AOA", 5_000),
        ("gastei 70 francos suíços no hotel", "CHF", 7_000),
        // Countries where Portuguese is spoken.
        ("paguei 1 kwanza", "AOA", 100),
        ("gastei 1000 escudos no supermercado", "CVE", 100_000),
        ("gastei 1000 escudos cabo-verdianos no táxi", "CVE", 100_000),
        ("paguei 300 meticais no mercado", "MZN", 30_000),
        ("gastei 50 dobras", "STN", 5_000),
        ("gastei 40 reais no restaurante", "BRL", 4_000),
        // Europe.
        ("paguei 20 francos no café", "CHF", 2_000),
        ("gastei 100 coroas suecas no metro", "SEK", 10_000),
        ("gastei 100 coroas norueguesas", "NOK", 10_000),
        ("gastei 100 coroas dinamarquesas", "DKK", 10_000),
        ("gastei 300 coroas checas em Praga", "CZK", 30_000),
        ("gastei 2000 coroas islandesas", "ISK", 2_000),
        ("gastei 50 zlótis no jantar", "PLN", 5_000),
        ("gastei 3000 florins em Budapeste", "HUF", 300_000),
        ("gastei 3000 forints", "HUF", 300_000),
        ("gastei 40 leus", "RON", 4_000),
        ("gastei 10 levs", "BGN", 1_000),
        ("gastei 100 liras turcas", "TRY", 10_000),
        ("gastei 100 liras", "TRY", 10_000),
        ("gastei 20 libras esterlinas", "GBP", 2_000),
        // The rest of the world.
        ("paguei 5000 ienes no hotel", "JPY", 5_000),
        ("gastei 100 yuans", "CNY", 10_000),
        ("gastei 200 rands", "ZAR", 20_000),
        ("gastei 300 bahts", "THB", 30_000),
        ("gastei 500 rupias indianas", "INR", 50_000),
        ("gastei 200 dirhams marroquinos", "MAD", 20_000),
        ("gastei 100 pesos mexicanos", "MXN", 10_000),
        ("gastei 100 pesos argentinos", "ARS", 10_000),
        ("gastei 30 dólares canadianos", "CAD", 3_000),
        ("gastei 30 dólares australianos", "AUD", 3_000),
        ("gastei 30 dólares americanos", "USD", 3_000),
        ("gastei 50 shekels", "ILS", 5_000),
        ("gastei 100 rublos", "RUB", 10_000),
    ])
    func portugueseNames(_ text: String, currency: String, minorUnits: Int64) throws {
        let entry = try parseSingle(text)
        #expect(entry.currencyCode == currency, "«\(text)»")
        #expect(entry.amountMinorUnits == minorUnits, "«\(text)»")
        #expect(!entry.inferredFields.contains(.currency), "«\(text)»: the currency was said")
    }

    @Test("A currency's own name is named; the word after it is part of it", arguments: [
        ("gastei 70 francos suíços no hotel", "suíços"),
        ("gastei 100 coroas suecas no metro", "suecas"),
        ("gastei 30 dólares canadianos no táxi", "canadianos"),
        ("gastei 1000 escudos cabo-verdianos no táxi", "cabo-verdianos"),
    ])
    func qualifierIsNotTheTitle(_ text: String, qualifier: String) throws {
        let entry = try parseSingle(text)
        #expect(entry.title?.localizedCaseInsensitiveContains(qualifier) != true, "«\(text)» → \(String(describing: entry.title))")
    }

    @Test func kwanzasAndFrancsAreNamedNotGuessed() throws {
        let kwanzas = try parseSingle("gastei 50 kwanzas")
        #expect(kwanzas.currencySource == .said(.named))
        let swiss = try parseSingle("gastei 70 francos suíços")
        #expect(swiss.currencySource == .said(.named))
    }

    @Test("A word several currencies share is the ledger's one when it is, else a guess", arguments: [
        ("gastei 100 coroas", "EUR", "SEK"),
        ("gastei 100 coroas", "DKK", "DKK"),
        ("gastei 100 coroas", "NOK", "NOK"),
        ("gastei 100 pesos", "EUR", "MXN"),
        ("gastei 100 pesos", "CLP", "CLP"),
        ("gastei 20 francos", "XOF", "XOF"),
        ("gastei 20 francos", "EUR", "CHF"),
        ("gastei 500 rupias", "EUR", "INR"),
    ])
    func familyWords(_ text: String, ledger: String, currency: String) throws {
        let entry = try parseSingle(text, context: ParsingContext(defaultCurrencyCode: ledger))
        #expect(entry.currencyCode == currency)
        #expect(entry.currencySource == .said(.currencyFamilyWord))
        #expect(entry.currencySource.isOpenToCorrection)
    }

    @Test func aSentenceCanMixNamedCurrencies() {
        let entries = EntryParser().parse("gastei 50 kwanzas no táxi e 20 euros no almoço", context: .briefDay)
        #expect(entries.map(\.currencyCode) == ["AOA", "EUR"])
        let carried = EntryParser().parse("gastei 50 kwanzas no táxi e 30 no almoço", context: .briefDay)
        #expect(carried.map(\.currencyCode) == ["AOA", "AOA"])
    }

    @Test func moneyMentionsCarryTheNamedCurrency() {
        let mentions = EntryParser().moneyMentions(in: "gastei 70 francos suíços no hotel", context: .briefDay)
        #expect(mentions.map(\.currencyCode) == ["CHF"])
        #expect(mentions.first?.text == "70 francos suíços")
    }

    @Test("Words that are not currencies stay out", arguments: [
        "comprei 2 pesos de papel",
        "gastei 20 no Real Madrid",
    ])
    func noFalseCurrency(_ text: String) {
        let entries = EntryParser().parse(text, context: .briefDay)
        #expect(entries.allSatisfy { $0.currencyCode == "EUR" || $0.currencyCode == "MXN" })
    }

    // MARK: English

    @Test("English reads currencies said by name", arguments: [
        ("spent 50 kwanzas at the market", "AOA", Int64(5_000)),
        ("spent 70 swiss francs at the hotel", "CHF", 7_000),
        ("spent 30 canadian dollars on a taxi", "CAD", 3_000),
        ("spent 100 swedish kronor", "SEK", 10_000),
        ("spent 300 czech koruna", "CZK", 30_000),
        ("spent 50 zloty", "PLN", 5_000),
        ("spent 200 rand", "ZAR", 20_000),
        ("spent 100 yuan", "CNY", 10_000),
        ("spent 500 indian rupees", "INR", 50_000),
        ("spent 100 mexican pesos", "MXN", 10_000),
        ("spent 1000 escudos", "CVE", 100_000),
    ])
    func englishNames(_ text: String, currency: String, minorUnits: Int64) throws {
        let entry = try parseSingle(text, language: .english, context: .londonDay)
        #expect(entry.currencyCode == currency, "«\(text)»")
        #expect(entry.amountMinorUnits == minorUnits, "«\(text)»")
    }
}
