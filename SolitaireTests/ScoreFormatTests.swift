import Testing
@testable import Solitaire

struct ScoreFormatTests {
    @Test func standardTextIsPoints() {
        #expect(ScoreFormat.text(42, mode: .standard) == "42 points")
        #expect(ScoreFormat.text(1, mode: .standard) == "1 point")
        #expect(ScoreFormat.text(0, mode: .standard) == "0 points")
    }

    @Test func vegasTextIsWholeDollars() {
        #expect(ScoreFormat.text(-52, mode: .vegas) == "-$52")
        #expect(ScoreFormat.text(0, mode: .vegas) == "$0")
        #expect(ScoreFormat.text(208, mode: .vegas) == "$208")
        #expect(ScoreFormat.text(5, mode: .vegas) == "$5")
    }

    @Test func standardSpokenValueIsPoints() {
        #expect(ScoreFormat.spokenValue(42, mode: .standard) == "42 points")
        #expect(ScoreFormat.spokenValue(1, mode: .standard) == "1 point")
        #expect(ScoreFormat.spokenValue(0, mode: .standard) == "0 points")
    }

    @Test func vegasSpokenValueIsDollars() {
        #expect(ScoreFormat.spokenValue(-52, mode: .vegas) == "minus 52 dollars")
        #expect(ScoreFormat.spokenValue(1, mode: .vegas) == "1 dollar")
        #expect(ScoreFormat.spokenValue(0, mode: .vegas) == "0 dollars")
        #expect(ScoreFormat.spokenValue(208, mode: .vegas) == "208 dollars")
        #expect(ScoreFormat.spokenValue(5, mode: .vegas) == "5 dollars")
        #expect(ScoreFormat.spokenValue(-1, mode: .vegas) == "minus 1 dollar")
    }

    @Test func partsSplitNumberAndUnit() {
        #expect(ScoreFormat.parts(42, mode: .standard) == .init(number: "42", unit: "points"))
        #expect(ScoreFormat.parts(1, mode: .standard) == .init(number: "1", unit: "point"))
        #expect(ScoreFormat.parts(-52, mode: .vegas) == .init(number: "-$52", unit: nil))
        #expect(ScoreFormat.parts(208, mode: .vegas) == .init(number: "$208", unit: nil))
    }
}
