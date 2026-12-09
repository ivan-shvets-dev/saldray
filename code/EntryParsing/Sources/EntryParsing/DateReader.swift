import Foundation

/// A day mentioned in a clause.
struct DateMention: Sendable, Hashable {
    /// Days before today, or `nil` when the words need a ``ParsingContext/today`` that is missing.
    var daysAgo: Int?
    /// The offsets in the run that say it.
    var offsets: Set<Int>
}

/// Reads the day of a clause.
///
/// - Portuguese: "hoje", "ontem", "anteontem", "antes de ontem", "há 3 dias", "há uma semana",
///   "na sexta(-feira) (passada)", "no dia 15", "19 de novembro" and "esta manhã".
/// - English: see ``EnglishDateReader``.
enum DateReader {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// The first date mentioned in `run`, plus the offsets of every date and part-of-day word.
    static func read(_ run: [Token], vocabulary: Vocabulary, context: ParsingContext) -> (mention: DateMention?, consumed: Set<Int>) {
        switch vocabulary.language {
        case .portuguese: readPortuguese(run, vocabulary: vocabulary, context: context)
        case .english: EnglishDateReader.read(run, vocabulary: vocabulary, context: context)
        }
    }

    private static func readPortuguese(_ run: [Token], vocabulary: Vocabulary, context: ParsingContext) -> (mention: DateMention?, consumed: Set<Int>) {
        var consumed: Set<Int> = []
        var first: DateMention?
        func record(_ mention: DateMention) {
            consumed.formUnion(mention.offsets)
            if first == nil { first = mention }
        }

        for match in vocabulary.timeOfDay.matches(in: run) {
            consumed.formUnion(match.offsets)
            if let days = match.phrase.value {
                record(DateMention(daysAgo: days, offsets: Set(match.offsets)))
            }
        }

        var offset = 0
        while offset < run.count {
            defer { offset += 1 }
            guard !consumed.contains(offset) else { continue }
            let word = run[offset].isWord ? run[offset].folded : ""
            let next = offset + 1 < run.count ? run[offset + 1].folded : ""
            let afterNext = offset + 2 < run.count ? run[offset + 2].folded : ""

            switch word {
            case "hoje":
                record(DateMention(daysAgo: 0, offsets: [offset]))
            case "ontem":
                record(DateMention(daysAgo: 1, offsets: [offset]))
            case "anteontem":
                record(DateMention(daysAgo: 2, offsets: [offset]))
            case "antes" where next == "de" && afterNext == "ontem":
                record(DateMention(daysAgo: 2, offsets: [offset, offset + 1, offset + 2]))
            case "ha":
                guard offset + 2 < run.count else { continue }
                let count: Int? = run[offset + 1].number?.integerValue.map(Int.init)
                    ?? (["um", "uma"].contains(next) ? 1 : nil)
                guard let count else { continue }
                if ["dia", "dias"].contains(afterNext) {
                    record(DateMention(daysAgo: count, offsets: [offset, offset + 1, offset + 2]))
                } else if ["semana", "semanas"].contains(afterNext) {
                    record(DateMention(daysAgo: count * 7, offsets: [offset, offset + 1, offset + 2]))
                }
            case "dia":
                guard let value = run[safe: offset + 1]?.number?.integerValue, (1...31).contains(value) else { continue }
                var offsets: Set<Int> = [offset, offset + 1]
                if offset > 0, ["no", "a"].contains(run[offset - 1].folded) { offsets.insert(offset - 1) }
                record(DateMention(daysAgo: context.today.flatMap { daysAgo(dayOfMonth: Int(value), today: $0) }, offsets: offsets))
            default:
                if let weekday = vocabulary.weekdays[word] {
                    var offsets: Set<Int> = [offset]
                    if offset > 0, ["na", "no", "nesta", "neste", "esta", "este", "ultima", "ultimo"].contains(run[offset - 1].folded) {
                        offsets.insert(offset - 1)
                    }
                    var end = offset + 1
                    if end < run.count, run[end].folded == "feira" {
                        offsets.insert(end)
                        end += 1
                    }
                    var isLastWeek = false
                    if end < run.count, ["passada", "passado"].contains(run[end].folded) {
                        offsets.insert(end)
                        isLastWeek = true
                    }
                    let days = context.today.map { daysAgo(weekday: weekday, today: $0, lastWeek: isLastWeek) }
                    record(DateMention(daysAgo: days, offsets: offsets))
                } else if let value = run[offset].number?.integerValue, (1...31).contains(value), next == "de",
                          let month = vocabulary.months[afterNext] {
                    var offsets: Set<Int> = [offset, offset + 1, offset + 2]
                    if offset + 4 < run.count, run[offset + 3].folded == "de", run[offset + 4].number != nil {
                        offsets.formUnion([offset + 3, offset + 4])
                    }
                    let days = context.today.flatMap { daysAgo(day: Int(value), month: month, today: $0) }
                    record(DateMention(daysAgo: days, offsets: offsets))
                }
            }
        }
        return (first, consumed)
    }

    private static func date(_ day: ParsingDay) -> Date? {
        calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day))
    }

    private static func days(from start: Date, to end: Date) -> Int? {
        calendar.dateComponents([.day], from: start, to: end).day
    }

    static func daysAgo(weekday: Int, today: ParsingDay, lastWeek: Bool) -> Int {
        guard let todayDate = date(today) else { return 0 }
        let todayWeekday = calendar.component(.weekday, from: todayDate)
        let difference = (todayWeekday - weekday + 7) % 7
        return difference == 0 && lastWeek ? 7 : difference
    }

    static func daysAgo(dayOfMonth: Int, today: ParsingDay) -> Int? {
        guard let todayDate = date(today) else { return nil }
        if dayOfMonth <= today.day {
            return today.day - dayOfMonth
        }
        // A day after today's is in the previous month, capped at its length.
        guard let previousMonth = calendar.date(byAdding: .month, value: -1, to: todayDate),
              let range = calendar.range(of: .day, in: .month, for: previousMonth)
        else { return nil }
        var components = calendar.dateComponents([.year, .month], from: previousMonth)
        components.day = min(dayOfMonth, range.upperBound - 1)
        guard let target = calendar.date(from: components) else { return nil }
        return days(from: target, to: todayDate)
    }

    static func daysAgo(day: Int, month: Int, today: ParsingDay) -> Int? {
        guard let todayDate = date(today) else { return nil }
        var year = today.year
        if month > today.month || (month == today.month && day > today.day) {
            year -= 1
        }
        guard let target = calendar.date(from: DateComponents(year: year, month: month, day: day)),
              calendar.component(.day, from: target) == day
        else { return nil }
        return days(from: target, to: todayDate)
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
