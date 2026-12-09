import Foundation

/// Reads money movements from a sentence in European Portuguese or in English, with fixed rules.
///
/// ```swift
/// let entries = EntryParser().parse(
///     "Hoje gastei 42 euros no Continente, paguei 15 do jantar com a Rita e recebi 120 do freelance."
/// )
/// // Continente, expense, 4200 cents, today, groceries (guessed)
/// // Jantar com a Rita, expense, 1500 cents, today, restaurants (guessed)
/// // Freelance, income, 12000 cents, today, freelance
///
/// let english = EntryParser(language: .english).parse(
///     "Spent £12.50 at Tesco and got paid 1,500 today",
///     context: ParsingContext(today: today, defaultCurrencyCode: "GBP")
/// )
/// // Tesco, expense, 1250 pence (GBP), groceries (guessed)
/// // income, 150000 pence (GBP), today, other income (guessed)
/// ```
///
/// It understands amounts in digits or words ("42", "12,50", "1.480,00", "quarenta e dois",
/// "doze e cinquenta", "42 euros e 50 cêntimos"; "£12.50", "1,234.56", "twenty-five pounds",
/// "twelve fifty", "12 quid", "50p"), the direction from verbs ("gastei", "paguei", "recebi",
/// "pagaram-me"; "spent", "paid", "bought", "got paid", "received"), the day ("hoje", "ontem",
/// "há 3 dias", "na sexta"; "yesterday", "last Monday", "on 3 December"), payment methods ("com
/// MB WAY", "em dinheiro", "cartão refeição"; "by card", "in cash", "Apple Pay"), the currency
/// ("euros", "libras", "dólares"; "pounds", "dollars", "quid", "bucks", "€", "£", "$"; in both
/// languages a code in capitals before or after the number, "EUR 12", "20 USD") and the
/// merchant or description. The category comes from the category's own name, from well-known
/// merchants ("Continente", "Tesco", "Walmart") or from keywords ("jantar", "petrol"); the last
/// two are guesses, listed in ``ParsedEntry/inferredFields``. Each entry says how its currency
/// was given (``ParsedEntry/currencySource``): said with the amount, carried from an earlier
/// one, or assumed (the context's default).
///
/// The same sentence always gives the same entries: no AI, no clock, no network.
public struct EntryParser: Sendable {
    /// The language this parser reads.
    public let language: ParsingLanguage

    private let vocabulary: Vocabulary

    /// Creates a parser for European Portuguese.
    public init() {
        self.init(language: .portuguese)
    }

    /// Creates a parser for `language`: the language voice capture detected, or the language of
    /// the typed text.
    public init(language: ParsingLanguage) {
        self.language = language
        self.vocabulary = Vocabulary.of(language)
    }

    /// Creates a parser for the language of `locale`: Portuguese for any Portuguese locale,
    /// English for every other.
    public init(locale: Locale) {
        self.init(language: ParsingLanguage(locale: locale))
    }

    /// The movements in `text`, in the order they were said. Empty when no amount of money is
    /// found.
    public func parse(_ text: String, context: ParsingContext = ParsingContext()) -> [ParsedEntry] {
        let tokens = Tokenizer.tokenize(text, vocabulary: vocabulary)
        let amounts = AmountScanner.scan(tokens, vocabulary: vocabulary)
        let clauses = ClauseSplitter.split(tokens, amounts: amounts, vocabulary: vocabulary)
        let readings = clauses.map { read($0, tokens: tokens, text: text, context: context) }
        return resolve(readings, context: context)
    }

    /// The amounts of money in `text`, in minor units of each amount's currency (the one said,
    /// else `context`'s default), in the order they appear.
    ///
    /// Use it to check amounts read by other means, such as a language model, against what was
    /// actually said. Pass the same context as to ``parse(_:context:)``, so that amounts in a
    /// currency without cents (yen) read alike. The same as the ``MoneyMention/minorUnits`` of
    /// ``moneyMentions(in:context:)``.
    public func moneyAmounts(in text: String, context: ParsingContext = ParsingContext()) -> [Int64] {
        moneyMentions(in: text, context: context).map(\.minorUnits)
    }

