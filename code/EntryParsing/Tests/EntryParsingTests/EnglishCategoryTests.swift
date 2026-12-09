import EntryParsing
import Testing

@Suite(.tags(.english))
struct EnglishCategoryTests {
    @Test("Guessed from merchants in the UK, the US and Portugal", arguments: [
        ("spent 42 at Tesco", CategoryHint.groceries),
        ("spent 18.35 at Sainsbury's", .groceries),
        ("spent 18.35 at sainsburys", .groceries),
        ("spent 30 at Walmart", .groceries),
        ("spent 30 at Trader Joe's", .groceries),
        ("spent 20 at Continente", .groceries),
        ("spent 20 at Pingo Doce", .groceries),
        ("spent 6.20 at Pret", .restaurants),
        ("spent 4.75 at Dunkin", .restaurants),
        ("spent 30 at Five Guys", .restaurants),
        ("ordered Deliveroo for 24", .restaurants),
        ("paid 25 at Shell by card", .fuel),
        ("paid 45 at Esso", .fuel),
        ("Uber 12", .transport),
        ("paid 12 to Lyft", .transport),
        ("bought train tickets for 45.60 on Trainline", .transport),
        ("paid 3 for the Dart Charge", .tolls),
        ("paid 80 to British Gas", .utilities),
        ("paid 35 to Vodafone", .telecom),
        ("paid 20 to EE", .telecom),
        ("paid 300 to Aviva", .insurance),
        ("paid 60 at Boots", .health),
        ("paid 12 at CVS", .health),
        ("paid 15 at the Odeon", .leisure),
        ("paid 1,234.56 at Currys", .shopping),
        ("paid 12 at Target", .shopping),
        ("Amazon 23.99", .shopping),
        ("Netflix 10.99", .subscriptions),
        ("paid 30 to PureGym", .subscriptions),
    ])
    func guessesCategoryFromMerchant(_ text: String, category: CategoryHint) throws {
        let entry = try parseSingleEnglish(text)
        #expect(entry.category == category)
        #expect(entry.inferredFields.contains(.category))
    }

    @Test("Guessed from keywords", arguments: [
        ("paid 40 for petrol", CategoryHint.fuel),
        ("paid 40 for gas", .fuel),
        ("spent 3.50 on a coffee", .restaurants),
        ("dinner with Sarah 45", .restaurants),
        ("spent 4.50 on a pint", .restaurants),
        ("spent 32 at the supermarket", .groceries),
        ("paid 8 for parking", .transport),
        ("taxi 15", .transport),
        ("paid the electricity bill 80", .utilities),
        ("paid my phone bill, 35 pounds", .telecom),
        ("paid 120 for car insurance", .insurance),
        ("spent 25 at the chemist", .health),
        ("paid 60 at the dentist", .health),
        ("paid 300 for school fees", .education),
        ("spent 14 at the cinema", .leisure),
        ("bought a birthday card for 3", .shopping),
        ("spent 60 on clothes", .shopping),
        ("gym membership 30", .subscriptions),
        ("council tax 140", .housing),
    ])
    func guessesCategoryFromKeyword(_ text: String, category: CategoryHint) throws {
        let entry = try parseSingleEnglish(text)
        #expect(entry.category == category)
        #expect(entry.inferredFields.contains(.category))
    }

    @Test("A category's own English name is not a guess", arguments: [
        ("spent 20 on groceries", CategoryHint.groceries),
        ("spent 20 on eating out", .restaurants),
        ("paid the rent, 950", .housing),
        ("paid 950 rent", .housing),
        ("spent 40 on shopping", .shopping),
        ("received 2,450 salary", .salary),
        ("received 120 freelance", .freelance),
    ])
    func readsCategoryName(_ text: String, category: CategoryHint) throws {
        let entry = try parseSingleEnglish(text)
        #expect(entry.category == category)
        #expect(entry.inferredFields.contains(.category) == false)
    }

