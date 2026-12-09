import EntryParsing
import Testing

extension ParsingContext {
    /// Thursday 19 November 2026, the design brief's "today".
    static let briefDay = ParsingContext(today: ParsingDay(year: 2026, month: 11, day: 19))

    /// The brief's day for someone whose device region is the United Kingdom.
    static let londonDay = ParsingContext(today: ParsingDay(year: 2026, month: 11, day: 19), defaultCurrencyCode: "GBP")

    /// The brief's day for someone whose device region is the United States.
    static let newYorkDay = ParsingContext(today: ParsingDay(year: 2026, month: 11, day: 19), defaultCurrencyCode: "USD")

    /// Thursday 10 December 2026, in the United Kingdom.
    static let decemberDay = ParsingContext(today: ParsingDay(year: 2026, month: 12, day: 10), defaultCurrencyCode: "GBP")
}

/// The design brief's sentence.
let briefSentence = "Hoje gastei 42 euros no Continente, paguei 15 do jantar com a Rita e recebi 120 do freelance."

/// The design brief's sentence, as an English speaker would say it.
let englishBriefSentence = "Today I spent 42 euros at Continente, paid 15 for dinner with Rita and got 120 from freelancing."

/// Parses `text` and requires exactly one entry.
func parseSingle(
    _ text: String,
    language: ParsingLanguage = .portuguese,
    context: ParsingContext = .briefDay,
    sourceLocation: SourceLocation = #_sourceLocation
) throws -> ParsedEntry {
    let entries = EntryParser(language: language).parse(text, context: context)
    try #require(entries.count == 1, "Expected one entry in «\(text)», got \(entries.count): \(entries)", sourceLocation: sourceLocation)
    return entries[0]
}

/// Parses English `text`, said in the United Kingdom on the brief's day, and requires exactly
/// one entry.
func parseSingleEnglish(
    _ text: String,
    context: ParsingContext = .londonDay,
    sourceLocation: SourceLocation = #_sourceLocation
) throws -> ParsedEntry {
    try parseSingle(text, language: .english, context: context, sourceLocation: sourceLocation)
}

extension Tag {
    @Tag static var brief: Self
    @Tag static var edgeCase: Self
    @Tag static var english: Self
    @Tag static var currency: Self
}
