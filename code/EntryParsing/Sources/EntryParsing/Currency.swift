/// What a currency word or sign says about the currency of an amount.
enum CurrencyMention: Sendable, Hashable {
    /// One currency, by its ISO 4217 code: "euros", "€", "GBP", "yen".
    case code(String)
    /// "pounds", "quid", "£", "pence", "libras": the region's own pound when it has one (the
    /// default currency is a pound), else sterling.
    case pound
    /// "dollars", "bucks", "$", "dólares": the region's own dollar when it has one (the default
    /// currency is a dollar), else the US dollar.
    case dollar
    /// Slang for the local money, such as "paus": the default currency.
    case local
    /// A word several currencies share («coroas», «pesos», «rupias»): the default currency when
    /// it is one of `members`, else `fallback`. A qualifier after it («coroas suecas») names one.
    case family(Set<String>, fallback: String)
}

/// A currency said with an amount: what it means, and how it was worded.
struct SaidCurrency: Sendable, Hashable {
    var mention: CurrencyMention
    var wording: CurrencyWording

    /// `mention`, written as a sign ("$", "£", "€", "US$") when `isSign`, else as a word or code.
    init(_ mention: CurrencyMention, isSign: Bool) {
        self.mention = mention
        switch mention {
        case .code: wording = .named
        case .pound, .dollar: wording = isSign ? .poundOrDollarSign : .poundOrDollarWord
        case .local: wording = .localSlang
        case .family: wording = .currencyFamilyWord
        }
    }
}

/// The currency an amount ends up in, and how the sentence gave it.
struct ResolvedCurrency: Sendable, Hashable {
    var code: String
    var source: CurrencySource
}

/// Which currency an amount is in, and how many minor units that makes.
enum CurrencyRules {
    /// The currency when nothing else says one.
    static let fallbackCode = "EUR"

    /// Currencies called "pound".
    static let poundCurrencies: Set<String> = ["GBP", "GIP", "FKP", "SHP", "EGP", "LBP", "SYP", "SSP", "SDG"]

    /// Currencies called "dollar".
    static let dollarCurrencies: Set<String> = [
        "USD", "CAD", "AUD", "NZD", "SGD", "HKD", "TWD", "JMD", "BSD", "BBD", "BZD", "BMD", "KYD",
        "XCD", "TTD", "FJD", "SBD", "LRD", "NAD", "GYD", "SRD", "BND", "ZWL",
    ]

    /// `code` in upper case when it is three letters from A to Z, else EUR.
    static func normalized(_ code: String) -> String {
        let scalars = code.unicodeScalars
        guard scalars.count == 3, scalars.allSatisfy({ ("A"..."Z").contains($0) || ("a"..."z").contains($0) }) else {
            return fallbackCode
        }
        return code.uppercased()
    }

    /// The currency of each amount of a sentence, in order: the one said with it; else the one
    /// said with an earlier amount ("20 pounds at Tesco and 15 at Lidl" is all pounds); else
    /// `defaultCode`. Each comes with how the sentence gave it.
    static func resolve(_ said: [SaidCurrency?], defaultCode: String) -> [ResolvedCurrency] {
        let fallback = normalized(defaultCode)
        var current: (code: String, wording: CurrencyWording)?
        return said.map { said in
            if let said {
                let code = resolve(said.mention, defaultCode: fallback)
                current = (code, said.wording)
                return ResolvedCurrency(code: code, source: .said(said.wording))
            }
            if let current {
                return ResolvedCurrency(code: current.code, source: .carried(current.wording))
            }
            return ResolvedCurrency(code: fallback, source: .assumed)
        }
    }

    static func resolve(_ mention: CurrencyMention, defaultCode: String) -> String {
        switch mention {
        case .code(let code): code
        case .pound: poundCurrencies.contains(defaultCode) ? defaultCode : "GBP"
        case .dollar: dollarCurrencies.contains(defaultCode) ? defaultCode : "USD"
        case .local: defaultCode
        case .family(let members, let fallback): members.contains(defaultCode) ? defaultCode : fallback
        }
    }

    // MARK: Currency families

