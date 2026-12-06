import Foundation
import Observation
import os

@MainActor
@Observable
final class GameModel {
    private struct PersistedGame: Codable {
        var current: GameSnapshot
        var history: [GameSnapshot]
    }

    private final class SaveCoordinator: Sendable {
        private let state = OSAllocatedUnfairLock(initialState: UInt64(0))

        func write(_ data: Data, generation: UInt64, to url: URL) {
            state.withLock { lastWritten in
                guard generation >= lastWritten else { return }
                let directory = url.deletingLastPathComponent()
                try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                if (try? data.write(to: url, options: .atomic)) != nil {
                    lastWritten = generation
                }
            }
        }
    }

    private nonisolated static let legacySaveKey = "klondike.native.save.v1"
    private static let historyLimit = 400

    private static var defaultSaveURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("Solitaire", isDirectory: true)
            .appendingPathComponent("save.json")
    }

    private(set) var game = GameSnapshot()
    private var history: [GameSnapshot] = []
    private var startedAt: ContinuousClock.Instant?
    private var saveTask: Task<Void, Never>?
    private var saveGeneration: UInt64 = 0
    private let saveCoordinator = SaveCoordinator()
    private let saveURL: URL?
    private let migratesLegacyDefaults: Bool

    var canUndo: Bool { !history.isEmpty && !hasWon }
    var hasWon: Bool { game.foundations.reduce(0) { $0 + $1.count } == 52 }
    var isStuck: Bool { !hasWon && !game.canMakeProgress() }
    var hasStarted: Bool { game.moves > 0 || game.elapsed > 0 }
    var isTimerRunning: Bool { startedAt != nil }

    /// Whether every remaining card is face-up on the tableau and can be sent
    /// straight to the foundations one by one.
    var canAutoComplete: Bool {
        guard !hasWon, game.onlyFaceUpCardsLeft,
              game.tableau.contains(where: { !$0.isEmpty }) else { return false }
        var ranks = game.foundations.map { $0.last?.rank ?? 0 }
        var suits = game.foundations.map { $0.last?.suit }
        var tableau = game.tableau
        var remaining = tableau.reduce(0) { $0 + $1.count }
        while remaining > 0 {
            var moved = false
            for column in tableau.indices {
                guard let card = tableau[column].last,
                      let foundation = Self.foundationIndex(for: card, ranks: ranks, suits: suits) else {
                    continue
                }
                tableau[column].removeLast()
                ranks[foundation] = card.rank
                suits[foundation] = card.suit
                remaining -= 1
                moved = true
                break
            }
            if !moved { return false }
        }
        return true
    }

    init(loadSaved: Bool = true, saveURL: URL? = nil) {
        if loadSaved {
            self.saveURL = saveURL ?? Self.defaultSaveURL
            self.migratesLegacyDefaults = saveURL == nil
        } else {
            self.saveURL = nil
            self.migratesLegacyDefaults = false
        }

        if loadSaved, restore() {
            resume()
        } else {
            newGame()
        }
    }

    init(snapshot: GameSnapshot) {
        saveURL = nil
        migratesLegacyDefaults = false
        game = snapshot
    }

    func elapsed(at instant: ContinuousClock.Instant = .now) -> TimeInterval {
        guard let startedAt else { return game.elapsed }
        let duration = startedAt.duration(to: instant)
        let delta = TimeInterval(duration.components.seconds)
            + TimeInterval(duration.components.attoseconds) * 1e-18
        return game.elapsed + max(0, delta)
    }

    /// The score at `instant`, after the time penalty. The stored score catches
    /// up with the penalty at the next move.
    func score(at instant: ContinuousClock.Instant = .now) -> Int {
        scoreAfterTimePenalty(elapsed: elapsed(at: instant)).score
    }

    func newGame(drawCount requestedDrawCount: DrawCount? = nil, scoring requestedScoring: ScoringMode? = nil) {
        let drawCount = requestedDrawCount ?? game.drawCount
        let scoring = requestedScoring ?? game.scoring
        var deck = Card.deck.shuffled()
        var tableau = Array(repeating: [Card](), count: 7)

        for column in 0..<7 {
            for row in 0...column {
                var card = deck.removeLast()
                card.isFaceUp = row == column
                tableau[column].append(card)
            }
        }

        game = GameSnapshot(
            stock: deck,
            waste: [],
            foundations: [[], [], [], []],
            tableau: tableau,
            drawCount: drawCount,
            score: Scoring.startingScore(for: scoring),
            moves: 0,
            elapsed: 0,
            scoring: scoring
        )
        history.removeAll()
        startedAt = nil
        persist()
    }

    func pause() {
        if startedAt != nil {
            game.elapsed = elapsed()
            startedAt = nil
        }
        flushSave()
    }

    func resume() {
        guard startedAt == nil, hasStarted, !hasWon else { return }
        startedAt = .now
    }

    func drawFromStock() {
        guard !hasWon, !game.stock.isEmpty || !game.waste.isEmpty else { return }
        pushHistory()
        startTimer()
        chargeTimePenalty()

        if game.stock.isEmpty {
            while let card = game.waste.popLast() {
                var faceDownCard = card
                faceDownCard.isFaceUp = false
                game.stock.append(faceDownCard)
            }
            game.recycles += 1
            if game.scoring == .standard {
                let penalty = Scoring.recyclePenalty(forRecycle: game.recycles, drawCount: game.drawCount)
                game.score = max(0, game.score - penalty)
            }
        } else {
            for _ in 0..<game.drawCount.rawValue where !game.stock.isEmpty {
                var card = game.stock.removeLast()
                card.isFaceUp = true
                game.waste.append(card)
            }
        }

        game.moves += 1
        finishMutation()
    }

    func draggableCards(from source: CardSource) -> [Card] {
        switch source {
        case .waste:
            guard let card = game.waste.last else { return [] }
            return [card]
        case let .foundation(index):
            guard game.foundations.indices.contains(index),
                  let card = game.foundations[index].last else { return [] }
            return [card]
        case let .tableau(column, index):
            guard game.tableau.indices.contains(column) else { return [] }
            let pile = game.tableau[column]
            guard pile.indices.contains(index), pile[index].isFaceUp else { return [] }
            let cards = Array(pile[index...])
            return Card.isValidRun(cards) ? cards : []
        }
    }

    func legalTargets(for source: CardSource) -> [DropTarget] {
        guard !hasWon else { return [] }
        var targets: [DropTarget] = []
        for index in game.foundations.indices {
            let target = DropTarget.foundation(index)
            if canMove(from: source, to: target) {
                targets.append(target)
            }
        }
        for column in game.tableau.indices {
            let target = DropTarget.tableau(column)
            if canMove(from: source, to: target) {
                targets.append(target)
            }
        }
        return targets
    }

    func canMove(from source: CardSource, to target: DropTarget) -> Bool {
        let cards = draggableCards(from: source)
        guard let lead = cards.first else { return false }

        switch target {
        case let .foundation(index):
            guard game.foundations.indices.contains(index), cards.count == 1 else { return false }
            if case .foundation = source { return false }
            return canPlaceOnFoundation(lead, pile: game.foundations[index])
        case let .tableau(column):
            guard game.tableau.indices.contains(column) else { return false }
            if case let .tableau(sourceColumn, _) = source, sourceColumn == column { return false }
            return canPlaceOnTableau(lead, pile: game.tableau[column])
        }
    }

    @discardableResult
    func move(from source: CardSource, to target: DropTarget) -> Bool {
        guard !hasWon, canMove(from: source, to: target) else { return false }
        let cards = draggableCards(from: source)
        pushHistory()
        startTimer()
        chargeTimePenalty()

        switch source {
        case .waste:
            game.waste.removeLast()
        case let .foundation(index):
            game.foundations[index].removeLast()
        case let .tableau(column, index):
            game.tableau[column].removeSubrange(index...)
        }

        switch target {
        case let .foundation(index):
            game.foundations[index].append(contentsOf: cards)
        case let .tableau(column):
            game.tableau[column].append(contentsOf: cards)
        }

        var turnedOver = false
        if case let .tableau(column, _) = source,
           let lastIndex = game.tableau[column].indices.last,
           !game.tableau[column][lastIndex].isFaceUp {
            game.tableau[column][lastIndex].isFaceUp = true
            turnedOver = true
        }

        switch game.scoring {
        case .standard:
            if turnedOver {
                game.score += Scoring.turnOver
            }
            if case .foundation = source {
                game.score += Scoring.foundationToTableau
            } else if case .foundation = target {
                game.score += Scoring.toFoundation
            } else if case .waste = source {
                game.score += Scoring.wasteToTableau
            }
            game.score = max(0, game.score)
        case .vegas:
            game.score += Scoring.vegasChange(from: source, to: target)
        }

        game.moves += 1
        finishMutation()
        return true
    }

    func smartMove(from source: CardSource) {
        guard !hasWon else { return }

        if case let .tableau(column, index) = source,
           game.tableau.indices.contains(column) {
            let pile = game.tableau[column]
            if pile.indices.contains(index), index == pile.count - 1, !pile[index].isFaceUp {
                pushHistory()
                startTimer()
                chargeTimePenalty()
                game.tableau[column][index].isFaceUp = true
                if game.scoring == .standard {
                    game.score += Scoring.turnOver
                }
                game.moves += 1
                finishMutation()
                return
            }
        }

        // Pulling a foundation card down costs 15 points, so require an
        // explicit drag (or VoiceOver action) rather than a single tap.
        if case .foundation = source { return }

        let cards = draggableCards(from: source)
        guard let lead = cards.first else { return }

        if cards.count == 1 {
            for index in game.foundations.indices {
                let target = DropTarget.foundation(index)
                if canMove(from: source, to: target) {
                    move(from: source, to: target)
                    return
                }
            }
        }

        // Don't bounce a King already sitting at the base of a column into
        // another empty column.
        let isBaseKing: Bool = if case let .tableau(_, index) = source {
            index == 0 && lead.rank == 13
        } else {
            false
        }

        guard lead.rank > 0 else { return }
        for column in game.tableau.indices {
            if isBaseKing && game.tableau[column].isEmpty { continue }
            let target = DropTarget.tableau(column)
            if canMove(from: source, to: target) {
                move(from: source, to: target)
                return
            }
        }
    }

    /// The lowest-rank tableau card that can move straight to a foundation,
    /// used to animate auto-completion once all cards are face-up.
    func nextAutoCompleteMove() -> (source: CardSource, target: DropTarget)? {
        guard !hasWon else { return nil }
        var best: (rank: Int, source: CardSource, target: DropTarget)?
        for column in game.tableau.indices {
            guard let card = game.tableau[column].last else { continue }
            let source = CardSource.tableau(column: column, index: game.tableau[column].count - 1)
            for foundation in game.foundations.indices {
                let target = DropTarget.foundation(foundation)
                if canMove(from: source, to: target) {
                    if best == nil || card.rank < best!.rank {
                        best = (card.rank, source, target)
                    }
                    break
                }
            }
        }
        return best.map { ($0.source, $0.target) }
    }

    func undo() {
        guard canUndo, let snapshot = history.popLast() else { return }
        // Undo restores the cards, not the clock.
        let time = elapsed()
        game = snapshot
        game.elapsed = time
        startedAt = nil
        resume()
        persist()
    }

    /// The same answer as `isStuck`, worked out off the main actor so a long
    /// search can't hold up the interface.
    func checkIfStuck() async -> Bool {
        guard !hasWon else { return false }
        return await Self.cannotMakeProgress(game)
    }

    /// Finds a productive suggested move. Uses fast heuristics for direct moves
    /// and falls back to an off-main-actor search for multi-step setups.
    func findHint() async -> MoveHint? {
        guard !hasWon else { return nil }
        if let direct = immediateHint() {
            return direct
        }
        return await Self.firstProgressMove(for: game)
    }

    /// Spoken description of a hint for VoiceOver announcements.
    func hintDescription(for hint: MoveHint) -> String {
        switch hint {
        case .drawFromStock:
            return "Hint: Draw from stock"
        case .recycleWaste:
            return "Hint: Recycle waste back into stock"
        case let .flip(column, _):
            return "Hint: Turn over the top card in Column \(column + 1)"
        case let .move(source, target):
            let cards = draggableCards(from: source)
            let cardText = cards.first?.accessibilityName ?? "card"
            let sourceText: String = switch source {
            case .waste: "Waste"
            case let .foundation(index): "Foundation \(index + 1)"
            case let .tableau(column, _): "Column \(column + 1)"
            }
            let targetText: String = switch target {
            case let .foundation(index): "Foundation \(index + 1)"
            case let .tableau(column):
                if let top = game.tableau[column].last {
                    "Column \(column + 1), on \(top.accessibilityName)"
                } else {
                    "empty Column \(column + 1)"
                }
            }
            if cards.count > 1 {
                return "Hint: Move \(cardText) stack from \(sourceText) to \(targetText)"
            }
            return "Hint: Move \(cardText) from \(sourceText) to \(targetText)"
        }
    }

    private func immediateHint() -> MoveHint? {
        // 1. Exposed face-down top card.
        for (column, pile) in game.tableau.enumerated() {
            if let last = pile.last, !last.isFaceUp {
                return .flip(column: column, index: pile.count - 1)
            }
        }

        // 2. Aces and 2s to foundations are always safe progress.
        for (column, pile) in game.tableau.enumerated() {
            guard let top = pile.last, top.rank <= 2 else { continue }
            let source = CardSource.tableau(column: column, index: pile.count - 1)
            if let target = foundationTarget(for: source) {
                return .move(source: source, target: target)
            }
        }
        if let wasteTop = game.waste.last, wasteTop.rank <= 2,
           let target = foundationTarget(for: .waste) {
            return .move(source: .waste, target: target)
        }

        // Columns ordered by most hidden cards first so hints prefer freeing
        // the deepest buried piles.
        let columnsByHidden = game.tableau.indices.sorted { lhs, rhs in
            hiddenCardCount(in: lhs) > hiddenCardCount(in: rhs)
        }

        // 3. Tableau -> Foundation that uncovers a hidden card.
        for column in columnsByHidden {
            let pile = game.tableau[column]
            let hidden = hiddenCardCount(in: column)
            guard hidden > 0, pile.count == hidden + 1 else { continue }
            let source = CardSource.tableau(column: column, index: hidden)
            if let target = foundationTarget(for: source) {
                return .move(source: source, target: target)
            }
        }

        // 4. Tableau -> Tableau that uncovers a hidden card.
        for column in columnsByHidden {
            let hidden = hiddenCardCount(in: column)
            guard hidden > 0, hidden < game.tableau[column].count else { continue }
            let source = CardSource.tableau(column: column, index: hidden)
            for dest in game.tableau.indices where dest != column {
                let target = DropTarget.tableau(dest)
                if canMove(from: source, to: target) {
                    return .move(source: source, target: target)
                }
            }
        }

        // 5. Waste -> Foundation.
        if let target = foundationTarget(for: .waste) {
            return .move(source: .waste, target: target)
        }

        // 6. Waste -> Tableau.
        for dest in game.tableau.indices {
            let target = DropTarget.tableau(dest)
            if canMove(from: .waste, to: target) {
                return .move(source: .waste, target: target)
            }
        }

        // 7. Any remaining Tableau -> Foundation.
        for column in columnsByHidden {
            let pile = game.tableau[column]
            guard !pile.isEmpty else { continue }
            let source = CardSource.tableau(column: column, index: pile.count - 1)
            if let target = foundationTarget(for: source) {
                return .move(source: source, target: target)
            }
        }

        // 8. Split a face-up run if it frees the card underneath for a foundation.
        for column in game.tableau.indices {
            let pile = game.tableau[column]
            let hidden = hiddenCardCount(in: column)
            guard pile.count > hidden + 1 else { continue }
            for index in (hidden + 1)..<pile.count {
                let exposed = pile[index - 1]
                guard game.foundations.contains(where: { canPlaceOnFoundation(exposed, pile: $0) }) else {
                    continue
                }
                let source = CardSource.tableau(column: column, index: index)
                for dest in game.tableau.indices where dest != column {
                    let target = DropTarget.tableau(dest)
                    if canMove(from: source, to: target) {
                        return .move(source: source, target: target)
                    }
                }
            }
        }

        // 9. Clear an open non-King column if a King is waiting to use it.
        if hasWaitingKing() {
            for column in game.tableau.indices {
                guard hiddenCardCount(in: column) == 0,
                      let base = game.tableau[column].first,
                      base.rank < 13 else { continue }
                let source = CardSource.tableau(column: column, index: 0)
                for dest in game.tableau.indices where dest != column && !game.tableau[dest].isEmpty {
                    let target = DropTarget.tableau(dest)
                    if canMove(from: source, to: target) {
                        return .move(source: source, target: target)
                    }
                }
            }
        }

        // 10. Draw or recycle if a reachable card in the deck can be played now.
        if (!game.stock.isEmpty || !game.waste.isEmpty), game.hasPlayableReachableDeckCard() {
            return game.stock.isEmpty ? .recycleWaste : .drawFromStock
        }

        return nil
    }

    private func foundationTarget(for source: CardSource) -> DropTarget? {
        for index in game.foundations.indices {
            let target = DropTarget.foundation(index)
            if canMove(from: source, to: target) {
                return target
            }
        }
        return nil
    }

    private func hiddenCardCount(in column: Int) -> Int {
        game.tableau[column].prefix { !$0.isFaceUp }.count
    }

    private func hasWaitingKing() -> Bool {
        if game.waste.last?.rank == 13 { return true }
        return game.tableau.indices.contains { column in
            let hidden = hiddenCardCount(in: column)
            return hidden > 0 && hidden < game.tableau[column].count && game.tableau[column][hidden].rank == 13
        }
    }

    @concurrent
    private nonisolated static func cannotMakeProgress(_ game: GameSnapshot) async -> Bool {
        !game.canMakeProgress()
    }

    @concurrent
    private nonisolated static func firstProgressMove(for game: GameSnapshot) async -> MoveHint? {
        game.firstProgressMove()
    }

    private func startTimer() {
        guard startedAt == nil, !hasWon else { return }
        startedAt = .now
    }

    /// Takes the time penalty for play since the last charge off the stored
    /// score. Moves call this before they change the score, so the penalty
    /// applies in the right order with the score's floor of zero.
    private func chargeTimePenalty() {
        let charged = scoreAfterTimePenalty(elapsed: elapsed())
        game.score = charged.score
        game.timePenaltiesCharged = charged.periods
    }

    /// The score, and how many penalty periods it has paid for, once the
    /// penalty for `elapsed` seconds of play is taken off. The standard score
    /// never drops below zero.
    private func scoreAfterTimePenalty(elapsed: TimeInterval) -> (score: Int, periods: Int) {
        // Vegas has no time penalty, and its score can be negative.
        guard game.scoring == .standard else { return (game.score, game.timePenaltiesCharged) }
        let periods = Int(elapsed / Scoring.timePenaltyInterval)
        let uncharged = periods - game.timePenaltiesCharged
        guard uncharged > 0 else { return (game.score, game.timePenaltiesCharged) }
        return (max(0, game.score - uncharged * Scoring.timePenalty), periods)
    }

    private func pushHistory() {
        history.append(game)
        if history.count > Self.historyLimit {
            history.removeFirst(history.count - Self.historyLimit)
        }
    }

    private func finishMutation() {
        // Only one move can win, since nothing can change a won game.
        if hasWon {
            if startedAt != nil {
                game.elapsed = elapsed()
                startedAt = nil
            }
            chargeTimePenalty()
            if game.scoring == .standard {
                game.timeBonus = Scoring.timeBonus(elapsed: game.elapsed)
                game.score += game.timeBonus
            }
        }
        persist()
    }

    private func canPlaceOnFoundation(_ card: Card, pile: [Card]) -> Bool {
        guard let top = pile.last else { return card.rank == 1 }
        return top.suit == card.suit && top.rank + 1 == card.rank
    }

    private func canPlaceOnTableau(_ card: Card, pile: [Card]) -> Bool {
        guard let top = pile.last else { return card.rank == 13 }
        return top.isFaceUp && top.isRed != card.isRed && top.rank == card.rank + 1
    }

    private static func foundationIndex(for card: Card, ranks: [Int], suits: [Suit?]) -> Int? {
        if card.rank == 1 {
            return ranks.firstIndex(of: 0)
        }
        return ranks.indices.first { suits[$0] == card.suit && ranks[$0] + 1 == card.rank }
    }

    private func persistedPayload() -> PersistedGame {
        var current = game
        current.elapsed = elapsed()
        return PersistedGame(current: current, history: history)
    }

    // Encoding the full undo history takes tens of milliseconds, so saves are
    // coalesced and written off the main actor, serialized by generation.
    private func persist(after delay: Duration = .milliseconds(500)) {
        guard let saveURL else { return }
        let saved = persistedPayload()
        saveGeneration &+= 1
        let generation = saveGeneration
        let coordinator = saveCoordinator
        let previous = saveTask
        previous?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: delay)
            await previous?.value
            guard !Task.isCancelled else { return }
            await Self.write(saved, generation: generation, to: saveURL, using: coordinator)
        }
    }

    /// Writes the current state synchronously so nothing is lost when the app
    /// backgrounds or terminates.
    private func flushSave() {
        guard let saveURL else { return }
        saveTask?.cancel()
        saveTask = nil
        saveGeneration &+= 1
        let generation = saveGeneration
        guard let data = try? JSONEncoder().encode(persistedPayload()) else { return }
        saveCoordinator.write(data, generation: generation, to: saveURL)
    }

    @concurrent
    private nonisolated static func write(
        _ saved: PersistedGame,
        generation: UInt64,
        to url: URL,
        using coordinator: SaveCoordinator
    ) async {
        guard let data = try? JSONEncoder().encode(saved) else { return }
        coordinator.write(data, generation: generation, to: url)
    }

    private func restore() -> Bool {
        guard let saveURL else { return false }

        if let data = try? Data(contentsOf: saveURL), loadPersisted(data) {
            return true
        }

        // One-time migration from the v1 UserDefaults store.
        if migratesLegacyDefaults,
           let legacyData = UserDefaults.standard.data(forKey: Self.legacySaveKey),
           loadPersisted(legacyData) {
            flushSave()
            UserDefaults.standard.removeObject(forKey: Self.legacySaveKey)
            return true
        }

        return false
    }

    private func loadPersisted(_ data: Data) -> Bool {
        guard let saved = try? JSONDecoder().decode(PersistedGame.self, from: data),
              Self.isValid(saved.current) else { return false }

        game = saved.current
        history = Array(saved.history.filter(Self.isValid).suffix(Self.historyLimit))
        return true
    }

    static func isValid(_ snapshot: GameSnapshot) -> Bool {
        guard snapshot.elapsed.isFinite, snapshot.elapsed >= 0 else { return false }
        let cards = snapshot.stock + snapshot.waste
            + snapshot.foundations.flatMap { $0 }
            + snapshot.tableau.flatMap { $0 }
        guard cards.count == 52, snapshot.foundations.count == 4, snapshot.tableau.count == 7 else {
            return false
        }
        return Set(cards.map(\.id)).count == 52
            && cards.allSatisfy { (1...13).contains($0.rank) }
    }
}

private extension Card {
    var isRed: Bool { suit.isRed }
}
