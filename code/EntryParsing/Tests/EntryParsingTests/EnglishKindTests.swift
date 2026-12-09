import EntryParsing
import Testing

@Suite(.tags(.english))
struct EnglishKindTests {
    @Test("Expense verbs and phrases", arguments: [
        "spent 7 euros on coffee",
        "paid 40 for petrol",
        "bought groceries for 32.10 at Tesco",
        "I've just paid twenty quid for petrol",
        "dinner cost 30",
        "lunch was 12",
        "the bill came to 45",
        "got a coffee for 3",
        "gave 5 to a busker",
        "lent Tom 30",
        "transferred 50 to Tom",
        "made a payment of 40 to the council",
        "filled up for 60 at Shell",
        "Tom paid back 20 to the club",
        "it was 15 bucks",
    ])
    func readsExpenses(_ text: String) throws {
        let entry = try parseSingleEnglish(text)
        #expect(entry.kind == .expense)
        #expect(entry.inferredFields.contains(.kind) == false)
    }

    @Test("Income verbs, phrases and nouns", arguments: [
        "got paid 1,500 today",
        "received my salary, 2,450",
        "Tom paid me 20 for the tickets",
        "Tom paid me back 20",
        "got 20 quid from my mum",
        "got £10 back from Sarah",
        "got paid back 15 by Tom",
        "Mum gave me 50 for my birthday",
        "Tom lent me 30",
        "Tom transferred me 30",
        "earned 200 freelancing",
        "made 120 from the side hustle",
        "sold my bike for 200",
        "won 50 on the lottery",
        "was refunded 12 by Amazon",
        "my wages came in, 1,850",
        "my pay came in, 2000",
        "my salary came in 2000",
        "holiday pay was 400",
        "salary 2000",
        "refund 12",
    ])
    func readsIncome(_ text: String) throws {
        let entry = try parseSingleEnglish(text)
        #expect(entry.kind == .income)
        #expect(entry.inferredFields.contains(.kind) == false)
    }

    @Test("A clear income noun outweighs «was» and «got»", arguments: [
        "my salary was 2,000",
        "the refund was 20",
        "my bonus was 500",
        "got my salary, 2,000",
    ])
    func copulaWithAnIncomeNounIsIncome(_ text: String) throws {
        let entry = try parseSingleEnglish(text)
        #expect(entry.kind == .income)
        #expect(entry.inferredFields.contains(.kind) == false)
    }

    @Test func withoutAVerbItIsAGuessedExpense() throws {
        let entry = try parseSingleEnglish("42 at Tesco")
        #expect(entry.kind == .expense)
        #expect(entry.inferredFields.contains(.kind))
    }

    @Test func withoutAVerbAnIncomeCategoryMakesIncome() throws {
        let entry = try parseSingleEnglish("freelance 120")
        #expect(entry.kind == .income)
        #expect(entry.category == .freelance)
        #expect(entry.inferredFields.contains(.kind))
    }

    @Test func applePayIsNotAVerb() throws {
        let entry = try parseSingleEnglish("coffee 3 with Apple Pay")
        #expect(entry.kind == .expense)
        #expect(entry.inferredFields.contains(.kind))
        #expect(entry.paymentMethod == .applePay)
        #expect(entry.title == "Coffee")
    }

    @Test func aVerbHoldsForTheMovementsAfterIt() {
        let parser = EntryParser(language: .english)
        let received = parser.parse("received 120 for the project and 50 from Rita", context: .londonDay)
        #expect(received.map(\.kind) == [.income, .income])

        let spent = parser.parse("spent 42 at Tesco and 15 at Lidl", context: .londonDay)
        #expect(spent.map(\.kind) == [.expense, .expense])
    }

    @Test func eachVerbStartsItsOwnDirection() {
        let entries = EntryParser(language: .english)
            .parse("spent 42 at Tesco, received 120 from a client and paid 15 for dinner", context: .londonDay)
        #expect(entries.map(\.kind) == [.expense, .income, .expense])
    }

    @Test func theIncomeNounHoldsForItsOwnMovementOnly() {
        let entries = EntryParser(language: .english).parse("my salary was 2000 and dinner 15", context: .londonDay)
        #expect(entries.map(\.kind) == [.income, .expense])
    }
}
