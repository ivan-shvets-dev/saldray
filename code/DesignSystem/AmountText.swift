import MoneyKit
import SwiftUI

/// An amount of money in SF Pro Rounded, formatted for the environment's locale ("1480,00 €"),
/// that rolls its digits when the value changes.
///
/// Negative amounts show the system's minus ("-42,00 €"); pass `showsPlusSign` to show "+" on
/// income. The view sets no colour: apply `.foregroundStyle` at the call site
/// (``Theme/jadeText`` for income).
///
/// ```swift
/// AmountText(snapshot.remaining, style: .hero)
/// AmountText(transaction.signedMoney, showsPlusSign: true)
/// ```
struct AmountText: View {
    /// The size and weight of the amount.
    enum Style {
        /// The big number of a screen, such as "Restam 286,00 €". The "€" is drawn smaller.
        case hero
        /// A large figure in a card: title2, bold.
        case title
        /// A figure that leads a tile: headline.
        case headline
        /// A figure in a row: body, semibold.
        case body
        /// A secondary figure: subheadline.
        case subheadline
    }

    private let amount: Money
    private let style: Style
    private let showsPlusSign: Bool
    private let fractionDigits: Int?
    private let rolls: Bool

    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var heroPointSize: CGFloat = 46

    /// Creates an amount.
    /// - Parameters:
    ///   - fractionDigits: Decimal digits to show, or `nil` for the currency's own.
    ///   - rolls: Whether a change of amount rolls its digits; `false` while the caller counts the
    ///     amount frame by frame itself (a piggy's total, ``PiggyPlayback``).
    init(_ amount: Money, style: Style = .body, showsPlusSign: Bool = false, fractionDigits: Int? = nil, rolls: Bool = true) {
        self.amount = amount
        self.style = style
        self.showsPlusSign = showsPlusSign
        self.fractionDigits = fractionDigits
        self.rolls = rolls
    }

    var body: some View {
        Text(text)
            .font(font)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(style == .hero ? 0.5 : 0.75)
            // The value only tells the transition which way to roll; no money maths happens here.
            .contentTransition(rolls ? .numericText(value: Double(amount.minorUnits)) : .identity)
            // Reduce Motion: the new amount shows at once (``Motion``).
            .animation(rolls ? Motion.animation(Motion.content, reduceMotion: reduceMotion) : nil, value: amount)
    }

    private var text: AttributedString {
        var text = AppFormat.attributedMoney(
            amount,
            locale: locale,
            showsPlusSign: showsPlusSign,
            fractionDigits: fractionDigits
        )
        if style == .hero {
            let symbolFont = Font.system(size: heroPointSize * 0.62, weight: .semibold, design: .rounded)
            for (symbol, range) in text.runs[\.numberSymbol] where symbol == .currency {
                text[range].font = symbolFont
            }
        }
        return text
    }

    private var font: Font {
        switch style {
        case .hero: .system(size: heroPointSize, weight: .bold, design: .rounded)
        case .title: .rounded(.title2, weight: .bold)
        case .headline: .rounded(.headline, weight: .semibold)
        case .body: .rounded(.body, weight: .semibold)
        case .subheadline: .rounded(.subheadline, weight: .medium)
        }
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 12) {
        AmountText(Money(minorUnits: 28_600, currency: .eur), style: .hero)
        AmountText(Money(minorUnits: 2_383, currency: .eur), style: .title)
        AmountText(Money(minorUnits: -4_200, currency: .eur))
        AmountText(Money(minorUnits: 12_000, currency: .eur), showsPlusSign: true)
            .foregroundStyle(Theme.moneyInText)
        AmountText(Money(minorUnits: 1_248_000, currency: .eur), style: .headline)
    }
    .padding()
    .environment(\.locale, Locale(identifier: "pt_PT"))
}

#Preview("Libras, en-GB") {
    // A pound ledger in the United Kingdom: "£286.00", the symbol before the digits.
    VStack(alignment: .leading, spacing: 12) {
        AmountText(Money(minorUnits: 28_600, currency: .gbp), style: .hero)
        AmountText(Money(minorUnits: 2_383, currency: .gbp), style: .title)
        AmountText(Money(minorUnits: -4_200, currency: .gbp))
        AmountText(Money(minorUnits: 12_000, currency: .gbp), showsPlusSign: true)
            .foregroundStyle(Theme.moneyInText)
    }
    .padding()
    .environment(\.locale, Locale(identifier: "en_GB"))
}
