/// How a sentence wrote the currency of an amount.
public enum CurrencyWording: String, Sendable, Hashable, CaseIterable, Codable {
    /// A word, code or sign that names one currency: "euros", "€", "EUR", "USD", "US$", "R$",
    /// "yen", "francs", "sterling", "reais".
    case named
    /// A word for any pound or dollar: "pounds", "quid", "pence", "libras", "dollars", "bucks",
    /// "dólares". It is the region's own pound or dollar when the default currency is one, else
    /// sterling or the US dollar.
    case poundOrDollarWord
    /// A bare "£" or "$" sign, read like ``poundOrDollarWord``. A transcriber may write "$" for
    /// money said in another currency, so the app may take it as a guess.
    case poundOrDollarSign
    /// Slang for the local money ("paus"): the default currency.
    case localSlang
    /// A word several currencies share, said without the word that tells which: «coroas»,
    /// «pesos», «rupias», «francos», "kroner". It is the ledger's currency when that is one of
    /// them, else the most likely one (Swedish crowns, Mexican pesos…), so the app may take it as
    /// a guess. With the word after it («coroas suecas», «pesos mexicanos») it is ``named``.
    case currencyFamilyWord
}

/// How a sentence gave the currency of one of its amounts.
public enum CurrencySource: Sendable, Hashable, Codable {
    /// Said with this amount: "12 euros", "$12", "EUR 12".
    case said(CurrencyWording)
    /// Not said with this amount, but with an earlier one of the same sentence: the "15" of "20
    /// pounds at Tesco and 15 at Lidl".
    case carried(CurrencyWording)
    /// Said with neither this amount nor an earlier one: the context's
    /// ``ParsingContext/defaultCurrencyCode`` (the ledger's).
    case assumed

    /// Whether the currency was said with this very amount.
    public var isSaid: Bool {
        if case .said = self { true } else { false }
    }

    /// Whether the currency is the context's default because the sentence said none.
    public var isAssumed: Bool {
        self == .assumed
    }

    /// How the currency was written, with this amount or an earlier one; `nil` when assumed.
    public var wording: CurrencyWording? {
        switch self {
        case .said(let wording), .carried(let wording): wording
        case .assumed: nil
        }
    }

    /// Whether another reading of the same audio may suggest a different currency: the currency
    /// was assumed, or it is a pound or dollar word or bare sign ("$12", "20 dollars", "£5",
    /// "libras"), said with the amount or carried from an earlier one, which a transcriber may
    /// have heard or written for another currency. A currency named outright ("euros", "€",
    /// "USD", "US$") and local slang never are.
    public var isOpenToCorrection: Bool {
        switch wording {
        case nil, .poundOrDollarWord, .poundOrDollarSign, .currencyFamilyWord: true
        case .named, .localSlang: false
        }
    }
}

/// An amount of money found in a sentence, with its currency and how the sentence gave it.
///
/// ``EntryParser/moneyMentions(in:context:)`` lists them in the order said.
public struct MoneyMention: Sendable, Hashable {
    /// The amount as said, in hundredths of its currency's main unit: "12,50 €" is 1250, "$12"
    /// 1200 and "1500 yen" 150000. It does not depend on the currency, so the same amount in two
    /// transcripts of the same audio has the same hundredths.
    public var hundredths: Int64

    /// The amount in minor units of ``currencyCode``, as ``ParsedEntry/amountMinorUnits`` and
    /// ``EntryParser/moneyAmounts(in:context:)`` give it: 1250 cents, 1500 yen.
    public var minorUnits: Int64

    /// The ISO 4217 code of the amount: said with it, else said with an earlier amount, else the
    /// context's default.
    public var currencyCode: String

    /// How the sentence gave ``currencyCode``.
    public var currencySource: CurrencySource

    /// The words of the amount as written, with its currency when said next to it: "$12", "12
    /// euros", "EUR 12", "doze e cinquenta".
    public var text: String

    /// Whether the currency was said with this very amount.
    public var isCurrencySaid: Bool {
        currencySource.isSaid
    }

    /// The currency said with this amount, or `nil` when it was carried or assumed.
    public var saidCurrencyCode: String? {
        isCurrencySaid ? currencyCode : nil
    }

    /// Creates a mention.
    public init(hundredths: Int64, minorUnits: Int64, currencyCode: String, currencySource: CurrencySource, text: String = "") {
        self.hundredths = hundredths
        self.minorUnits = minorUnits
        self.currencyCode = currencyCode
        self.currencySource = currencySource
        self.text = text
    }

    /// Whether this mention, read from another transcript of the same audio, says `entry`'s
    /// amount (the same ``ParsedEntry/amountHundredths``) with a currency said with it that is
    /// not `entry`'s: the Portuguese transcript's "12 €" for the English "$12".
    ///
    /// Ask it only for an entry whose ``ParsedEntry/currencySource`` is
    /// ``CurrencySource/isOpenToCorrection``; which of the two currencies to keep is the app's
    /// choice.
    public func suggestsOtherCurrency(for entry: ParsedEntry) -> Bool {
        hundredths == entry.amountHundredths && isCurrencySaid && currencyCode != entry.currencyCode
    }
}
