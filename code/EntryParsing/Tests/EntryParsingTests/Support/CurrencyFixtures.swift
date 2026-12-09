import EntryParsing

extension ParsingContext {
    /// The brief's day as voice capture reads it: the ledger's currency as the default, and an
    /// assumed currency listed among the guesses.
    static func capture(ledger: String) -> ParsingContext {
        ParsingContext(
            today: ParsingDay(year: 2026, month: 11, day: 19),
            defaultCurrencyCode: ledger,
            marksDefaultCurrencyAsInferred: true
        )
    }
}
