import EntryParsing
import Testing

@Suite(.tags(.english))
struct EnglishAmountTests {
    @Test("Amounts in digits, with symbols and in English number formats", arguments: [
        ("spent 42 pounds at Tesco", Int64(4_200)),
        ("spent £12.50 at Tesco", 1_250),
        ("spent £ 12.50 at Tesco", 1_250),
        ("paid $3 for a coffee", 300),
        ("paid €5 for a coffee", 500),
        ("spent 12 quid on lunch", 1_200),
        ("paid 1,234.56 for a laptop", 123_456),
        ("paid 1,250 for the rent", 125_000),
        ("paid 1,250,000 for the house", 125_000_000),
        ("paid 0.80 for a banana", 80),
        ("paid 12,50 for lunch", 1_250),
        ("paid 1480,00 for the flights", 148_000),
        ("paid 1.480 for parking", 148),
        ("paid 12.505 for lunch", 1_251),
        ("spent 2 grand on a holiday", 200_000),
        ("spent 1.5k on a holiday", 150_000),
        ("paid 50p for a carrier bag", 50),
        ("paid 50 pence for a carrier bag", 50),
        ("paid 99 cents for an app", 99),
        ("paid a fiver for the car park", 500),
        ("paid a tenner for the taxi", 1_000),
        ("paid GBP 20 for the taxi", 2_000),
    ])
    func readsDigits(_ text: String, minorUnits: Int64) throws {
        #expect(try parseSingleEnglish(text).amountMinorUnits == minorUnits)
    }

    @Test("Amounts in words", arguments: [
        ("spent twenty-five pounds at the pub", Int64(2_500)),
        ("spent twenty five pounds at the pub", 2_500),
        ("spent forty-two quid at Tesco", 4_200),
        ("spent twelve fifty at Pret", 1_250),
        ("spent four ninety-nine on a sandwich", 499),
        ("spent one fifty on a croissant", 150),
        ("spent two pounds fifty on a coffee", 250),
        ("spent a pound fifty on milk", 150),
        ("spent a hundred at Asda", 10_000),
        ("spent a hundred and twenty pounds on the electric bill", 12_000),
        ("spent two hundred fifty dollars on a jacket", 25_000),
        ("spent twelve hundred on rent", 120_000),
        ("spent two thousand five hundred on a car", 250_000),
        ("spent two thousand and five on a car", 200_500),
        ("spent two and a half pounds on a coffee", 250),
        ("spent nineteen ninety-nine on a shirt", 1_999),
        ("paid one pound for a bag", 100),
    ])
    func readsWords(_ text: String, minorUnits: Int64) throws {
        #expect(try parseSingleEnglish(text).amountMinorUnits == minorUnits)
    }

    @Test("Pounds and pence, dollars and cents", arguments: [
        ("paid 2 pounds and 50p for parking", Int64(250)),
        ("paid 2 pounds 50 for parking", 250),
        ("paid 2 pounds and 50 pence for parking", 250),
        ("paid twenty pounds and fifty pence for parking", 2_050),
        ("paid 2 dollars and 50 cents for parking", 250),
        ("paid 42 and 50 cents for parking", 4_250),
        ("for parking I paid 23 pounds and 40.", 2_340),
    ])
    func readsMainUnitsAndCents(_ text: String, minorUnits: Int64) throws {
        let entry = try parseSingleEnglish(text)
        #expect(entry.amountMinorUnits == minorUnits)
        #expect(entry.title == "Parking")
        // The on-device model's reading is checked against these amounts.
        #expect(EntryParser(language: .english).moneyAmounts(in: text, context: .londonDay) == [minorUnits])
    }

    @Test func aSecondAmountAfterAndStaysASecondAmount() {
        let entries = EntryParser(language: .english).parse("spent 20 pounds and 15 at Lidl", context: .londonDay)
        #expect(entries.map(\.amountMinorUnits) == [2_000, 1_500])
        #expect(entries.map(\.title) == [nil, "Lidl"])
    }

    @Test("Counts are not money", arguments: [
        ("bought 2 coffees for 6.40", Int64(640)),
        ("paid 30 for 2 tickets", 3_000),
        ("dinner for 2 people, 60 quid", 6_000),
        ("bought 1 coffee for 3", 300),
        ("bought one coffee for 3", 300),
        ("bought two coffees for 6", 600),
        ("paid 2 pounds for 3 coffees", 200),
    ])
    func ignoresCounts(_ text: String, minorUnits: Int64) throws {
        #expect(try parseSingleEnglish(text).amountMinorUnits == minorUnits)
    }

    @Test("Days, times and years are not money", arguments: [
        "at 6pm I paid 30 for the gym",
        "at 6:30pm I paid 30 for the gym",
        "at 6.30 p.m. I paid 30 for the gym",
        "at 7 o'clock I paid 30 for the gym",
        "3 days ago I paid 30 for the gym",
        "on 3 November I paid 30 for the gym",
        "on November 3, 2026 I paid 30 for the gym",
        "on the 3rd I paid 30 for the gym",
        "in 2026 I paid 30 for the gym",
        "for 3 months I paid 30 for the gym",
    ])
    func ignoresDatesAndTimes(_ text: String) throws {
        let entry = try parseSingleEnglish(text)
        #expect(entry.amountMinorUnits == 3_000)
        #expect(entry.title == "Gym")
    }

    @Test("Shorthand without a verb or a currency", arguments: [
        ("coffee 3.50", Int64(350), "Coffee"),
        ("42 tesco", 4_200, "Tesco"),
        ("Pret 6.20", 620, "Pret"),
        ("20 Greggs", 2_000, "Greggs"),
    ])
    func readsShorthand(_ text: String, minorUnits: Int64, title: String) throws {
        let entry = try parseSingleEnglish(text)
        #expect(entry.amountMinorUnits == minorUnits)
        #expect(entry.title == title)
        #expect(entry.kind == .expense)
        #expect(entry.inferredFields.contains(.kind))
    }

    @Test(.tags(.edgeCase))
    func rejectsAbsurdAmounts() {
        #expect(EntryParser(language: .english).parse("spent 99999999999 pounds").isEmpty)
    }

    @Test(.tags(.edgeCase), arguments: ["", "hello", "spent loads at Tesco", "bought two coffees", "a coffee", "one for the road"])
    func findsNothingWithoutMoney(_ text: String) {
        #expect(EntryParser(language: .english).parse(text, context: .londonDay).isEmpty)
    }

    @Test func moneyAmountsListsTheSpokenAmounts() {
        let sentence = "Spent £45.60 at Morrisons, £3 at Greggs and got £10 back from Sarah"
        #expect(EntryParser(language: .english).moneyAmounts(in: sentence, context: .londonDay) == [4_560, 300, 1_000])
    }
}