    @Test func namesThatAreWordsMatchOnlyAsWritten() throws {
        let shop = try parseSingleEnglish("paid 60 at Boots")
        #expect(shop.title == "Boots")
        #expect(shop.category == .health)

        let footwear = try parseSingleEnglish("spent 60 on boots")
        #expect(footwear.category == nil)
    }

    @Test func aPossessiveStillNamesTheShop() throws {
        let entry = try parseSingleEnglish("spent 15 at Tesco's")
        #expect(entry.category == .groceries)
    }

    @Test func incomeGetsIncomeCategories() throws {
        #expect(try parseSingleEnglish("received 50 from Rita").category == .otherIncome)
        #expect(try parseSingleEnglish("received 2,000 from my client by bank transfer").category == .freelance)
        #expect(try parseSingleEnglish("child benefit 102.40").category == .allowances)
        #expect(try parseSingleEnglish("got a refund of 25 from Amazon").category == .otherIncome)
        // A shop says nothing about income.
        #expect(try parseSingleEnglish("received 12 from Argos").category == .otherIncome)
    }

    @Test func unknownSpendingHasNoCategory() throws {
        let entry = try parseSingleEnglish("tipped the waiter 5")
        #expect(entry.category == nil)
        #expect(entry.inferredFields.isEmpty)
    }

    @Test("Suggestions for typed English titles", arguments: [
        ("Tesco Express", EntryKind.expense, CategoryHint?.some(.groceries)),
        ("dinner with Rita", .expense, .restaurants),
        ("petrol station", .expense, .fuel),
        ("Salary", .income, .salary),
        ("Tesco", .income, nil),
        ("corner shop", .expense, .groceries),
        ("Mr. Smith", .expense, nil),
    ])
    func suggestsCategoryForTypedTitle(_ title: String, kind: EntryKind, category: CategoryHint?) {
        #expect(EntryParser(language: .english).suggestedCategory(for: title, kind: kind) == category)
    }

    @Test("Suggestions when the language is unknown", arguments: [
        ("TESCO STORES 3456", CategoryHint?.some(.groceries)),
        ("farmácia", .health),
        ("petrol station", .fuel),
        ("Galp", .fuel),
        ("Arrumador", nil),
    ])
    func suggestsCategoryInAnyLanguage(_ title: String, category: CategoryHint?) {
        #expect(EntryParser.suggestedCategory(for: title, kind: .expense) == category)
    }
}

/// Build 4: "allowance" is the pocket-money category, grants and pensions have their own, and the
/// old «Subsídios» is "Benefits" in English.
struct EnglishIncomeSourceCategoryTests {
    @Test("Income in the new categories", arguments: [
        ("allowance 200", CategoryHint.pocketMoney),
        ("grant 300", .grant),
        ("pension 620", .pension),
        ("universal credit 400", .allowances),
        ("benefits 350", .allowances),
        ("pocket money 10", .pocketMoney),
        ("received 1,200 from my scholarship", .grant),
        ("state pension 800", .pension),
        ("child benefit 102.40", .allowances),
    ])
    func incomeCategory(_ text: String, category: CategoryHint) throws {
        let entry = try parseSingleEnglish(text)
        #expect(entry.kind == .income)
        #expect(entry.category == category)
    }

    @Test("Category names are not guesses", arguments: [
        ("allowance 200", CategoryHint.pocketMoney),
        ("grant 300", .grant),
        ("benefits 350", .allowances),
    ])
    func namesAreCertain(_ text: String, category: CategoryHint) throws {
        let entry = try parseSingleEnglish(text)
        #expect(entry.category == category)
        #expect(entry.inferredFields.contains(.category) == false)
    }

    @Test func aChristmasBonusIsStillSalary() throws {
        #expect(try parseSingleEnglish("got a Christmas bonus of 500").category == .salary)
    }
}
