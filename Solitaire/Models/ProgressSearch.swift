import Foundation

extension GameSnapshot {
    /// Whether some sequence of moves can still turn over a hidden card, play a
    /// card from the deck, or clear the board. Moves that only rearrange face-up
    /// cards don't count on their own, so a game that can only go in circles is
    /// stuck. The search answers true if it gives up, after visiting `limit`
    /// positions or when its task is cancelled.
    func canMakeProgress(limit: Int = 100_000) -> Bool {
        ProgressSearch(self).canMakeProgress(limit: limit)
    }

    /// The first board move on a shortest sequence that turns over a hidden
    /// card, clears an all-face-up board, or makes a reachable deck card
    /// playable. Returns `nil` when no board move makes progress (or if the
    /// search hits `limit` or is cancelled).
    func firstProgressMove(limit: Int = 100_000) -> MoveHint? {
        ProgressSearch(self).firstProgressMove(limit: limit)
    }

    /// Whether drawing or recycling can bring a card to the top of the waste
    /// that can immediately be placed on the current board.
    func hasPlayableReachableDeckCard() -> Bool {
        let search = ProgressSearch(self)
        return search.hasPlayableDeckCard
    }

    /// The cards drawing can bring to the top of the waste. Until a card leaves
    /// the deck, every pass after a recycle draws the same cards.
    fileprivate func reachableDeckCards() -> [Card] {
        var cards = Array(waste.suffix(1))
        var stock = self.stock
        var waste = self.waste
        for _ in 0..<2 {
            while !stock.isEmpty {
                for _ in 0..<drawCount.rawValue where !stock.isEmpty {
                    waste.append(stock.removeLast())
                }
                cards.append(waste[waste.count - 1])
            }
            while let card = waste.popLast() {
                stock.append(card)
            }
        }
        return cards
    }
}

/// Searches the positions reachable by moving face-up cards around the tableau
/// and foundations. Turning over a card ends the search, so the hidden cards
/// under each column never change.
///
/// Each position is a flat byte array: the top rank of each suit's foundation,
/// then each column's face-up card count followed by its cards.
private struct ProgressSearch {
    private let hiddenCounts: [Int]
    /// Columns without hidden cards. Positions keep them sorted by their first
    /// card, so rearranging them doesn't make a new position.
    private let openColumns: [Int]
    private let deckCards: [UInt8]
    /// No hidden cards and an empty deck, so clearing the board wins.
    private let onlyFaceUpCardsLeft: Bool
    private let hasHiddenTopCard: Bool
    private let startColumns: [[UInt8]]
    private let startFoundations: [UInt8]
    private let foundationSlots: [Int]
    private let firstEmptyFoundation: Int?

    init(_ game: GameSnapshot) {
        let hiddenCounts = game.tableau.map { pile in pile.prefix { !$0.isFaceUp }.count }
        let columns = zip(game.tableau, hiddenCounts).map { pile, hiddenCount in
            pile.dropFirst(hiddenCount).map(\.code)
        }
        var foundations: [UInt8] = [0, 0, 0, 0]
        var foundationSlots = [-1, -1, -1, -1]
        for (slot, pile) in game.foundations.enumerated() {
            guard let card = pile.last?.code else { continue }
            if card.rank >= foundations[card.suit] {
                foundations[card.suit] = card.rank
                foundationSlots[card.suit] = slot
            }
        }

        self.hiddenCounts = hiddenCounts
        openColumns = hiddenCounts.indices.filter { hiddenCounts[$0] == 0 }
        deckCards = game.reachableDeckCards().map(\.code)
        onlyFaceUpCardsLeft = game.stock.isEmpty && game.waste.isEmpty && openColumns.count == hiddenCounts.count
        hasHiddenTopCard = zip(columns, hiddenCounts).contains { $0.isEmpty && $1 > 0 }
        startColumns = columns
        startFoundations = foundations
        self.foundationSlots = foundationSlots
        firstEmptyFoundation = game.foundations.firstIndex(where: \.isEmpty)
    }

    var hasPlayableDeckCard: Bool {
        deckCards.contains { canPlace($0, startColumns, startFoundations) }
    }

    func canMakeProgress(limit: Int) -> Bool {
        if hasHiddenTopCard { return true }
        let start = encode(startColumns, startFoundations)
        var seen: Set<[UInt8]> = [start]
        var pending = [start]
        var visited = 0

        while let position = pending.popLast() {
            visited += 1
            if visited.isMultiple(of: 1_024), Task.isCancelled { return true }

            let (columns, foundations) = decode(position)
            if onlyFaceUpCardsLeft, columns.allSatisfy(\.isEmpty) { return true }
            if deckCards.contains(where: { canPlace($0, columns, foundations) }) { return true }
            guard let nextPositions = nextPositions(columns, foundations) else { return true }
            for next in nextPositions where seen.insert(next).inserted {
                guard seen.count <= limit else { return true }
                pending.append(next)
            }
        }
        return false
    }

