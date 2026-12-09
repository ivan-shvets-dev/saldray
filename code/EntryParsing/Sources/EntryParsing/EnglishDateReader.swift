/// Reads English days: "today", "yesterday", "the day before yesterday", "this morning", "last
/// night", "3 days ago", "a week ago", "(on / last / this past) Monday", "on the 15th", "on 3
/// December", "3rd of December", "December 3rd", "Dec 3, 2026" and "December the third".
///
/// Weekdays and days of the month need ``ParsingContext/today``; without it they are recognised
/// but give no date, as in Portuguese.
enum EnglishDateReader {
    /// Spelled-out ordinals, for days of the month: "the third", "December twenty-first".
    static let ordinalWords: [String: Int] = [
        "first": 1, "second": 2, "third": 3, "fourth": 4, "fifth": 5, "sixth": 6, "seventh": 7,
        "eighth": 8, "ninth": 9, "tenth": 10, "eleventh": 11, "twelfth": 12, "thirteenth": 13,
        "fourteenth": 14, "fifteenth": 15, "sixteenth": 16, "seventeenth": 17, "eighteenth": 18,
        "nineteenth": 19, "twentieth": 20, "thirtieth": 30,
    ]

    /// Words after a weekday that only say the part of the day: "Monday night".
    private static let partsOfDay: Set<String> = ["morning", "afternoon", "evening", "night", "lunchtime"]

