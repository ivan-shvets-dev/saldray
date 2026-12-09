import Foundation

/// Whether money went out or came in.
public enum EntryKind: String, Sendable, Hashable, CaseIterable, Codable {
    /// Money spent.
    case expense
    /// Money received.
    case income
}

/// How a movement was paid, when the sentence says so.
///
/// The raw values match LedgerModels' `PaymentMethod`, so the app converts with
/// `PaymentMethod(rawValue: hint.rawValue)`.
public enum PaymentMethodHint: String, Sendable, Hashable, CaseIterable, Codable {
    /// MB WAY.
    case mbway
    /// A debit or credit card.
    case card
    /// Multibanco: an ATM, or a payment by entity and reference.
    case multibanco
    /// Notes and coins.
    case cash
    /// A bank transfer.
    case transfer
    /// A SEPA direct debit.
    case directDebit
    /// Apple Pay.
    case applePay
    /// A meal card (cartão refeição).
    case mealCard
}

/// One of the default categories, named by its LedgerModels seed key.
///
/// The app looks the category up with `LedgerCategory.defaultKey == hint.rawValue` (a copy's
/// `seedKey` also holds its iCloud mark, LedgerModels' `DefaultCategoryKey`).
public enum CategoryHint: String, Sendable, Hashable, CaseIterable, Codable {
    case groceries = "expense.groceries"
    case restaurants = "expense.restaurants"
    case fuel = "expense.fuel"
    case transport = "expense.transport"
    case tolls = "expense.tolls"
    case housing = "expense.housing"
    case condominium = "expense.condominium"
    case utilities = "expense.utilities"
    case telecom = "expense.telecom"
    case insurance = "expense.insurance"
    case health = "expense.health"
    case education = "expense.education"
    case leisure = "expense.leisure"
    case shopping = "expense.shopping"
    case subscriptions = "expense.subscriptions"
    case otherExpense = "expense.other"
    case salary = "income.salary"
    case freelance = "income.freelance"
    case allowances = "income.allowances"
    /// «Mesada»: money from parents or family (since build 4).
    case pocketMoney = "income.pocketMoney"
    /// «Bolsa»: a study or research grant (since build 4).
    case grant = "income.grant"
    /// «Pensão»: a retirement, old-age or survivor's pension (since build 4).
    case pension = "income.pension"
    case otherIncome = "income.other"

    /// Whether the category groups spending or income.
    public var kind: EntryKind {
        rawValue.hasPrefix("income.") ? .income : .expense
    }
}

/// A field of a ``ParsedEntry`` that the parser can guess rather than read.
public enum EntryField: String, Sendable, Hashable, CaseIterable, Codable {
    /// Expense or income.
    case kind
    /// The merchant or description.
    case title
    /// The category.
    case category
    /// The payment method.
    case paymentMethod
    /// The day.
    case date
    /// The currency: listed when the amount's currency is the context's default because the
    /// sentence said none, neither with the amount nor with an earlier one
    /// (``CurrencySource/assumed``), and the context asks for it
    /// (``ParsingContext/marksDefaultCurrencyAsInferred``).
    case currency
}

/// One movement found in a sentence, such as "42 euros no Continente".
///
/// Fields the sentence does not mention are `nil`. A field the parser filled in by itself, such
/// as the category of "Continente", is listed in ``inferredFields`` so the app can show it as a
/// suggestion.
public struct ParsedEntry: Sendable, Hashable {
    /// Expense or income.
    public var kind: EntryKind

    /// The amount in minor units of ``currencyCode`` (cents, pence; whole yen), always above
    /// zero.
    public var amountMinorUnits: Int64

    /// The ISO 4217 code of the amount: the currency said with it ("7 euros", "£12.50", "12
    /// quid", "EUR 12"), else the one said with an earlier amount of the sentence, else the
    /// context's ``ParsingContext/defaultCurrencyCode``. ``currencySource`` says which.
    public var currencyCode: String

    /// How the sentence gave ``currencyCode``: said with this amount, carried from an earlier
    /// one, or assumed (the default), and in which words ("euros", "$", "dollars").
    public var currencySource: CurrencySource

    /// The amount as said, in hundredths of its currency's main unit: "12,50" is 1250 and "1500
    /// yen" is 150000, while ``amountMinorUnits`` is 1500 for the yen. It does not depend on the
    /// currency, so it compares the same amount across two transcripts of the same audio
    /// (``MoneyMention/suggestsOtherCurrency(for:)``).
    public var amountHundredths: Int64

    /// The merchant or description, such as "Continente" or "Jantar com a Rita".
    public var title: String?

    /// What else was said about it, when the title is a known merchant: "fruta e peixe" in
    /// "30 euros no Continente em fruta e peixe".
    public var note: String?

    /// The most likely default category, or `nil` when nothing points to one.
    public var category: CategoryHint?