    /// The amounts of money in `text`, in the order they appear, each with its currency and how
    /// the sentence gave it: said with the amount, carried from an earlier one, or assumed (the
    /// default of `context`).
    ///
    /// - Give each amount the on-device model read its currency (``MoneyMention/currencyCode``)
    ///   by claiming the mention with the same ``MoneyMention/minorUnits``.
    /// - Compare another transcript of the same audio by ``MoneyMention/hundredths``, which do
    ///   not depend on the currency (``MoneyMention/suggestsOtherCurrency(for:)``).
    ///
    /// Pass the same context as to ``parse(_:context:)``.
    public func moneyMentions(in text: String, context: ParsingContext = ParsingContext()) -> [MoneyMention] {
        let tokens = Tokenizer.tokenize(text, vocabulary: vocabulary)
        let money = AmountScanner.scan(tokens, vocabulary: vocabulary).filter(\.isMoney)
        let currencies = CurrencyRules.resolve(money.map(\.currency), defaultCode: context.defaultCurrencyCode)
        return zip(money, currencies).compactMap { amount, currency in
            let minorUnits = CurrencyRules.minorUnits(fromHundredths: amount.hundredths, currency: currency.code)
            guard minorUnits > 0 else { return nil }
            let first = tokens[amount.tokenRange.lowerBound]
            let last = tokens[amount.tokenRange.upperBound - 1]
            return MoneyMention(
                hundredths: amount.hundredths,
                minorUnits: minorUnits,
                currencyCode: currency.code,
                currencySource: currency.source,
                text: String(text[first.range.lowerBound..<last.range.upperBound])
            )
        }
    }

    /// The most likely default category for a merchant or description typed by the user, such as
    /// "Pingo Doce" (groceries) or "jantar com a Rita" (restaurants), among categories of `kind`.
    public func suggestedCategory(for title: String, kind: EntryKind) -> CategoryHint? {
        let run = Tokenizer.tokenize(title, vocabulary: vocabulary)
        return categoryCandidates(in: run).filter { $0.category.kind == kind }.max(by: isLessLikely)?.category
    }

    /// The most likely default category for a title whose language is unknown, such as an Apple
    /// Pay merchant ("TESCO STORES 3456"): each language in `languages` is tried in order, and the
    /// first one that knows a category wins.
    public static func suggestedCategory(
        for title: String,
        kind: EntryKind,
        languages: [ParsingLanguage] = ParsingLanguage.allCases
    ) -> CategoryHint? {
        for language in languages {
            if let category = EntryParser(language: language).suggestedCategory(for: title, kind: kind) {
                return category
            }
        }
        return nil
    }

    // MARK: Reading one clause

    /// What one clause says, before the sentence-level rules fill the gaps.
    private struct Reading {
        var hundredths: Int64
        var currency: SaidCurrency?
        var kind: EntryKind?
        var kindFromNoun: Bool
        var date: DateMention?
        /// Whether the day is said after the amount ("15 no Lidl, ontem").
        var dateFollowsAmount: Bool
        var paymentMethod: PaymentMethodHint?
        var categoryCandidates: [CategoryMeaning]
        var title: String?
        var note: String?
        var clause: String
    }

    private func read(_ clause: Clause, tokens: [Token], text: String, context: ParsingContext) -> Reading {
        let indices = clause.tokenIndices
        let run = indices.map { tokens[$0] }
        var consumed: Set<Int> = []

        // The amount.
        for (offset, index) in indices.enumerated() where clause.amount.tokenRange.contains(index) {
            consumed.insert(offset)
        }

        // Direction.
        let direction = switch language {
        case .portuguese: readPortugueseDirection(run, consumed: &consumed)
        case .english: readEnglishDirection(run, consumed: &consumed, amountEnd: amountEndOffset(of: clause))
        }
        var kind = direction.kind
        let impliedMethod = direction.impliedMethod
        // With only a copula, a clear income noun makes this clause income, like a noun with no
        // verb ("ordenado 1480"), without carrying the direction to the clauses after it.
        let incomeByNoun = direction.isWeak && run.contains { vocabulary.clearIncomeNouns.contains($0.folded) }
        if incomeByNoun {
            kind = nil
        }
        let kindFromNoun = incomeByNoun || (kind == nil && run.contains { vocabulary.incomeNouns.contains($0.folded) })

        // Day and part of day.
        let (date, dateOffsets) = DateReader.read(run, vocabulary: vocabulary, context: context)
        consumed.formUnion(dateOffsets)

        // Payment method, with the word that introduces it ("com cartão", "with my card").
        var paymentMethod: PaymentMethodHint?
        var paymentOffsets: Set<Int> = []
        for match in vocabulary.payment.matches(in: run)
        where match.offsets.allSatisfy({ !consumed.contains($0) }) && !isCashBack(match, in: run) {
            if paymentMethod == nil { paymentMethod = match.phrase.value }
            paymentOffsets.formUnion(match.offsets)
            var lead = match.offsets.lowerBound - 1
            while lead >= 0, lead >= match.offsets.lowerBound - 2, run[lead].isWord,
                  vocabulary.paymentLeadWords.contains(run[lead].folded), !consumed.contains(lead) {
                paymentOffsets.insert(lead)
                lead -= 1
            }
        }
        consumed.formUnion(paymentOffsets)
        if paymentMethod == nil { paymentMethod = impliedMethod }

        // Fillers such as "cerca de" or "more or less".
        for match in vocabulary.fillers.matches(in: run) {
            consumed.formUnion(match.offsets)
        }

        // Category candidates, from every word but the amount, the day and the payment method
        // ("cartão refeição" says nothing about restaurants). Verbs stay: "jantei" is a hint.
        let excluded = paymentOffsets.union(dateOffsets)
        let describing = run.enumerated()
            .filter { !clause.amount.tokenRange.contains(indices[$0.offset]) && !excluded.contains($0.offset) }
            .map(\.element)
        let candidates = categoryCandidates(in: describing)

        let amountOffset = indices.firstIndex(of: clause.amount.numberIndex) ?? 0
        let (title, note) = makeTitle(run: run, consumed: consumed, amountOffset: amountOffset, text: text)
        let clauseText = clauseText(run: run, text: text)

        return Reading(
            hundredths: clause.amount.hundredths,
            currency: clause.amount.currency,
            kind: kind,
            kindFromNoun: kindFromNoun,
            date: date,
            dateFollowsAmount: date.flatMap { $0.offsets.min() }.map { $0 > amountOffset } ?? false,
            paymentMethod: paymentMethod,
            categoryCandidates: candidates,
            title: title,
            note: note,
            clause: clauseText
        )
    }