    /// Words several currencies share. The fallback is the one a person in Portugal most likely
    /// means when they do not say which: Swiss francs, Swedish crowns, Mexican pesos…
    static let francs = CurrencyMention.family(
        ["CHF", "XOF", "XAF", "XPF", "CDF", "GNF", "RWF", "BIF", "DJF", "KMF"], fallback: "CHF")
    static let crowns = CurrencyMention.family(["SEK", "NOK", "DKK", "CZK", "ISK"], fallback: "SEK")
    static let nordicKroner = CurrencyMention.family(["NOK", "DKK"], fallback: "NOK")
    static let pesos = CurrencyMention.family(
        ["MXN", "ARS", "CLP", "COP", "UYU", "PHP", "DOP", "CUP"], fallback: "MXN")
    static let rupees = CurrencyMention.family(["INR", "PKR", "LKR", "NPR", "MUR", "SCR"], fallback: "INR")
    static let dinars = CurrencyMention.family(
        ["TND", "DZD", "KWD", "BHD", "JOD", "RSD", "IQD", "LYD"], fallback: "TND")
    static let dirhams = CurrencyMention.family(["MAD", "AED"], fallback: "MAD")
    static let roubles = CurrencyMention.family(["RUB", "BYN"], fallback: "RUB")
    static let riyals = CurrencyMention.family(["SAR", "QAR", "OMR", "YER", "IRR"], fallback: "SAR")
    static let shillings = CurrencyMention.family(["KES", "UGX", "TZS", "SOS"], fallback: "KES")

    /// A qualifier table: each currency word, by folded spelling, with the words that say which
    /// currency it is («suíços», "canadian") and that currency's code.
    static func qualifiers(_ rows: [(words: [String], qualifiers: [String: String])]) -> [String: [String: String]] {
        var table: [String: [String: String]] = [:]
        for row in rows {
            for word in row.words {
                table[word, default: [:]].merge(row.qualifiers) { first, _ in first }
            }
        }
        return table
    }

    /// `codes` by each of its spellings: `["sueca", "suecas"]: "SEK"` → two keys.
    static func spellings(_ rows: [([String], String)]) -> [String: String] {
        var table: [String: String] = [:]
        for (words, code) in rows {
            for word in words { table[word] = code }
        }
        return table
    }

    /// The number of decimal digits of the currency's minor unit, from ISO 4217.
    ///
    /// The same table as MoneyKit's `CurrencyCode.minorUnitDigits` (EntryParsing depends on no
    /// other package): 2 for the euro, 0 for the yen, 3 for the Kuwaiti dinar, 2 for codes it does
    /// not list.
    static func minorUnitDigits(of code: String) -> Int {
        switch code {
        case "BIF", "CLP", "DJF", "GNF", "ISK", "JPY", "KMF", "KRW", "PYG",
             "RWF", "UGX", "UYI", "VND", "VUV", "XAF", "XOF", "XPF":
            0
        case "BHD", "IQD", "JOD", "KWD", "LYD", "OMR", "TND":
            3
        case "CLF", "UYW":
            4
        default:
            2
        }
    }

    /// An amount read in hundredths of the main unit (12,50 is 1250) as minor units of `code`:
    /// 1250 cents of a euro, 13 yen (rounded half up), 12500 fils of a Kuwaiti dinar.
    static func minorUnits(fromHundredths hundredths: Int64, currency code: String) -> Int64 {
        switch minorUnitDigits(of: code) {
        case 0: (hundredths + 50) / 100
        case 3: hundredths * 10
        case 4: hundredths * 100
        default: hundredths
        }
    }

    /// The inverse of ``minorUnits(fromHundredths:currency:)``, for entries built by hand: 13 yen
    /// is 1300 hundredths, 12500 fils 1250. Saturates instead of overflowing.
    static func hundredths(fromMinorUnits minorUnits: Int64, currency code: String) -> Int64 {
        switch minorUnitDigits(of: code) {
        case 0:
            let (value, overflow) = minorUnits.multipliedReportingOverflow(by: 100)
            return overflow ? (minorUnits < 0 ? .min : .max) : value
        case 3: return minorUnits / 10
        case 4: return minorUnits / 100
        default: return minorUnits
        }
    }
}