    static func read(_ run: [Token], vocabulary: Vocabulary, context: ParsingContext) -> (mention: DateMention?, consumed: Set<Int>) {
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
            if word == "today" {
                record(DateMention(daysAgo: 0, offsets: [offset]))
            } else if word == "yesterday" {
                record(DateMention(daysAgo: 1, offsets: [offset]))
            } else if let weekday = vocabulary.weekdays[word] {
                record(weekdayMention(weekday, in: run, at: offset, context: context))
            } else if let mention = monthDate(in: run, at: offset, vocabulary: vocabulary, context: context)
                ?? ago(in: run, at: offset)
                ?? dayOfMonth(in: run, at: offset, context: context) {
                record(mention)
            }
        }
        return (first, consumed)
    }

    /// "Monday", "on Monday", "last Monday", "this past Monday night".
    private static func weekdayMention(_ weekday: Int, in run: [Token], at offset: Int, context: ParsingContext) -> DateMention {
        var offsets: Set<Int> = [offset]
        var isLastWeek = false
        var lead = offset - 1
        if lead >= 0, ["last", "past"].contains(run[lead].folded) {
            offsets.insert(lead)
            isLastWeek = true
            lead -= 1
        }
        if lead >= 0, ["on", "this"].contains(run[lead].folded) {
            offsets.insert(lead)
        }
        if offset + 1 < run.count, partsOfDay.contains(run[offset + 1].folded) {
            offsets.insert(offset + 1)
        }
        let days = context.today.map { DateReader.daysAgo(weekday: weekday, today: $0, lastWeek: isLastWeek) }
        return DateMention(daysAgo: days, offsets: offsets)
    }

    /// "3 December", "3rd of December", "the third of December", "December 3", "December 3rd",
    /// "December the 3rd", "Dec twenty-first", with an optional year after.
    private static func monthDate(in run: [Token], at offset: Int, vocabulary: Vocabulary, context: ParsingContext) -> DateMention? {
        var offsets: Set<Int>
        let day: Int
        let month: Int
        var end: Int
        if let month0 = vocabulary.months[run[offset].isWord ? run[offset].folded : ""] {
            // Month first.
            var dayStart = offset + 1
            if dayStart < run.count, run[dayStart].folded == "the" { dayStart += 1 }
            guard let (value, dayEnd) = dayValue(in: run, at: dayStart) else { return nil }
            month = month0
            day = value
            offsets = Set(offset..<dayEnd)
            end = dayEnd
        } else if let (value, dayEnd) = dayValue(in: run, at: offset) {
            // Day first.
            var monthAt = dayEnd
            if monthAt < run.count, run[monthAt].folded == "of" { monthAt += 1 }
            guard monthAt < run.count, run[monthAt].isWord, let month0 = vocabulary.months[run[monthAt].folded] else { return nil }
            month = month0
            day = value
            offsets = Set(offset...monthAt)
            end = monthAt + 1
        } else {
            return nil
        }
        // "December 3, 2026", "3 December 2026".
        if end < run.count, run[end].isPunctuation, run[end].text == ",", end + 1 < run.count, isYear(run[end + 1]) {
            offsets.formUnion([end, end + 1])
        } else if end < run.count, isYear(run[end]) {
            offsets.insert(end)
        }
        let start = offsets.min() ?? offset
        if start > 0, run[start - 1].folded == "the" {
            offsets.insert(start - 1)
        }
        if let lead = offsets.min(), lead > 0, run[lead - 1].folded == "on" {
            offsets.insert(lead - 1)
        }
        let days = context.today.flatMap { DateReader.daysAgo(day: day, month: month, today: $0) }
        return DateMention(daysAgo: days, offsets: offsets)
    }

    /// "3 days ago", "three days ago", "a week ago", "two weeks ago", "a couple of days ago".
    private static func ago(in run: [Token], at offset: Int) -> DateMention? {
        var count: Int?
        var unitAt = offset + 1
        if let value = run[offset].number?.integerValue, (1...366).contains(value) {
            count = Int(value)
        } else if ["a", "an", "one"].contains(run[offset].folded) {
            count = 1
            if offset + 2 < run.count, run[offset + 1].folded == "couple", run[offset + 2].folded == "of" {
                count = 2
                unitAt = offset + 3
            }
        }
        guard let count, unitAt + 1 < run.count, run[unitAt + 1].folded == "ago" else { return nil }
        let unit = run[unitAt].folded
        let days: Int
        if ["day", "days"].contains(unit) {
            days = count
        } else if ["week", "weeks"].contains(unit) {
            days = count * 7
        } else {
            return nil
        }
        return DateMention(daysAgo: days, offsets: Set(offset...(unitAt + 1)))
    }

    /// "the 15th", "on the 3rd", "on the 15", "on the third".
    private static func dayOfMonth(in run: [Token], at offset: Int, context: ParsingContext) -> DateMention? {
        guard offset > 0, run[offset - 1].folded == "the" else { return nil }
        let hasOn = offset > 1 && run[offset - 2].folded == "on"
        let token = run[offset]
        let value: Int
        if let ordinal = token.ordinal {
            value = ordinal
        } else if hasOn, let number = token.number?.integerValue, number <= 31 {
            // "on the 15": the amount scanner reads it as a day too.
            value = Int(number)
        } else if hasOn, token.isWord, let ordinal = ordinalWords[token.folded] ?? hyphenatedOrdinal(token.folded) {
            value = ordinal
        } else {
            return nil
        }
        guard (1...31).contains(value) else { return nil }
        var offsets: Set<Int> = [offset - 1, offset]
        if hasOn { offsets.insert(offset - 2) }
        let days = context.today.flatMap { DateReader.daysAgo(dayOfMonth: value, today: $0) }
        return DateMention(daysAgo: days, offsets: offsets)
    }

    /// A day of the month at `offset`: "3", "3rd", "third", "twenty-first" or "twenty first".
    private static func dayValue(in run: [Token], at offset: Int) -> (Int, Int)? {
        guard offset < run.count else { return nil }
        let token = run[offset]
        var value: Int?
        var end = offset + 1
        if let ordinal = token.ordinal {
            value = ordinal
        } else if let number = token.number, number.isSpelledOut, let tens = number.integerValue, tens == 20 || tens == 30,
                  offset + 1 < run.count, let unit = ordinalWords[run[offset + 1].folded], unit < 10 {
            // "twenty first": "twenty" was read as a number.
            value = Int(tens) + unit
            end = offset + 2
        } else if let number = token.number?.integerValue {
            value = Int(number)
        } else if token.isWord {
            value = ordinalWords[token.folded] ?? hyphenatedOrdinal(token.folded)
        }
        guard let value, (1...31).contains(value) else { return nil }
        return (value, end)
    }

    /// "twenty-first" is 21.
    private static func hyphenatedOrdinal(_ word: String) -> Int? {
        let parts = word.split(separator: "-")
        guard parts.count == 2, let tens = EnglishNumberWords.tens[String(parts[0])],
              let unit = ordinalWords[String(parts[1])], unit < 10 else { return nil }
        return tens + unit
    }

    private static func isYear(_ token: Token) -> Bool {
        guard let value = token.number?.integerValue else { return false }
        return (1900...2099).contains(value)
    }
}
