import EntryParsing
import Testing

@Suite(.tags(.english))
struct EnglishPaymentAndTitleTests {
    @Test("Payment methods said in the sentence", arguments: [
        ("paid 15 for dinner by card", PaymentMethodHint.card),
        ("paid 15 for dinner with my card", .card),
        ("paid 15 for dinner with my credit card", .card),
        ("paid 15 for dinner on my Amex", .card),
        ("paid 15 for dinner contactless", .card),
        ("paid 15 for dinner in cash", .cash),
        ("paid 15 for dinner with Apple Pay", .applePay),
        ("paid 15 for dinner by bank transfer", .transfer),
        ("paid 15 for dinner by direct debit", .directDebit),
        ("paid 15 for dinner with my meal card", .mealCard),
        ("paid 15 for dinner with MB WAY", .mbway),
    ])
    func readsPaymentMethod(_ text: String, method: PaymentMethodHint) throws {
        let entry = try parseSingleEnglish(text)
        #expect(entry.paymentMethod == method)
        // The method never ends up in the title, and "meal card" is no restaurant hint.
        #expect(entry.title == "Dinner")
        #expect(entry.category == .restaurants)
    }

    @Test func transferredImpliesATransfer() throws {
        let entry = try parseSingleEnglish("transferred 50 to Rita")
        #expect(entry.paymentMethod == .transfer)
        #expect(entry.kind == .expense)
        #expect(entry.title == "Rita")
    }

    @Test func aCardThatIsBoughtIsNoPaymentMethod() throws {
        let entry = try parseSingleEnglish("bought a birthday card for 3")
        #expect(entry.paymentMethod == nil)
        #expect(entry.title == "Birthday card")
    }

    @Test func cashBackIsMoneyIn() throws {
        let entry = try parseSingleEnglish("got 50 quid cash back")
        #expect(entry.kind == .income)
        #expect(entry.paymentMethod == nil)
        #expect(entry.category == .otherIncome)
    }

    @Test func eachMovementKeepsItsOwnMethod() {
        let entries = EntryParser(language: .english)
            .parse("spent 42 at Tesco by card and 15 on dinner in cash", context: .londonDay)
        #expect(entries.map(\.paymentMethod) == [.card, .cash])
        #expect(entries.map(\.title) == ["Tesco", "Dinner"])
    }

    @Test("Merchant or description", arguments: [
        ("Today I spent 42 pounds at Tesco", "Tesco"),
        ("spent 18.35 at sainsbury's", "Sainsbury's"),
        ("dinner with Rita cost 15", "Dinner with Rita"),
        ("paid 15 for dinner with Rita and Tom", "Dinner with Rita and Tom"),
        ("spent about 20 quid on petrol", "Petrol"),
        ("spent like 20 quid on petrol more or less", "Petrol"),
        ("bought 2 coffees for 6.40", "2 coffees"),
        ("received 20 from Rita", "Rita"),
        ("Rita paid me 20 for dinner", "Dinner"),
        ("paid 12.50 at Mr. Smith's cafe", "Mr. Smith's cafe"),
        ("at the butcher's I paid 23 pounds", "Butcher's"),
        ("dinner for two 45", "Dinner for two"),
        ("paid 9.99 a month for Spotify", "Spotify"),
    ])
    func readsTitle(_ text: String, title: String) throws {
        #expect(try parseSingleEnglish(text).title == title)
    }

    @Test func aKnownMerchantKeepsTheRestAsANote() throws {
        let groceries = try parseSingleEnglish("bought groceries for 32.10 at Tesco")
        #expect(groceries.title == "Tesco")
        #expect(groceries.note == "Groceries")
        #expect(groceries.category == .groceries)
        #expect(groceries.inferredFields.contains(.category) == false)

        let laptop = try parseSingleEnglish("paid 1,234.56 for a new laptop at Currys with my credit card")
        #expect(laptop.title == "Currys")
        #expect(laptop.note == "New laptop")
        #expect(laptop.paymentMethod == .card)
    }

    @Test func noDescriptionGivesNoTitle() throws {
        #expect(try parseSingleEnglish("spent 20 pounds").title == nil)
        #expect(try parseSingleEnglish("yesterday I paid 20 by card").title == nil)
    }

    @Test(.tags(.edgeCase))
    func longDescriptionsAreCut() throws {
        let entry = try parseSingleEnglish("spent 20 pounds on " + String(repeating: "very different things ", count: 8))
        let title = try #require(entry.title)
        #expect(title.count <= 60)
    }
}
