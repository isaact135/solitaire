import SwiftUI

struct NewGameView: View {
    let initialDrawCount: DrawCount
    let initialScoring: ScoringMode
    let deal: (DrawCount, ScoringMode) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var drawCount: DrawCount
    @State private var scoring: ScoringMode

    init(
        initialDrawCount: DrawCount,
        initialScoring: ScoringMode,
        deal: @escaping (DrawCount, ScoringMode) -> Void
    ) {
        self.initialDrawCount = initialDrawCount
        self.initialScoring = initialScoring
        self.deal = deal
        _drawCount = State(initialValue: initialDrawCount)
        _scoring = State(initialValue: initialScoring)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Cards per draw", selection: $drawCount) {
                        ForEach(DrawCount.allCases) { count in
                            Text(count.title).tag(count)
                        }
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text("Draw 1 is more relaxed. Draw 3 follows traditional Klondike rules.")
                }

                Section {
                    Picker("Scoring", selection: $scoring) {
                        ForEach(ScoringMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text("Vegas starts at -$52 and pays $5 for each card on a foundation.")
                }
            }
            // Pinned below the form so it stays in view when the options
            // don't fit, as in landscape or at large text sizes.
            .safeAreaBar(edge: .bottom) {
                Button {
                    deal(drawCount, scoring)
                } label: {
                    Label("Deal Cards", systemImage: "rectangle.stack.fill")
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .tint(GameTheme.accent)
                .foregroundStyle(GameTheme.ink)
                .controlSize(.large)
                // Capped so it stays one line and leaves room for the options.
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .padding(.horizontal, 32)
                .padding(.vertical, 12)
            }
            .navigationTitle("New Game")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                        .tint(.primary)
                }
            }
        }
        // Two pickers can overflow half the screen. The form scrolls behind
        // the Deal button, and the sheet can be dragged up to full height.
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

struct WinView: View {
    let model: GameModel
    let playAgain: () -> Void

    var body: some View {
        NavigationStack {
            // The sheet is half the screen tall, which is short on a landscape
            // screen. A tighter layout takes over when the full one doesn't
            // fit, and it scrolls if even that doesn't, as at the largest text
            // sizes.
            ViewThatFits(in: .vertical) {
                content(compact: false)
                content(compact: true)
                ScrollView {
                    content(compact: true)
                }
            }
            .navigationTitle("Congratulations")
            .navigationBarTitleDisplayMode(.inline)
        }
        .tint(GameTheme.accent)
    }

    private func content(compact: Bool) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)

            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: compact ? 40 : 64))
                .foregroundStyle(GameTheme.accent)
                .symbolEffect(.bounce, options: .nonRepeating)
                .accessibilityHidden(true)

            gap(compact ? 12 : 22)

            VStack(spacing: compact ? 4 : 8) {
                Text("You win!")
                    .font(compact ? .title.bold() : .largeTitle.bold())
                Text("Every suit is home.")
                    .font(compact ? .body : .title3)
                    .foregroundStyle(.secondary)
            }

            gap(compact ? 12 : 30)

            VStack(spacing: compact ? 6 : 10) {
                HStack(spacing: 24) {
                    WinStat(title: "Time", value: formatTime(model.elapsed()))
                    WinStat(title: "Moves", value: model.game.moves.formatted())
                    WinStat(
                        title: "Score",
                        value: ScoreFormat.parts(model.score(), mode: model.game.scoring).number,
                        spokenValue: ScoreFormat.spokenValue(model.score(), mode: model.game.scoring)
                    )
                }
                if model.game.timeBonus > 0 {
                    Text("Includes a time bonus of \(model.game.timeBonus.formatted()) points.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }

            gap(compact ? 12 : 30)

            Button(action: playAgain) {
                Label("Play Again", systemImage: "arrow.clockwise")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .foregroundStyle(GameTheme.ink)
            .controlSize(.large)
            .padding(.horizontal, 28)

            Spacer(minLength: 0)
        }
        .padding(compact ? 12 : 16)
    }

    /// Space between sections: the full gap when there's room, shrinking to
    /// half of it before the layout has to switch.
    private func gap(_ full: CGFloat) -> some View {
        Spacer(minLength: full / 2)
            .frame(maxHeight: full)
    }
}

private struct WinStat: View {
    let title: String
    let value: String
    var spokenValue: String?

    var body: some View {
        VStack(spacing: 4) {
            // Large text sizes shrink a number to fit the width rather than
            // split it across lines. Its height stays fixed, so a short sheet
            // can't squeeze it.
            Text(value)
                .font(.title2.bold().monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .fixedSize(horizontal: false, vertical: true)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(spokenValue ?? value)
    }
}
