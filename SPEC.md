# SPEC: Vegas scoring

Status: **approved by the human on 2026-12-05** (no pass limit, no running total, keep the `$` sign). Branch: `t3/add-vegas-scoring`.

## Goal

Add Vegas scoring as an option next to standard scoring. The player picks it in the New Game sheet.

Acceptance test: Vegas starts each deal at −$52 and adds $5 per card on a foundation; standard scoring is unchanged; unit tests cover both.

## Rules

Vegas, per deal:

| Event | Vegas |
| --- | --- |
| New deal | −$52 |
| A card to a foundation (from waste or column) | +$5 |
| A card from a foundation back to a column | −$5 |
| Waste to column, turning a card over, drawing, recycling | $0 |
| Time penalty (−2 per 10 s) | none |
| Win time bonus | none |
| Floor at zero | none: the score can be negative |

So the Vegas score is always `5 × (cards on foundations) − 52`. A won deal ends at +$208. Undo restores the score with the cards, as it does now.

Standard scoring stays exactly as it is today. A game with no saved mode is standard.

**Out of scope** (confirmed by the human): a limit on passes through the deck (Windows Vegas allows 1 pass in Draw 1 and 3 in Draw 3), a running total carried across deals, real-money or casino styling.

## Design

**Model (contract shared by both slices)**

- `Card.swift`: `enum ScoringMode: String, Codable, CaseIterable, Identifiable, Sendable { case standard, vegas }` with `id` and `title` ("Standard", "Vegas"). `GameSnapshot` gets `var scoring: ScoringMode = .standard`, decoded with `decodeIfPresent … ?? .standard` so old saves load as standard.
- `Scoring.swift`: Vegas constants (`vegasStartingScore = -52`, `vegasPerFoundationCard = 5`).
- `GameModel.swift`: `newGame(drawCount: DrawCount? = nil, scoring: ScoringMode? = nil)`; a missing argument keeps the current game's mode, like draw count. In Vegas mode, `move`, `smartMove`, `drawFromStock`, `chargeTimePenalty`, `scoreAfterTimePenalty` (which `score()` uses) and `finishMutation` apply the table above and skip the zero floor, time penalty and time bonus. `score()` returns whole dollars in Vegas.
- `ProgressSearch.swift` (hints, stuck detection) does not read the score and does not change.

**Views**

- `NewGameView.swift`: a second segmented picker, "Scoring", under "Cards per draw", with a footer line. The `deal` closure becomes `(DrawCount, ScoringMode) -> Void`. `WinView` shows the score in the mode's format. The time-bonus line already hides when the bonus is 0.
- `GameView.swift`: pass `model.game.scoring` into the sheet and into `startNewGame`; "New Deal" and "Play Again" keep the current mode.
- `GameStatsView.swift`: Vegas shows `-$52` / `$0` / `$208` instead of `N points`. VoiceOver reads "Score, minus 52 dollars".
- New `Solitaire/Views/ScoreFormat.swift`: one pure function for the visible text and one for the spoken text, so both views share it and it can be unit tested. Dollars use a fixed `$` and whole numbers, not the locale's currency format, so `-$52` reads the same everywhere.

UI strings from the builders are placeholders; the copywriter finalizes them last.

## Files touched

| Slice | Owner | Files |
| --- | --- | --- |
| 1. Model and rules (hardest) | Lead | `Solitaire/Models/Card.swift`, `Solitaire/Models/Scoring.swift`, `Solitaire/Models/GameModel.swift`, new `SolitaireTests/VegasScoringTests.swift` |
| 2. Views | @opus builder | `Solitaire/Views/NewGameView.swift`, `Solitaire/Views/GameView.swift`, `Solitaire/Views/GameStatsView.swift`, new `Solitaire/Views/ScoreFormat.swift`, new `SolitaireTests/ScoreFormatTests.swift` |
| 3. Copy (last) | @neon copywriter | `README.md` (Scoring section), `CHANGELOG.md` (new), `docs/support/index.html`, `appstore/listing.md`, string literals in `Solitaire/Views/*.swift` |

The two code slices touch different files. Before starting the builder, the lead commits the contract above (the enum, the snapshot field and the `newGame` signature, with no rule changes) so slice 2 compiles from that commit.

Not touched: `Solitaire.xcodeproj/project.pbxproj`, `PrivacyInfo.xcprivacy`, `docs/privacy/`, `SolitaireTests/GameModelTests.swift`.

## Risks

1. **A missed zero floor.** `max(0, …)` appears in `move`, `drawFromStock` and `scoreAfterTimePenalty`. Missing one in Vegas turns −$52 into $0, which a test may not catch if it only checks after one path. The invariant test below covers every path.
2. **The time penalty leaking into Vegas.** `score()` subtracts the penalty live for display. Vegas must skip it both live and when charged.
3. **Saved games.** Old saves have no `scoring` key and must load as standard. Undo history snapshots carry their own mode, which is fine because the mode can't change mid-game.
4. **Standard regressions.** The standard path must stay byte-for-byte the same. `GameModelTests.swift` stays unedited and must still pass.
5. **App Review.** v1.0 was rejected under 5.6 ("hidden features") on 2026-12-01, cause unknown. Vegas is a visible option in the New Game sheet, not hidden or gated. It should be mentioned in the Notes for Review for the next build. Showing `$` amounts may also prompt the age-rating question about simulated gambling: no money is involved. The human chose to keep the `$` sign; how to answer the age-rating question stays with the human.
6. **Layout.** `-$52` is wider than `0 points` is short; the stats bar already falls back to stacked layouts, and the playtester checks the largest Dynamic Type size and the Duo fold.

## Test plan

New `SolitaireTests/VegasScoringTests.swift` (slice 1):

1. `newGame(scoring: .vegas)` starts at −52, both `game.score` and `score()`.
2. Waste→foundation and column→foundation each add 5; turning the card underneath over adds nothing.
3. Foundation→column takes 5 off.
4. Waste→column, tap to turn over, draw, and recycling several times in Draw 1 and Draw 3 change nothing.
5. No time penalty: with 10 minutes elapsed, `score()` is unchanged before and after a move.
6. No floor: the score stays negative after moves.
7. Winning ends at 208 with `timeBonus == 0`.
8. Undo restores the previous dollar amount.
9. `newGame()` keeps the mode; `newGame(scoring: .standard)` switches back and starts at 0.
10. A Vegas game saved and restored (JSON round trip and through a save file) stays Vegas; JSON without `scoring` loads as standard.
11. Invariant: a seeded run of legal moves in Vegas, checking `score == 5 × foundation cards − 52` after every move and undo.
12. Standard unchanged: `newGame()` on a fresh model is standard at 0, and all of `GameModelTests` passes unedited.

New `SolitaireTests/ScoreFormatTests.swift` (slice 2): standard `42` → "42 points" and `1` → "1 point"; Vegas `-52` → "-$52", `0` → "$0", `208` → "$208"; spoken Vegas `-52` → "minus 52 dollars".

Every slice's DONE WHEN includes the TEAM.md throwaway-simulator test line returning 0. After merging, the lead runs it again on the combined branch, then @astra plays it (both modes, Draw 1/3, undo, win, background and return, Dynamic Type, VoiceOver, Duo fold). After @neon edits Swift strings, the lead runs the tests once more.
