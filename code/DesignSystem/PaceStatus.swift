import MoneyKit
import SwiftUI

/// Where day-to-day spending stands against the even pace of the cycle.
///
/// Built from MoneyKit's ``MonthSnapshot/paceDeltaPercentagePoints`` (spend share minus time
/// share), rounded to whole percentage points. The points drive colour and thresholds only:
/// the brief rules out showing them as "6%" (it reads as a relative figure), so the copy
/// compares the two shares instead (see ``PaceText``).
enum PaceStatus: Equatable {
    /// Spending is this many points below the even pace.
    case below(points: Int)
    /// Spending is within half a point of the even pace.
    case onPace
    /// Spending is this many points above the even pace.
    case above(points: Int)
    /// Spending passed the day-to-day budget.
    case overBudget

    /// The pace of a snapshot, or `nil` when it has no day-to-day budget to compare with.
    init?<CategoryID>(snapshot: MonthSnapshot<CategoryID>) {
        guard let spendProgress = snapshot.spendProgress,
              let delta = snapshot.paceDeltaPercentagePoints
        else { return nil }
        if spendProgress > 1 {
            self = .overBudget
            return
        }
        let points = delta.roundedToInt
        if points < 0 {
            self = .below(points: -points)
        } else if points > 0 {
            self = .above(points: points)
        } else {
            self = .onPace
        }
    }

    /// The colour of the money arc and of pace text fills.
    var tint: Color {
        switch self {
        case .below, .onPace: Theme.statusGood
        case .above: Theme.warning
        case .overBudget: Theme.overBudget
        }
    }

    /// The colour of pace text.
    var textTint: Color {
        switch self {
        case .below, .onPace: Theme.statusGoodText
        case .above: Theme.warningText
        case .overBudget: Theme.overBudgetText
        }
    }
}

/// The pace in words: "**Estás abaixo do ritmo:** já gastaste 54% do orçamento e vais no dia 19 de 31".
///
/// The status is drawn in the pace colour and the comparison in secondary text. Shows nothing
/// when the cycle has no day-to-day budget.
struct PaceText<CategoryID: Hashable & Sendable>: View {
    let snapshot: MonthSnapshot<CategoryID>

    @Environment(\.locale) private var locale

    var body: some View {
        if let pace = PaceStatus(snapshot: snapshot), let spent = snapshot.spendProgress {
            Text(sentence(pace: pace, spent: spent))
                .foregroundStyle(Theme.secondaryText)
        }
    }

    private func sentence(pace: PaceStatus, spent: Decimal) -> AttributedString {
        let spentText = AppFormat.percent(spent, locale: locale)
        // Build 10 (owner, 2 Dec): the day of the cycle reads better than «3% do mês». Today is day
        // `daysElapsed + 1` of `totalDays`.
        let day = snapshot.daysElapsed + 1
        let days = snapshot.period.totalDays
        var text: AttributedString = switch pace {
        case .below:
            AttributedString(localized: "**Estás abaixo do ritmo:** já gastaste \(spentText) do orçamento e vais no dia \(day) de \(days)", locale: locale)
        case .onPace:
            AttributedString(localized: "**Estás no ritmo:** já gastaste \(spentText) do orçamento e vais no dia \(day) de \(days)", locale: locale)
        case .above:
            AttributedString(localized: "**Estás acima do ritmo:** já gastaste \(spentText) do orçamento e vais no dia \(day) de \(days)", locale: locale)
        case .overBudget:
            AttributedString(localized: "**Passaste o orçamento do dia a dia:** já gastaste \(spentText) e vais no dia \(day) de \(days)", locale: locale)
        }
        for run in text.runs where run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true {
            text[run.range].foregroundColor = pace.textTint
        }
        return text
    }
}
