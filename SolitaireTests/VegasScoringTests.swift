import Foundation
import Testing
@testable import Solitaire

@MainActor
struct VegasScoringTests {
    // MARK: Starting a deal

    @Test func aVegasDealStartsAtMinus52() {
        let model = GameModel(loadSaved: false)
        model.newGame(scoring: .vegas)

        #expect(model.game.scoring == .vegas)
        #expect(model.game.score == -52)
        #expect(model.score() == -52)
        #expect(model.game.foundations.allSatisfy { $0.isEmpty })
    }

    @Test func aNewModelIsStandardAtZero() {
        let model = GameModel(loadSaved: false)

        #expect(model.game.scoring == .standard)
        #expect(model.game.score == 0)
        #expect(model.score() == 0)
    }

    @Test func aNewDealKeepsTheScoringModeUntilToldOtherwise() {
        let model = GameModel(loadSaved: false)
        model.newGame(scoring: .vegas)

        model.newGame()
        #expect(model.game.scoring == .vegas)
        #expect(model.game.score == -52)

        model.newGame(drawCount: .one)
        #expect(model.game.scoring == .vegas)
        #expect(model.game.drawCount == .one)
        #expect(model.game.score == -52)

        model.newGame(scoring: .standard)
        #expect(model.game.scoring == .standard)
        #expect(model.game.drawCount == .one)
        #expect(model.game.score == 0)
    }

    // MARK: Moves

    @Test func aWasteCardToAFoundationPaysFive() {
        let model = vegas(GameSnapshot(waste: [card(.hearts, 1)], score: -52))

        #expect(model.move(from: .waste, to: .foundation(0)))
        #expect(model.game.score == -47)
    }

    @Test func aColumnCardToAFoundationPaysFiveAndTurningOverPaysNothing() {
        let model = vegas(GameSnapshot(
            tableau: [[card(.clubs, 9, faceUp: false), card(.hearts, 1)], [], [], [], [], [], []],
            score: -52
        ))

        #expect(model.move(from: .tableau(column: 0, index: 1), to: .foundation(0)))
        #expect(model.game.tableau[0].last?.isFaceUp == true)
        #expect(model.game.score == -47)
    }

    @Test func aFoundationCardBackToAColumnCostsFive() {
        let model = vegas(GameSnapshot(
            foundations: [[card(.spades, 1), card(.spades, 2)], [], [], []],
            tableau: [[card(.hearts, 3)], [], [], [], [], [], []],
            score: -42
        ))

        #expect(model.move(from: .foundation(0), to: .tableau(0)))
        #expect(model.game.score == -47)
    }

    @Test func aWasteCardToAColumnPaysNothing() {
        let model = vegas(GameSnapshot(
            waste: [card(.hearts, 6)],
            tableau: [[card(.clubs, 7)], [], [], [], [], [], []],
            score: -52
        ))

        #expect(model.move(from: .waste, to: .tableau(0)))
        #expect(model.game.score == -52)
    }

    @Test func tappingToTurnOverACardPaysNothing() {
        let model = vegas(GameSnapshot(
            tableau: [[card(.clubs, 5, faceUp: false)], [], [], [], [], [], []],
            score: -52
        ))

        model.smartMove(from: .tableau(column: 0, index: 0))
        #expect(model.game.tableau[0][0].isFaceUp)
        #expect(model.game.moves == 1)
        #expect(model.game.score == -52)
    }

    @Test(arguments: DrawCount.allCases)
    func drawingAndRecyclingNeverCost(drawCount: DrawCount) {
        let model = vegas(GameSnapshot(
            stock: [card(.spades, 1, faceUp: false)],
            drawCount: drawCount,
            score: -52
        ))

        for _ in 0..<5 {
            model.drawFromStock()
            model.drawFromStock()
            #expect(model.game.score == -52)
        }
        #expect(model.game.recycles == 5)
    }

    // MARK: Time, floor, win, undo

    @Test func vegasHasNoTimePenalty() {
        let model = vegas(GameSnapshot(waste: [card(.hearts, 1)], score: -52, elapsed: 600))
        #expect(model.score() == -52)

        model.move(from: .waste, to: .foundation(0))
        #expect(model.game.score == -47)
        #expect(model.score() == -47)
        #expect(model.game.timePenaltiesCharged == 0)
    }

    @Test func theVegasScoreCanStayNegative() {
        let model = vegas(GameSnapshot(
            waste: [card(.hearts, 6)],
            foundations: [[card(.spades, 1)], [], [], []],
            tableau: [[card(.clubs, 7)], [card(.hearts, 2)], [], [], [], [], []],
            score: -47,
            elapsed: 45
        ))

        model.move(from: .waste, to: .tableau(0))
        #expect(model.game.score == -47)
        model.move(from: .foundation(0), to: .tableau(1))
        #expect(model.game.score == -52)
        #expect(model.score() == -52)
    }

