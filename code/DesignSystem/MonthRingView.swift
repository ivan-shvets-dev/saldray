import MoneyKit
import SwiftUI

/// The month ring: two concentric arcs that start at 12 o'clock and run clockwise.
///
/// - The thin outer arc is the share of the cycle's days that has passed, with a dot at "today".
/// - The thick inner arc is the share of the day-to-day budget already spent; the empty part of
///   the inner track is what is left. When the inner arc ends before the dot, spending is below
///   the even pace (the accent, ``Theme/statusGood``); past it, orange; over budget, red.
///
/// The centre shows the days left. VoiceOver reads one summary instead of the parts.
/// Size it from outside, for example `.frame(width: 112, height: 112)`.
struct MonthRingView: View {
    private let timeProgress: Double
    private let spendProgress: Double
    private let timeShare: Decimal
    private let spendShare: Decimal?
    private let daysRemaining: Int
    private let pace: PaceStatus?

    @Environment(\.locale) private var locale

    /// A ring for a MoneyKit snapshot.
    init<CategoryID>(snapshot: MonthSnapshot<CategoryID>) {
        timeShare = snapshot.timeProgress
        spendShare = snapshot.spendProgress
        timeProgress = snapshot.timeProgress.drawingValue
        spendProgress = snapshot.spendProgress?.drawingValue ?? 0
        daysRemaining = snapshot.daysRemaining
        pace = PaceStatus(snapshot: snapshot)
    }

    var body: some View {
        // Read here, in `body`, so the ring follows a new accent (Definições › Aparência).
        let moneyTint = pace?.tint ?? Theme.statusGood
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let dayWidth = max(3, side * 0.04)
            let moneyWidth = side * 0.13
            let moneyInset = dayWidth + side * 0.055 + moneyWidth / 2

            ZStack {
                // Days elapsed.
                Circle()
                    .inset(by: dayWidth / 2)
                    .stroke(Theme.track, lineWidth: dayWidth)
                Circle()
                    .inset(by: dayWidth / 2)
                    .trim(from: 0, to: clamped(timeProgress))
                    .stroke(Theme.dayArc, style: StrokeStyle(lineWidth: dayWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Circle()
                    .fill(.primary)
                    .frame(width: dayWidth * 2.4, height: dayWidth * 2.4)
                    .offset(y: -(side - dayWidth) / 2)
                    .rotationEffect(.degrees(360 * clamped(timeProgress)))

                // Money spent.
                Circle()
                    .inset(by: moneyInset)
                    .stroke(Theme.track, lineWidth: moneyWidth)
                Circle()
                    .inset(by: moneyInset)
                    .trim(from: 0, to: clamped(spendProgress))
                    .stroke(
                        moneyTint,
                        style: StrokeStyle(lineWidth: moneyWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))

                VStack(spacing: 0) {
                    Text(daysRemaining, format: .number)
                        .font(.system(size: side * 0.2, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(daysRemaining)))
                    (daysRemaining == 1 ? Text("dia") : Text("dias"))
                        .font(.system(size: side * 0.11, weight: .medium))
                        .foregroundStyle(Theme.secondaryText)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(.smooth(duration: 0.6), value: timeProgress)
        .animation(.smooth(duration: 0.6), value: spendProgress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Anel do mês"))
        .accessibilityValue(accessibilitySummary)
    }

    private var accessibilitySummary: Text {
        let days = AppFormat.percent(timeShare, locale: locale)
        let left = daysRemaining == 1 ? Text("Falta 1 dia.") : Text("Faltam \(daysRemaining) dias.")
        guard let spendShare else {
            return Text("Passaram \(days) dos dias do mês. \(left)")
        }
        let spent = AppFormat.percent(spendShare, locale: locale)
        return Text("Passaram \(days) dos dias do mês e gastaste \(spent) do orçamento do dia a dia. \(left)")
    }

    private func clamped(_ value: Double) -> Double {
        min(max(value, 0), 1)
    }
}