    /// Portuguese verbs: "gastei", "recebi", "pagaram-me", "me pagou". "Foi" and "foram" only say
    /// "it was": any other verb in the clause wins over them, and so does a clear income noun ("o
    /// ordenado foi 1480 euros").
    private func readPortugueseDirection(
        _ run: [Token],
        consumed: inout Set<Int>
    ) -> (kind: EntryKind?, isWeak: Bool, impliedMethod: PaymentMethodHint?) {
        var kind: EntryKind?
        var kindIsWeak = false
        var impliedMethod: PaymentMethodHint?
        for (offset, token) in run.enumerated() where token.isWord && !consumed.contains(offset) {
            let word = token.folded
            let next = offset + 1 < run.count ? run[offset + 1].folded : ""
            let previous = offset > 0 ? run[offset - 1].folded : ""
            var found: EntryKind?
            if vocabulary.incomeVerbs.contains(word) {
                found = .income
            } else if vocabulary.incomeWithMe.contains(word), next == "me" {
                found = .income
                consumed.insert(offset + 1)
            } else if vocabulary.incomeWithMe.contains(word), previous == "me" {
                found = .income
                consumed.insert(offset - 1)
            } else if vocabulary.expenseVerbs.contains(word) {
                found = .expense
            }
            guard let found else { continue }
            consumed.insert(offset)
            if word.hasPrefix("transferi") { impliedMethod = .transfer }
            let isWeak = found == .expense && vocabulary.weakExpenseVerbs.contains(word)
            if kind == nil || (kindIsWeak && !isWeak) {
                kind = found
                kindIsWeak = isWeak
            }
        }
        return (kind, kindIsWeak, impliedMethod)
    }

    /// English words and phrases, longest first: "spent", "paid", "got paid", "paid me", "came
    /// in", "my pay". "Was", "came to" and "got" are weak: any other cue wins over them, and so
    /// does a clear income noun ("my salary was 2,000"). "Got" is income before "from" or "back"
    /// ("got 20 from Tom"). Words of a payment method are no cue: "Apple Pay" is not "pay".
    private func readEnglishDirection(
        _ run: [Token],
        consumed: inout Set<Int>,
        amountEnd: Int?
    ) -> (kind: EntryKind?, isWeak: Bool, impliedMethod: PaymentMethodHint?) {
        var kind: EntryKind?
        var kindIsWeak = false
        var impliedMethod: PaymentMethodHint?
        var afterAmount = amountEnd.flatMap { run.indices.contains($0) ? run[$0].folded : nil }
        if afterAmount == "cash", let amountEnd, run[safe: amountEnd + 1]?.folded == "back" {
            // "got 50 quid cash back".
            afterAmount = "back"
        }
        let paymentOffsets = Set(vocabulary.payment.matches(in: run).filter { !isCashBack($0, in: run) }.flatMap(\.offsets))
        for match in vocabulary.directionCues.matches(in: run)
        where match.offsets.allSatisfy({ !consumed.contains($0) && !paymentOffsets.contains($0) }) {
            let cue = match.phrase.value
            var found = cue.kind
            var isWeak = cue.isWeak
            if cue.isIncomeBeforeFrom, let afterAmount, ["from", "back"].contains(afterAmount) {
                found = .income
                isWeak = false
            }
            consumed.formUnion(match.offsets)
            if let method = cue.impliedMethod { impliedMethod = method }
            if kind == nil || (kindIsWeak && !isWeak) {
                kind = found
                kindIsWeak = isWeak
            }
        }
        return (kind, kindIsWeak, impliedMethod)
    }

