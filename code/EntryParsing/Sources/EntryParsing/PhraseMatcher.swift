/// A phrase found in a run of tokens.
struct PhraseMatch<Value: Sendable>: Sendable {
    /// Offsets in the run, not token indices.
    var offsets: Range<Int>
    var phrase: Phrase<Value>
}

/// Finds phrases in a run of tokens, longest first, without overlaps.
struct PhraseMatcher<Value: Sendable>: Sendable {
    private let phrasesByFirstWord: [String: [Phrase<Value>]]
    /// Whether the phrase's last word may carry an English possessive: "Tesco's" for "Tesco".
    private let allowsPossessive: Bool

    init(_ phrases: [Phrase<Value>], allowsPossessive: Bool = false) {
        var grouped: [String: [Phrase<Value>]] = [:]
        for phrase in phrases where !phrase.words.isEmpty {
            grouped[phrase.words[0], default: []].append(phrase)
        }
        phrasesByFirstWord = grouped.mapValues { $0.sorted { $0.words.count > $1.words.count } }
        self.allowsPossessive = allowsPossessive
    }

    /// Every match in `run`, left to right. Only word tokens can match.
    func matches(in run: [Token]) -> [PhraseMatch<Value>] {
        var found: [PhraseMatch<Value>] = []
        var offset = 0
        while offset < run.count {
            if run[offset].isWord, let match = longestMatch(in: run, at: offset) {
                found.append(match)
                offset = match.offsets.upperBound
            } else {
                offset += 1
            }
        }
        return found
    }

    /// The longest phrase that starts at `offset`, if any.
    func match(in run: [Token], at offset: Int) -> PhraseMatch<Value>? {
        guard run.indices.contains(offset), run[offset].isWord else { return nil }
        return longestMatch(in: run, at: offset)
    }

    private func longestMatch(in run: [Token], at offset: Int) -> PhraseMatch<Value>? {
        var candidates = phrasesByFirstWord[run[offset].folded] ?? []
        if allowsPossessive, let stem = Self.possessiveStem(of: run[offset].folded), let more = phrasesByFirstWord[stem] {
            candidates = (candidates + more.filter { $0.words.count == 1 }).sorted { $0.words.count > $1.words.count }
        }
        for phrase in candidates {
            let end = offset + phrase.words.count
            guard end <= run.count else { continue }
            let window = run[offset..<end]
            guard window.allSatisfy(\.isWord), zip(window.indices, phrase.words).allSatisfy({ index, word in
                run[index].folded == word
                    || (allowsPossessive && index == end - 1 && Self.possessiveStem(of: run[index].folded) == word)
            }) else {
                continue
            }
            if let exact = phrase.exactText {
                guard window.map(\.text).joined(separator: " ") == exact else { continue }
            }
            return PhraseMatch(offsets: offset..<end, phrase: phrase)
        }
        return nil
    }

    /// "tesco" for "tesco's".
    private static func possessiveStem(of word: String) -> String? {
        word.count > 2 && word.hasSuffix("'s") ? String(word.dropLast(2)) : nil
    }
}
