import EntryParsing
import Testing

/// The voice capture of the design brief: "Percebi 3 movimentos".
@Suite(.tags(.brief))
struct BriefSentenceTests {
    let entries = EntryParser().parse(briefSentence, context: .briefDay)

    @Test func findsThreeMovementsInOrder() {
        #expect(entries.map(\.title) == ["Continente", "Jantar com a Rita", "Freelance"])
    }

    @Test func readsAmountsAndDirections() {
        #expect(entries.map(\.amountMinorUnits) == [4_200, 1_500, 12_000])
        #expect(entries.map(\.kind) == [.expense, .expense, .income])
        #expect(entries.allSatisfy { $0.currencyCode == "EUR" })
    }

    @Test func batchBalanceIsPlus63Euros() {
        let balance = entries.reduce(Int64(0)) { total, entry in
            entry.kind == .income ? total + entry.amountMinorUnits : total - entry.amountMinorUnits
        }
        #expect(balance == 6_300)
    }

    @Test func categoriesComeFromMerchantKeywordAndName() {
        #expect(entries.map(\.category) == [.groceries, .restaurants, .freelance])
        // "Continente" and "jantar" are guesses; "freelance" is the category's own name.
        #expect(entries[0].inferredFields == [.category])
        #expect(entries[1].inferredFields == [.category])
        #expect(entries[2].inferredFields.isEmpty)
    }

    @Test func hojeHoldsForTheWholeSentence() {
        #expect(entries.map(\.daysAgo) == [0, 0, 0])
    }

    @Test func noPaymentMethodIsSaid() {
        #expect(entries.allSatisfy { $0.paymentMethod == nil })
    }

    @Test func keepsTheWordsOfEachMovement() {
        #expect(entries.map(\.clause) == [
            "Hoje gastei 42 euros no Continente",
            "paguei 15 do jantar com a Rita",
            "recebi 120 do freelance",
        ])
    }

    @Test func moneyAmountsListsTheSpokenAmounts() {
        #expect(EntryParser().moneyAmounts(in: briefSentence) == [4_200, 1_500, 12_000])
    }

    @Test(arguments: [
        "Hoje gastei 42 € no Continente, paguei 15 € do jantar com a Rita e recebi 120 € do freelance.",
        "hoje gastei 42 euros no continente paguei 15 do jantar com a rita e recebi 120 do freelance",
        "Hoje gastei quarenta e dois euros no Continente, paguei quinze do jantar com a Rita e recebi cento e vinte do freelance.",
    ])
    func toleratesTranscriptionVariants(_ sentence: String) {
        let variant = EntryParser().parse(sentence, context: .briefDay)
        #expect(variant.map(\.amountMinorUnits) == [4_200, 1_500, 12_000])
        #expect(variant.map(\.kind) == [.expense, .expense, .income])
        #expect(variant.map(\.category) == [.groceries, .restaurants, .freelance])
        #expect(variant.first?.title == "Continente")
    }
}