    /// Whether a payment-method match is the "cash" of English "cash back", which is money coming
    /// in ("got 50 quid cash back"), not a payment in cash.
    private func isCashBack(_ match: PhraseMatch<PaymentMethodHint>, in run: [Token]) -> Bool {
        language == .english && match.phrase.value == .cash && match.offsets.count == 1
            && run[safe: match.offsets.upperBound]?.folded == "back"
    }

    /// The offset in the clause's run just after its amount.
    private func amountEndOffset(of clause: Clause) -> Int? {
        clause.tokenIndices.lastIndex { clause.amount.tokenRange.contains($0) }.map { $0 + 1 }
    }

    private func categoryCandidates(in run: [Token]) -> [CategoryMeaning] {
        var candidates = vocabulary.categories.matches(in: run).map(\.phrase.value)
        candidates += vocabulary.merchants.matches(in: run).map {
            CategoryMeaning(category: $0.phrase.value, source: .merchant)
        }
        return candidates
    }

    /// Orders candidates: a category's own name beats a merchant, which beats a keyword.
    private func isLessLikely(_ lhs: CategoryMeaning, _ rhs: CategoryMeaning) -> Bool {
        lhs.source < rhs.source
    }

    // MARK: Titles

    /// The merchant or description: the words left once the amount, verbs, dates and payment
    /// method are gone, trimmed of small words at either end. A known merchant becomes the title
    /// on its own, and the rest of its description becomes the note.
    private func makeTitle(run: [Token], consumed: Set<Int>, amountOffset: Int, text: String) -> (title: String?, note: String?) {
        // Runs of words that are not consumed.
        var fragments: [Range<Int>] = []
        var start: Int?
        for offset in run.indices {
            let token = run[offset]
            let usable = !consumed.contains(offset) && (token.isWord || token.number != nil)
            if usable {
                if start == nil { start = offset }
            } else if let open = start {
                fragments.append(open..<offset)
                start = nil
            }
        }
        if let open = start { fragments.append(open..<run.count) }

        // A known merchant wins, with its own spelling ("pingo doce" becomes "Pingo Doce"). It is
        // looked for before trimming: "NOS" (the operator) is also "nos", a small word the trim
        // drops, so "paguei 30 à NOS" would lose its title. Exact case still tells them apart.
        for (position, fragment) in fragments.enumerated() {
            guard let match = vocabulary.merchants.matches(in: Array(run[fragment])).first else { continue }
            let merchantStart = fragment.lowerBound + match.offsets.lowerBound
            let merchantEnd = fragment.lowerBound + match.offsets.upperBound
            var parts = [fragment.lowerBound..<merchantStart, merchantEnd..<fragment.upperBound]
            if language == .english {
                // English often says the description apart from the shop: "bought groceries for
                // 32.10 at Tesco" keeps "Groceries" as the note.
                parts = Array(fragments[..<position]) + parts + Array(fragments[(position + 1)...])
            }
            let rest = parts
                .compactMap { trim($0, in: run) }
                .map { writtenText(of: $0, in: run, from: text) }
                .joined(separator: " ")
            return (match.phrase.display, rest.isEmpty ? nil : capitalized(rest))
        }

        let trimmed = fragments.compactMap { trim($0, in: run) }
        guard !trimmed.isEmpty else { return (nil, nil) }

        let after = trimmed.filter { $0.lowerBound > amountOffset }
        let before = trimmed.filter { $0.lowerBound < amountOffset }
        func weight(_ fragment: Range<Int>) -> Int {
            run[fragment].filter { $0.isWord && !vocabulary.isFunctionalWord($0.folded) }.count
        }
        let chosen = after.max { weight($0) < weight($1) } ?? before.max { weight($0) < weight($1) }
        guard let chosen else { return (nil, nil) }
        let title = writtenText(of: chosen, in: run, from: text)
        return (title.isEmpty ? nil : capitalized(title), nil)
    }

