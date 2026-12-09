import Foundation

/// The language a sentence is read in.
///
/// The app passes the language voice capture detected, or the language of the text the user
/// typed, to ``EntryParser/init(language:)``. ``EntryParser/init()`` still reads Portuguese.
public enum ParsingLanguage: String, Sendable, Hashable, CaseIterable, Codable {
    /// European Portuguese. Brazilian spellings of numbers are read too.
    case portuguese
    /// English, in British or American wording.
    case english

    /// Portuguese for a Portuguese locale ("pt", "pt-PT", "pt-BR"), else English, the app's
    /// language for every other locale.
    public init(locale: Locale) {
        self = locale.language.languageCode == .portuguese ? .portuguese : .english
    }

    /// The language of a BCP 47 tag such as "pt-PT" or "en-GB", or `nil` when the tag is neither
    /// Portuguese nor English.
    public init?(languageTag: String) {
        let code = Locale.Language(identifier: languageTag).languageCode
        if code == .portuguese {
            self = .portuguese
        } else if code == .english {
            self = .english
        } else {
            return nil
        }
    }
}
