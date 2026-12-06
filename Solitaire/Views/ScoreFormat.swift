import Foundation

/// How a score reads on screen and to VoiceOver. Standard scores are points;
/// Vegas scores are whole dollars and can be negative.
///
/// Dollars use a fixed "$" and plain digits rather than the locale's currency
/// format, so "-$52" reads the same in every locale.
enum ScoreFormat {
    /// The score split into the number and its unit, for views that style
    /// them separately. Vegas has no separate unit: the "$" is in the number.
    struct Parts: Equatable {
        let number: String
        let unit: String?
    }

    static func parts(_ score: Int, mode: ScoringMode) -> Parts {
        switch mode {
        case .standard:
            Parts(number: score.formatted(), unit: score == 1 ? "point" : "points")
        case .vegas:
            Parts(number: (score < 0 ? "-$" : "$") + String(score.magnitude), unit: nil)
        }
    }

    /// The visible text, such as "42 points" or "-$52".
    static func text(_ score: Int, mode: ScoringMode) -> String {
        let parts = parts(score, mode: mode)
        guard let unit = parts.unit else { return parts.number }
        return "\(parts.number) \(unit)"
    }

    /// The VoiceOver value, such as "42 points" or "minus 52 dollars".
    static func spokenValue(_ score: Int, mode: ScoringMode) -> String {
        switch mode {
        case .standard:
            return text(score, mode: .standard)
        case .vegas:
            let amount = score.magnitude
            let dollars = "\(amount) \(amount == 1 ? "dollar" : "dollars")"
            return score < 0 ? "minus \(dollars)" : dollars
        }
    }
}
