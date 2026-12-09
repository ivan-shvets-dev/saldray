import EntryParsing
import Testing

struct CategoryTests {
    @Test("Guessed from merchants and keywords", arguments: [
        ("gastei 18,35 no Pingo Doce", CategoryHint.groceries),
        ("gastei 31,47 no Lidl", .groceries),
        ("abasteci 45 euros na Galp", .fuel),
        ("gastei 30 de gasolina", .fuel),
        ("paguei 10,35 do Bolt", .transport),
        ("paguei 25 de Uber Eats", .restaurants),
        ("paguei 6,50 do metro", .transport),
        ("paguei 2,40 de portagem", .tolls),
        ("paguei 11,50 na farmácia", .health),
        ("paguei 14 no cinema", .leisure),
        ("comprei uma camisola na Zara por 31,50", .shopping),
        ("paguei 13,99 da Netflix", .subscriptions),
        ("paguei 29,90 do ginásio", .subscriptions),
        ("paguei 48,30 da EDP", .utilities),
        ("paguei 42,99 à MEO", .telecom),
        ("paguei 40 euros à NOS", .telecom),
        ("paguei 3,60 na pastelaria", .restaurants),
        ("almocei por 12 euros", .restaurants),
    ])
    func guessesCategory(_ text: String, category: CategoryHint) throws {
        let entry = try parseSingle(text)
        #expect(entry.category == category)
        #expect(entry.inferredFields.contains(.category))
    }

    @Test("A category's own name is not a guess", arguments: [
        ("gastei 20 em supermercado", CategoryHint.groceries),
        ("gastei 20 em restauração", .restaurants),
        ("paguei a renda, 650 euros", .housing),
        ("paguei 60 de condomínio", .condominium),
        ("gastei 40 em compras", .shopping),
        ("recebi 1480 de ordenado", .salary),
        ("recebi 120 do freelance", .freelance),
    ])
    func readsCategoryName(_ text: String, category: CategoryHint) throws {
        let entry = try parseSingle(text)
        #expect(entry.category == category)
        #expect(entry.inferredFields.contains(.category) == false)
    }

    @Test func merchantsBeatKeywords() throws {
        let entry = try parseSingle("gastei 30 no Continente em fruta e peixe")
        #expect(entry.category == .groceries)
        #expect(entry.title == "Continente")
    }

    @Test func longerPhrasesWin() throws {
        #expect(try parseSingle("gastei 80 nas compras do mês").category == .groceries)
        #expect(try parseSingle("paguei 12 de Bolt Food").category == .restaurants)
    }

    @Test func nosThePrepositionIsNotTheOperator() throws {
        let entry = try parseSingle("gastei 20 nos chineses")
        #expect(entry.category == nil)
    }

    @Test func incomeGetsIncomeCategories() throws {
        #expect(try parseSingle("recebi 50 da Rita").category == .otherIncome)
        #expect(try parseSingle("recebi 50 euros de reembolso do IRS").category == .otherIncome)
        #expect(try parseSingle("recebi 700 do subsídio de Natal").category == .allowances)
        // A shop says nothing about income.
        #expect(try parseSingle("recebi 12 euros da Fnac").category == .otherIncome)
    }

    @Test func unknownSpendingHasNoCategory() throws {
        let entry = try parseSingle("gastei 20 no arrumador")
        #expect(entry.category == nil)
        #expect(entry.inferredFields.isEmpty)
    }

    @Test("Suggestions for typed merchants", arguments: [
        ("Pingo Doce", EntryKind.expense, CategoryHint?.some(.groceries)),
        ("jantar com a Rita", .expense, .restaurants),
        ("galp", .expense, .fuel),
        ("Ordenado", .income, .salary),
        ("Continente", .income, nil),
        ("Loja do bairro", .expense, .shopping),
        ("Sr. Joaquim", .expense, nil),
    ])
    func suggestsCategoryForTypedTitle(_ title: String, kind: EntryKind, category: CategoryHint?) {
        #expect(EntryParser().suggestedCategory(for: title, kind: kind) == category)
    }
}

/// Build 4: the income sources of the introduction (Mesada, Bolsa, Pensão) are categories of
/// their own; «mesada» names one, «bolsa» and «pensão» (a handbag, a guest house) stay guesses.
struct IncomeSourceCategoryTests {
    @Test("Income in the new categories", arguments: [
        ("recebi a mesada, 150 euros", CategoryHint.pocketMoney),
        ("caiu a bolsa, 98 euros", .grant),
        ("pensão 620", .pension),
        ("reforma 620", .pension),
        ("recebi a semanada, 20 euros", .pocketMoney),
        ("recebi 300 da bolsa de investigação", .grant),
        ("recebi 650 da pensão de velhice", .pension),
        ("subsídio de natal 700", .allowances),
        ("recebi 480 do subsídio de desemprego", .allowances),
        ("recebi a pensão de alimentos, 150", .otherIncome),
    ])
    func incomeCategory(_ text: String, category: CategoryHint) throws {
        let entry = try parseSingle(text)
        #expect(entry.kind == .income)
        #expect(entry.category == category)
    }

    @Test func mesadaIsTheCategoryName() throws {
        let entry = try parseSingle("mesada 150")
        #expect(entry.kind == .income)
        #expect(entry.category == .pocketMoney)
        #expect(entry.inferredFields.contains(.category) == false)
    }

    @Test("«bolsa» and «pensão» come back as guesses", arguments: [
        ("bolsa 98", CategoryHint.grant),
        ("pensão 620", .pension),
    ])
    func keywordsAreGuesses(_ text: String, category: CategoryHint) throws {
        let entry = try parseSingle(text)
        #expect(entry.kind == .income)
        #expect(entry.category == category)
        #expect(entry.inferredFields.contains(.category))
    }

    @Test func aHandbagIsStillAnExpense() throws {
        let entry = try parseSingle("comprei uma bolsa por 30 euros")
        #expect(entry.kind == .expense)
        #expect(entry.category?.kind != .income)
    }

    @Test func hintsAreTheSeedKeys() {
        #expect(CategoryHint.pocketMoney.rawValue == "income.pocketMoney")
        #expect(CategoryHint.grant.rawValue == "income.grant")
        #expect(CategoryHint.pension.rawValue == "income.pension")
        #expect([CategoryHint.pocketMoney, .grant, .pension].allSatisfy { $0.kind == .income })
    }
}