    /// The payment method, only when the sentence says it.
    public var paymentMethod: PaymentMethodHint?

    /// How many days before today the movement happened (0 is today), only when the sentence
    /// says it ("hoje", "ontem", "há 3 dias", "na sexta"; "yesterday", "last Monday").
    public var daysAgo: Int?

    /// The fields the parser guessed instead of reading them.
    public var inferredFields: Set<EntryField>

    /// The words of the sentence this entry came from.
    public var clause: String

    /// Creates an entry.
    ///
    /// - Parameters:
    ///   - currencySource: how the sentence gave the currency. Without one, an entry whose
    ///     `inferredFields` hold ``EntryField/currency`` is ``CurrencySource/assumed``, and any
    ///     other states its currency (``CurrencySource/said(_:)`` with
    ///     ``CurrencyWording/named``), as entries built by hand did before.
    ///   - amountHundredths: the amount as said, in hundredths. Without it, it is worked out from
    ///     `amountMinorUnits` and the currency's minor-unit digits (1500 yen is 150000).
    public init(
        kind: EntryKind,
        amountMinorUnits: Int64,
        currencyCode: String = "EUR",
        title: String? = nil,
        note: String? = nil,
        category: CategoryHint? = nil,
        paymentMethod: PaymentMethodHint? = nil,
        daysAgo: Int? = nil,
        inferredFields: Set<EntryField> = [],
        clause: String = "",
        currencySource: CurrencySource? = nil,
        amountHundredths: Int64? = nil
    ) {
        self.kind = kind
        self.amountMinorUnits = amountMinorUnits
        self.currencyCode = currencyCode
        self.currencySource = currencySource ?? (inferredFields.contains(.currency) ? .assumed : .said(.named))
        self.amountHundredths = amountHundredths
            ?? CurrencyRules.hundredths(fromMinorUnits: amountMinorUnits, currency: CurrencyRules.normalized(currencyCode))
        self.title = title
        self.note = note
        self.category = category
        self.paymentMethod = paymentMethod
        self.daysAgo = daysAgo
        self.inferredFields = inferredFields
        self.clause = clause
    }
}

/// A Gregorian calendar day, without a time zone.
public struct ParsingDay: Sendable, Hashable {
    public let year: Int
    public let month: Int
    public let day: Int

    /// Creates a day.
    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }
}

/// What the parser needs to know about the moment and the place the sentence was said.
public struct ParsingContext: Sendable, Hashable {
    /// Today, to resolve "na sexta", "dia 15", "19 de novembro", "last Monday" and "December
    /// 3rd". Without it those words are recognised but give no date.
    public var today: ParsingDay?

    /// The ISO 4217 code of amounts said without a currency ("paid 40 for petrol", "paguei 15 do
    /// jantar"): the currency of the device's region. Three letters in any case; anything else
    /// reads as EUR.
    ///
    /// It also settles "pounds", "dollars", "£" and "$": they mean the region's own pound or
    /// dollar when this is one ("dollars" is CAD in Canada), else GBP and USD.
    public var defaultCurrencyCode: String

    /// Whether an entry whose currency is ``defaultCurrencyCode`` because the sentence said none
    /// (``CurrencySource/assumed``) lists ``EntryField/currency`` in
    /// ``ParsedEntry/inferredFields``, so the app can show the currency as a guess.
    ///
    /// Off by default, so callers that read `inferredFields` as before see no change.
    /// ``ParsedEntry/currencySource`` says ``CurrencySource/assumed`` either way.
    public var marksDefaultCurrencyAsInferred = false

    /// Creates a context. Without a currency, amounts said without one are euros, as before.
    public init(today: ParsingDay? = nil, defaultCurrencyCode: String = "EUR") {
        self.today = today
        self.defaultCurrencyCode = CurrencyRules.normalized(defaultCurrencyCode)
    }

    /// Creates a context that also says whether an assumed currency is listed among an entry's
    /// guesses (``marksDefaultCurrencyAsInferred``). Voice and typed capture pass `true`.
    public init(today: ParsingDay? = nil, defaultCurrencyCode: String, marksDefaultCurrencyAsInferred: Bool) {
        self.init(today: today, defaultCurrencyCode: defaultCurrencyCode)
        self.marksDefaultCurrencyAsInferred = marksDefaultCurrencyAsInferred
    }

    /// Creates a context whose default currency is the currency of `locale`'s region (EUR when it
    /// has none). Pass the device's locale (`Locale.current`), not the speech transcriber's. Once
    /// the ledger has a currency of its own, pass that one to ``init(today:defaultCurrencyCode:)``
    /// instead, so that amounts said without a currency are in the ledger's.
    public init(today: ParsingDay? = nil, locale: Locale) {
        self.init(today: today, defaultCurrencyCode: locale.currency?.identifier ?? CurrencyRules.fallbackCode)
    }
}
