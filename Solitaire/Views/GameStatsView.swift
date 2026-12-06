import SwiftUI

/// A single quiet line of stats on the board's top-left corner. On a split
/// board it stays on the stock side, clear of the fold.
struct GameStatsBar: View {
    let model: GameModel
    let placement: BoardPlacement

    var body: some View {
        if model.isTimerRunning {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                content
            }
        } else {
            content
        }
    }

    private var content: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 18) {
                clock
                moves
                score
            }
            VStack(alignment: .leading, spacing: 2) {
                clock
                HStack(spacing: 18) {
                    moves
                    score
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                clock
                moves
                score
            }
        }
        .font(.subheadline)
        .frame(width: placement.leadingWidth, alignment: .leading)
        .padding(.leading, placement.originX)
        .padding(.top, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var moves: some View {
        Stat(value: model.game.moves, unit: model.game.moves == 1 ? "move" : "moves", label: "Moves")
    }

    /// The standard score loses 2 points every 10 seconds, so it's read at
    /// each tick. A Vegas score shows as dollars, such as "-$52".
    private var score: some View {
        let score = model.score()
        let mode = model.game.scoring
        let parts = ScoreFormat.parts(score, mode: mode)
        return Stat(
            value: score,
            number: parts.number,
            unit: parts.unit,
            spokenValue: ScoreFormat.spokenValue(score, mode: mode),
            label: "Score"
        )
    }

    private var clock: some View {
        HStack(spacing: 5) {
            Image(systemName: "timer")
                .foregroundStyle(GameTheme.accent)
                .accessibilityHidden(true)
            ClockDigits(
                elapsed: model.elapsed(),
                hasStarted: model.hasStarted,
                font: .subheadline.weight(.semibold)
            )
        }
    }
}

private struct ClockDigits: View {
    let elapsed: TimeInterval
    let hasStarted: Bool
    let font: Font

    var body: some View {
        Text(formatTime(elapsed))
            .font(font)
            .monospacedDigit()
            .foregroundStyle(GameTheme.tableForeground.opacity(hasStarted ? 1 : 0.6))
            .lineLimit(1)
            .accessibilityLabel("Time")
            .accessibilityValue(spokenTime(elapsed))
            .accessibilityAddTraits(.updatesFrequently)
    }
}

private struct Stat: View {
    /// Drives the numeric transition.
    let value: Int
    /// The visible number, such as "42" or "-$52".
    let number: String
    /// The dimmed word after the number, if any.
    let unit: String?
    let spokenValue: String
    let label: LocalizedStringKey

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(value: Int, number: String, unit: String?, spokenValue: String, label: LocalizedStringKey) {
        self.value = value
        self.number = number
        self.unit = unit
        self.spokenValue = spokenValue
        self.label = label
    }

    /// A plain count, such as moves: the number, then its unit.
    init(value: Int, unit: String, label: LocalizedStringKey) {
        let number = value.formatted()
        self.init(value: value, number: number, unit: unit, spokenValue: number, label: label)
    }

    var body: some View {
        HStack(spacing: 4) {
            Text(number)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(GameTheme.tableForeground)
                .contentTransition(reduceMotion ? .identity : .numericText(value: Double(value)))
                .animation(reduceMotion ? nil : .snappy, value: value)
            if let unit {
                Text(unit)
                    .foregroundStyle(GameTheme.tableForeground.opacity(0.65))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(spokenValue))
    }
}

func formatTime(_ elapsed: TimeInterval) -> String {
    let seconds = max(0, Int(elapsed))
    if seconds >= 3_600 {
        return String(format: "%d:%02d:%02d", seconds / 3_600, seconds / 60 % 60, seconds % 60)
    }
    return String(format: "%d:%02d", seconds / 60, seconds % 60)
}

private func spokenTime(_ elapsed: TimeInterval) -> String {
    Duration.seconds(max(0, Int(elapsed)))
        .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
}