    func firstProgressMove(limit: Int) -> MoveHint? {
        for column in hiddenCounts.indices where startColumns[column].isEmpty && hiddenCounts[column] > 0 {
            return .flip(column: column, index: hiddenCounts[column] - 1)
        }
        if onlyFaceUpCardsLeft, startColumns.allSatisfy(\.isEmpty) { return nil }

        let start = encode(startColumns, startFoundations)
        var seen: Set<[UInt8]> = [start]
        var queue: [(position: [UInt8], firstMove: MoveHint)] = []

        for step in initialMoves() {
            if step.isImmediateProgress { return step.hint }
            if seen.insert(step.position).inserted {
                queue.append((step.position, step.hint))
            }
        }

        var head = 0
        while head < queue.count {
            if head.isMultiple(of: 1_024), Task.isCancelled { return nil }
            let entry = queue[head]
            head += 1

            let (columns, foundations) = decode(entry.position)
            if onlyFaceUpCardsLeft, columns.allSatisfy(\.isEmpty) { return entry.firstMove }
            if deckCards.contains(where: { canPlace($0, columns, foundations) }) { return entry.firstMove }
            guard let nextPositions = nextPositions(columns, foundations) else { return entry.firstMove }
            for next in nextPositions where seen.insert(next).inserted {
                guard seen.count <= limit else { return nil }
                queue.append((next, entry.firstMove))
            }
        }
        return nil
    }

    /// Generates the concrete first moves from the un-permuted start position
    /// so returned hints always reference the real tableau and foundation indices.
    private func initialMoves() -> [(hint: MoveHint, position: [UInt8], isImmediateProgress: Bool)] {
        var moves: [(MoveHint, [UInt8], Bool)] = []

        // Prefer building foundations first, then tableau moves, then foundation pull-downs.
        for (from, column) in startColumns.enumerated() {
            guard let card = column.last, startFoundations[card.suit] == card.rank - 1 else { continue }
            let targetSlot = card.rank == 1 ? firstEmptyFoundation : foundationSlots[card.suit]
            guard let slot = targetSlot, slot >= 0 else { continue }
            let hint = MoveHint.move(
                source: .tableau(column: from, index: hiddenCounts[from] + column.count - 1),
                target: .foundation(slot)
            )
            let uncovers = column.count == 1 && hiddenCounts[from] > 0
            var next = startColumns
            next[from].removeLast()
            var nextFoundations = startFoundations
            nextFoundations[card.suit] = card.rank
            let clearsBoard = onlyFaceUpCardsLeft && next.allSatisfy(\.isEmpty)
            moves.append((hint, encode(next, nextFoundations), uncovers || clearsBoard))
        }

        for (from, column) in startColumns.enumerated() where !column.isEmpty {
            for start in runStart(column)..<column.count {
                var triedEmpty = false
                for to in startColumns.indices where to != from && canStack(column[start], on: startColumns[to]) {
                    if startColumns[to].isEmpty {
                        if start == 0 && hiddenCounts[from] == 0 { continue }
                        if triedEmpty { continue }
                        triedEmpty = true
                    }
                    let hint = MoveHint.move(
                        source: .tableau(column: from, index: hiddenCounts[from] + start),
                        target: .tableau(to)
                    )
                    let uncovers = start == 0 && hiddenCounts[from] > 0
                    var next = startColumns
                    next[from].removeSubrange(start...)
                    next[to] += column[start...]
                    moves.append((hint, encode(next, startFoundations), uncovers))
                }
            }
        }

        for (suit, rank) in startFoundations.enumerated() where rank > 2 {
            let slot = foundationSlots[suit]
            guard slot >= 0 else { continue }
            let card = UInt8(suit << 4) | rank
            var triedEmpty = false
            for to in startColumns.indices where canStack(card, on: startColumns[to]) {
                if startColumns[to].isEmpty {
                    if triedEmpty { continue }
                    triedEmpty = true
                }
                let hint = MoveHint.move(source: .foundation(slot), target: .tableau(to))
                var next = startColumns
                next[to].append(card)
                var nextFoundations = startFoundations
                nextFoundations[suit] = rank - 1
                moves.append((hint, encode(next, nextFoundations), false))
            }
        }

        return moves
    }

