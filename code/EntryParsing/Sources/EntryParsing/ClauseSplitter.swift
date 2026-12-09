/// The words of one movement and its amount.
struct Clause: Sendable, Hashable {
    /// Token indices in order. Words that only join two parts ("e", ",") are kept when the parts
    /// were merged back together.
    var tokenIndices: [Int]
    var amount: AmountMatch
}

/// Cuts a sentence into one clause per amount of money.
///
/// 1. Break at punctuation and at "e", "depois" and "então" ("and", "then", "plus" and "also" in
///    English), except inside an amount ("42 euros e 50 cêntimos", "2 pounds and 50p").
/// 2. Put pieces without an amount back next to a neighbour: details ("com cartão", "ontem")
///    go to the movement before them; descriptions go to the neighbour that has none
///    ("comprei pão, 3 euros").
/// 3. Cut pieces with several amounts before each extra amount.
enum ClauseSplitter {
    private struct Piece {
        var indices: [Int]
        var amounts: [AmountMatch]
        /// Break tokens between this piece and the one before it.
        var joinBefore: [Int]
    }

    static func split(_ tokens: [Token], amounts: [AmountMatch], vocabulary: Vocabulary) -> [Clause] {
        let money = amounts.filter(\.isMoney)
        var amountOfToken: [Int: AmountMatch] = [:]
        for amount in money {
            for index in amount.tokenRange {
                amountOfToken[index] = amount
            }
        }

        // 1. Pieces between breaks.
        var pieces: [Piece] = []
        var current: [Int] = []
        var pendingJoin: [Int] = []
        func closePiece() {
            guard !current.isEmpty else { return }
            let found = uniqueAmounts(in: current, amountOfToken: amountOfToken)
            pieces.append(Piece(indices: current, amounts: found, joinBefore: pendingJoin))
            current = []
            pendingJoin = []
        }
        for index in tokens.indices {
            let token = tokens[index]
            let isBreak = amountOfToken[index] == nil
                && (token.isPunctuation || (token.isWord && vocabulary.clauseBreakWords.contains(token.folded)))
            if isBreak {
                closePiece()
                pendingJoin.append(index)
            } else {
                current.append(index)
            }
        }
        closePiece()

        // 2. Merge pieces without money into a neighbour.
        var index = 0
        while index < pieces.count {
            guard pieces[index].amounts.isEmpty else {
                index += 1
                continue
            }
            let piece = pieces[index]
            let hasPrevious = index > 0
            let hasNext = index + 1 < pieces.count
            guard hasPrevious || hasNext else {
                pieces.remove(at: index)
                continue
            }
            let intoNext: Bool
            if !hasPrevious {
                intoNext = true
            } else if !hasNext {
                intoNext = false
            } else if !describes(piece.indices, tokens, vocabulary: vocabulary)
                        || !describes(pieces[index - 1].indices, tokens, vocabulary: vocabulary) {
                intoNext = false
            } else {
                intoNext = !describes(pieces[index + 1].indices, tokens, vocabulary: vocabulary)
            }
            if intoNext {
                var next = pieces[index + 1]
                next.indices = piece.indices + next.joinBefore + next.indices
                next.amounts = piece.amounts + next.amounts
                next.joinBefore = piece.joinBefore
                pieces[index + 1] = next
            } else {
                var previous = pieces[index - 1]
                previous.indices += piece.joinBefore + piece.indices
                pieces[index - 1] = previous
            }
            pieces.remove(at: index)
        }

        // 3. One amount per clause.
        var clauses: [Clause] = []
        for piece in pieces {
            let sorted = piece.amounts.sorted { $0.tokenRange.lowerBound < $1.tokenRange.lowerBound }
            guard sorted.count > 1 else {
                if let amount = sorted.first {
                    clauses.append(Clause(tokenIndices: piece.indices, amount: amount))
                }
                continue
            }
            var cuts: [Int] = []
            for amount in sorted.dropFirst() {
                var cut = amount.tokenRange.lowerBound
                // Keep "paguei" ("I paid") with the amount that follows it.
                while let position = piece.indices.firstIndex(of: cut), position > 0 {
                    let previousIndex = piece.indices[position - 1]
                    let word = tokens[previousIndex].folded
                    guard tokens[previousIndex].isWord,
                          vocabulary.moneyVerbs.contains(word) || vocabulary.verbCompanions.contains(word) else { break }
                    cut = previousIndex
                }
                cuts.append(cut)
            }
            var start = 0
            for (offset, amount) in sorted.enumerated() {
                let end = offset < cuts.count ? (piece.indices.firstIndex(of: cuts[offset]) ?? piece.indices.count) : piece.indices.count
                let slice = Array(piece.indices[start..<max(start, end)])
                if !slice.isEmpty {
                    clauses.append(Clause(tokenIndices: slice, amount: amount))
                }
                start = max(start, end)
            }
        }
        return clauses
    }

    private static func uniqueAmounts(in indices: [Int], amountOfToken: [Int: AmountMatch]) -> [AmountMatch] {
        var seen: Set<Int> = []
        var found: [AmountMatch] = []
        for index in indices {
            guard let amount = amountOfToken[index], seen.insert(amount.numberIndex).inserted else { continue }
            found.append(amount)
        }
        return found
    }

    /// Whether the tokens say what the money was for, beyond verbs, dates and payment methods.
    static func describes(_ indices: [Int], _ tokens: [Token], vocabulary: Vocabulary) -> Bool {
        let run = indices.map { tokens[$0] }
        var functional: Set<Int> = []
        for match in vocabulary.payment.matches(in: run) {
            functional.formUnion(match.offsets)
        }
        for match in vocabulary.timeOfDay.matches(in: run) {
            functional.formUnion(match.offsets)
        }
        for (offset, token) in run.enumerated() where !functional.contains(offset) {
            guard token.isWord else { continue }
            if vocabulary.isFunctionalWord(token.folded) { continue }
            return true
        }
        return false
    }
}