    @Test(arguments: [20.0, 31.0, 100.0])
    func aVegasWinEndsAt208WithNoTimeBonus(elapsed: Double) {
        var foundations = Suit.allCases.map { suit in
            (1...13).map { card(suit, $0) }
        }
        let lastCard = foundations[0].removeLast()
        let model = vegas(GameSnapshot(
            waste: [lastCard],
            foundations: foundations,
            score: 5 * 51 - 52,
            elapsed: elapsed
        ))

        model.move(from: .waste, to: .foundation(0))

        #expect(model.hasWon)
        #expect(model.game.timeBonus == 0)
        #expect(model.game.score == 208)
        #expect(model.score() == 208)
    }

    @Test func undoGivesBackTheDollars() {
        let model = vegas(GameSnapshot(waste: [card(.hearts, 1)], score: -52, elapsed: 30))

        model.move(from: .waste, to: .foundation(0))
        #expect(model.score() == -47)

        model.undo()
        #expect(model.game.score == -52)
        #expect(model.score() == -52)
        #expect(model.game.scoring == .vegas)
    }

    /// Plays a few hundred seeded random actions, including undo, on a fresh
    /// deal, and checks after every one that the score matches the cards on
    /// the foundations.
    @Test(arguments: [UInt64(1), 7, 42, 2026])
    func theScoreAlwaysMatchesTheFoundations(seed: UInt64) {
        var rng = SplitMix64(seed: seed)
        let model = GameModel(loadSaved: false)
        model.newGame(drawCount: .one, scoring: .vegas)
        #expect(vegasInvariantHolds(model))

        for _ in 0..<400 {
            switch Int.random(in: 0..<10, using: &rng) {
            case 0...2:
                model.drawFromStock()
            case 3:
                model.undo()
            default:
                let sources = allSources(in: model.game)
                guard let source = sources.randomElement(using: &rng) else { continue }
                let targets = model.legalTargets(for: source)
                if let target = targets.randomElement(using: &rng) {
                    model.move(from: source, to: target)
                } else {
                    model.smartMove(from: source)
                }
            }
            #expect(vegasInvariantHolds(model))
            if model.hasWon { break }
        }
    }

    // MARK: Saved games

    @Test func aVegasSnapshotSurvivesEncoding() throws {
        var game = GameSnapshot(stock: [card(.spades, 1, faceUp: false)], score: -37, elapsed: 125)
        game.scoring = .vegas

        let loaded = try JSONDecoder().decode(GameSnapshot.self, from: JSONEncoder().encode(game))
        #expect(loaded == game)
        #expect(loaded.scoring == .vegas)
    }

    @Test func gamesSavedBeforeVegasScoringLoadAsStandard() throws {
        let saved = GameSnapshot(stock: [card(.spades, 1, faceUp: false)], score: 42, elapsed: 125)
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(saved)) as? [String: Any])
        #expect(json["scoring"] as? String == "standard")
        json["scoring"] = nil

        let loaded = try JSONDecoder().decode(GameSnapshot.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(loaded.scoring == .standard)
        #expect(loaded.score == 42)
    }

    @Test func aVegasGameRestoresFromItsSaveFile() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("solitaire-vegas-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let saveURL = tempDir.appendingPathComponent("save.json")

        let writer = GameModel(loadSaved: true, saveURL: saveURL)
        writer.newGame(drawCount: .three, scoring: .vegas)
        writer.drawFromStock()
        writer.pause()

        let reader = GameModel(loadSaved: true, saveURL: saveURL)
        #expect(reader.game.scoring == .vegas)
        #expect(reader.game.score == -52)
        #expect(reader.score() == -52)
        #expect(reader.canUndo)

        reader.undo()
        #expect(reader.game.scoring == .vegas)
        #expect(reader.game.score == -52)
        reader.pause()
    }

    // MARK: Helpers

    private func vegas(_ snapshot: GameSnapshot) -> GameModel {
        var snapshot = snapshot
        snapshot.scoring = .vegas
        return GameModel(snapshot: snapshot)
    }

    private func vegasInvariantHolds(_ model: GameModel) -> Bool {
        let onFoundations = model.game.foundations.reduce(0) { $0 + $1.count }
        let expected = 5 * onFoundations - 52
        return model.game.score == expected && model.score() == expected
    }

    private func allSources(in game: GameSnapshot) -> [CardSource] {
        var sources: [CardSource] = []
        if !game.waste.isEmpty { sources.append(.waste) }
        for index in game.foundations.indices where !game.foundations[index].isEmpty {
            sources.append(.foundation(index))
        }
        for column in game.tableau.indices {
            for index in game.tableau[column].indices {
                sources.append(.tableau(column: column, index: index))
            }
        }
        return sources
    }

    private func card(_ suit: Suit, _ rank: Int, faceUp: Bool = true) -> Card {
        Card(suit: suit, rank: rank, isFaceUp: faceUp)
    }
}

/// A small seeded generator for the random-play test's choice of actions.
private struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