    /// The positions one move away, or nil when a move turns over a hidden card.
    private func nextPositions(_ columns: [[UInt8]], _ foundations: [UInt8]) -> [[UInt8]]? {
        var positions: [[UInt8]] = []

        // Added first so the DFS explores foundation pull-downs only after
        // direct tableau and foundation-building moves. Aces and 2s never help
        // by coming down: nothing stacks on an Ace, and any opposite-color Ace
        // can already move straight to its own empty foundation.
        for (suit, rank) in foundations.enumerated() where rank > 2 {
            let card = UInt8(suit << 4) | rank
            var triedEmpty = false
            for to in columns.indices where canStack(card, on: columns[to]) {
                if columns[to].isEmpty {
                    if triedEmpty { continue }
                    triedEmpty = true
                }
                var next = columns
                next[to].append(card)
                var nextFoundations = foundations
                nextFoundations[suit] = rank - 1
                positions.append(encode(next, nextFoundations))
            }
        }

        for (from, column) in columns.enumerated() where !column.isEmpty {
            for start in runStart(column)..<column.count {
                var triedEmpty = false
                for to in columns.indices where to != from && canStack(column[start], on: columns[to]) {
                    if columns[to].isEmpty {
                        if start == 0 && hiddenCounts[from] == 0 { continue }
                        if triedEmpty { continue }
                        triedEmpty = true
                    }
                    if start == 0, hiddenCounts[from] > 0 { return nil }
                    var next = columns
                    next[from].removeSubrange(start...)
                    next[to] += column[start...]
                    positions.append(encode(next, foundations))
                }
            }
        }

        // Added last so the search follows moves to the foundations first.
        for (from, column) in columns.enumerated() {
            guard let card = column.last, foundations[card.suit] == card.rank - 1 else { continue }
            if column.count == 1, hiddenCounts[from] > 0 { return nil }
            var next = columns
            next[from].removeLast()
            var nextFoundations = foundations
            nextFoundations[card.suit] = card.rank
            positions.append(encode(next, nextFoundations))
        }
        return positions
    }

    private func canPlace(_ card: UInt8, _ columns: [[UInt8]], _ foundations: [UInt8]) -> Bool {
        foundations[card.suit] == card.rank - 1 || columns.contains { canStack(card, on: $0) }
    }

    private func canStack(_ card: UInt8, on column: [UInt8]) -> Bool {
        guard let top = column.last else { return card.rank == 13 }
        return top.isRed != card.isRed && top.rank == card.rank + 1
    }

    /// Where the longest movable run starts. Each card above it starts a shorter one.
    private func runStart(_ column: [UInt8]) -> Int {
        var start = column.count - 1
        while start > 0, column[start - 1].isRed != column[start].isRed,
              column[start - 1].rank == column[start].rank + 1 {
            start -= 1
        }
        return start
    }

    private func encode(_ columns: [[UInt8]], _ foundations: [UInt8]) -> [UInt8] {
        var columns = columns
        // A move changes at most two columns, so an insertion sort is quick.
        for index in openColumns.indices.dropFirst() {
            var slot = index
            while slot > 0, (columns[openColumns[slot]].first ?? .max) < (columns[openColumns[slot - 1]].first ?? .max) {
                columns.swapAt(openColumns[slot], openColumns[slot - 1])
                slot -= 1
            }
        }

        var position = foundations
        position.reserveCapacity(foundations.count + columns.count + 52)
        for column in columns {
            position.append(UInt8(column.count))
            position += column
        }
        return position
    }

    private func decode(_ position: [UInt8]) -> (columns: [[UInt8]], foundations: [UInt8]) {
        var columns: [[UInt8]] = []
        columns.reserveCapacity(hiddenCounts.count)
        var index = 4
        while index < position.count {
            let count = Int(position[index])
            columns.append(Array(position[index + 1 ..< index + 1 + count]))
            index += 1 + count
        }
        return (columns, Array(position[..<4]))
    }
}

private extension Card {
    /// The card as one byte: its suit in the high bits and its rank in the low four.
    var code: UInt8 {
        // Red suits are odd, which `UInt8.isRed` relies on.
        let suitIndex: UInt8 = switch suit {
        case .spades: 0
        case .hearts: 1
        case .clubs: 2
        case .diamonds: 3
        }
        return suitIndex << 4 | UInt8(rank)
    }
}

/// Reading a card byte made by `Card.code`.
private extension UInt8 {
    var suit: Int { Int(self >> 4) }
    var rank: UInt8 { self & 0x0F }
    var isRed: Bool { self & 0x10 != 0 }
}
