/// How much of a sentence one language's rules understood: the signals that tell which language
/// it was said in, when voice capture heard it in both languages or the user typed it.
///
/// A parser reads the other language's sentences poorly: it may still find the amounts ("7
/// euros"), but not the verbs, days or payment methods around them.
public struct ParsingEvidence: Sendable, Hashable {
    /// Amounts of money found ("42 euros", "£12.50", "15 do jantar").
    public var amounts: Int
    /// Movements whose direction a word gave ("gastei", "spent", "my salary").
    public var directionWords: Int
    /// Movements with a merchant or a description.
    public var titles: Int
    /// Movements with a day or a payment method ("ontem", "by card").
    public var details: Int
    /// Words this language's rules know: verbs, spelled-out numbers, money and date words,
    /// payment methods, category words and small words such as "no" or "the". Shop names are
    /// left out: they read the same in both languages.
    public var knownWords: Int

    /// Creates evidence.
    public init(amounts: Int, directionWords: Int, titles: Int, details: Int, knownWords: Int) {
        self.amounts = amounts
        self.directionWords = directionWords
        self.titles = titles
        self.details = details
        self.knownWords = knownWords
    }
}

extension EntryParser {
    /// What this parser's language understands of `text`. Compare the evidence of
    /// `EntryParser(language: .portuguese)` and `EntryParser(language: .english)` on the same
    /// sentence (or on each language's transcript of the same audio).
    public func evidence(in text: String, context: ParsingContext = ParsingContext()) -> ParsingEvidence {
        let entries = parse(text, context: context)
        let vocabulary = Vocabulary.of(language)
        return ParsingEvidence(
            amounts: moneyAmounts(in: text, context: context).count,
            directionWords: entries.filter { !$0.inferredFields.contains(.kind) }.count,
            titles: entries.filter { $0.title != nil }.count,
            details: entries.filter { $0.daysAgo != nil || $0.paymentMethod != nil }.count,
            knownWords: Self.knownWordCount(in: Tokenizer.tokenize(text, vocabulary: vocabulary), vocabulary: vocabulary)
        )
    }

    private static func knownWordCount(in tokens: [Token], vocabulary: Vocabulary) -> Int {
        var known: Set<Int> = []
        for match in vocabulary.payment.matches(in: tokens) { known.formUnion(match.offsets) }
        for match in vocabulary.categories.matches(in: tokens) { known.formUnion(match.offsets) }
        for match in vocabulary.timeOfDay.matches(in: tokens) { known.formUnion(match.offsets) }
        for match in vocabulary.fillers.matches(in: tokens) { known.formUnion(match.offsets) }
        for match in vocabulary.directionCues.matches(in: tokens) { known.formUnion(match.offsets) }
        for (offset, token) in tokens.enumerated() {
            if token.number?.isSpelledOut == true {
                known.insert(offset)
                continue
            }
            guard token.isWord else { continue }
            let word = token.folded
            if vocabulary.isFunctionalWord(word)
                || vocabulary.expenseVerbs.contains(word)
                || vocabulary.incomeVerbs.contains(word)
                || vocabulary.incomeWithMe.contains(word)
                || vocabulary.incomeNouns.contains(word)
                || vocabulary.months[word] != nil {
                known.insert(offset)
            }
        }
        return known.count
    }
}