    /// The words of `fragment` as written, on one line, at most 60 characters.
    private func writtenText(of fragment: Range<Int>, in run: [Token], from text: String) -> String {
        guard !fragment.isEmpty else { return "" }
        let range = run[fragment.lowerBound].range.lowerBound..<run[fragment.upperBound - 1].range.upperBound
        let words = String(text[range]).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return words.count > 60 ? String(words.prefix(60)).trimmingCharacters(in: .whitespaces) : words
    }

    private func capitalized(_ text: String) -> String {
        text.prefix(1).uppercased(with: vocabulary.titleLocale) + text.dropFirst()
    }

    /// The fragment without small words at either end, or `nil` when nothing is left.
    private func trim(_ fragment: Range<Int>, in run: [Token]) -> Range<Int>? {
        var lower = fragment.lowerBound
        var upper = fragment.upperBound
        func isEdge(_ token: Token) -> Bool {
            token.isWord && (vocabulary.edgeWords.contains(token.folded) || vocabulary.fillerWords.contains(token.folded))
        }
        while lower < upper, isEdge(run[lower]) { lower += 1 }
        while upper > lower, isEdge(run[upper - 1]) { upper -= 1 }
        guard lower < upper else { return nil }
        // A title needs at least one word that means something.
        guard run[lower..<upper].contains(where: { $0.isWord && !vocabulary.isFunctionalWord($0.folded) }) else {
            return nil
        }
        return lower..<upper
    }

    private func clauseText(run: [Token], text: String) -> String {
        guard let first = run.first, let last = run.last else { return "" }
        return String(text[first.range.lowerBound..<last.range.upperBound])
    }

    // MARK: Sentence-level rules

    private func resolve(_ readings: [Reading], context: ParsingContext) -> [ParsedEntry] {
        // Direction: a verb holds for the clauses after it until another verb.
        var kinds: [(kind: EntryKind, inferred: Bool)] = []
        var lastKind: EntryKind?
        for reading in readings {
            if let kind = reading.kind {
                lastKind = kind
                kinds.append((kind, false))
            } else if reading.kindFromNoun {
                kinds.append((.income, false))
            } else if let lastKind {
                kinds.append((lastKind, false))
            } else {
                // No verb yet: income only when every category hint is an income category.
                let hints = reading.categoryCandidates.map(\.category.kind)
                let isIncome = !hints.isEmpty && hints.allSatisfy { $0 == .income }
                kinds.append((isIncome ? .income : .expense, true))
            }
        }

        // Day: a date holds for the clauses after it. The only date of the sentence, said at its
        // very end, holds for all of it ("…e 15 no Lidl, ontem").
        var days: [Int?] = Array(repeating: nil, count: readings.count)
        var current: Int?
        for (offset, reading) in readings.enumerated() {
            if let mention = reading.date {
                current = mention.daysAgo
            }
            days[offset] = current
        }
        let mentions = readings.enumerated().filter { $0.element.date != nil }
        if mentions.count == 1, let only = mentions.first, only.offset == readings.count - 1, only.element.dateFollowsAmount {
            days = Array(repeating: only.element.date?.daysAgo, count: readings.count)
        }

        // Currency: the one said with the amount, else the one said before it in the sentence,
        // else the default (a guess, when the context asks to mark it).
        let currencies = CurrencyRules.resolve(readings.map(\.currency), defaultCode: context.defaultCurrencyCode)

        return readings.enumerated().compactMap { offset, reading in
            let currency = currencies[offset]
            let minorUnits = CurrencyRules.minorUnits(fromHundredths: reading.hundredths, currency: currency.code)
            guard minorUnits > 0 else { return nil }
            let kind = kinds[offset]
            var inferred: Set<EntryField> = kind.inferred ? [.kind] : []
            if currency.source == .assumed, context.marksDefaultCurrencyAsInferred {
                inferred.insert(.currency)
            }
            let matching = reading.categoryCandidates.filter { $0.category.kind == kind.kind }
            var category = matching.max(by: isLessLikely)
            if category == nil, kind.kind == .income {
                category = CategoryMeaning(category: .otherIncome, source: .keyword)
            }
            if let category, category.source != .name {
                inferred.insert(.category)
            }
            return ParsedEntry(
                kind: kind.kind,
                amountMinorUnits: minorUnits,
                currencyCode: currency.code,
                title: reading.title,
                note: reading.note,
                category: category?.category,
                paymentMethod: reading.paymentMethod,
                daysAgo: days[offset],
                inferredFields: inferred,
                clause: reading.clause,
                currencySource: currency.source,
                amountHundredths: reading.hundredths
            )
        }
    }
}
