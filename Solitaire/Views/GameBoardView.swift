import SwiftUI

struct GameBoardView: View {
    let model: GameModel
    let placement: BoardPlacement
    var activeHint: MoveHint? = nil

    var body: some View {
        let layout = BoardLayout(
            game: model.game,
            width: placement.width,
            gutter: placement.gutter,
            maxHeight: placement.boardHeight
        )
        GameBoardCanvas(model: model, layout: layout, activeHint: activeHint)
    }
}

/// Separate from `GameBoardView` so `@GestureState` drag updates don't rebuild
/// `BoardLayout` on every touch frame.
private struct GameBoardCanvas: View {
    private struct DragSession {
        let leadID: String
        let source: CardSource
        let cardIDs: [String]
        var translation: CGSize
    }

    let model: GameModel
    let layout: BoardLayout
    let activeHint: MoveHint?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // Gesture state also resets when a drag is cancelled (an alert appearing,
    // a scroll taking over), so a card can't be left stranded mid-drag.
    @GestureState(reset: { _, transaction in
        transaction.animation = UIAccessibility.isReduceMotionEnabled ? nil : .spring(duration: 0.25)
    })
    private var dragSession: DragSession?
    @State private var settlingCardIDs: [String] = []
    @State private var settleTask: Task<Void, Never>?

    private let coordinateSpace = "solitaire-board"

    var body: some View {
        let highlightedTarget = activeTarget()

        ZStack(alignment: .topLeading) {
            pilePlaceholders(highlightedTarget: highlightedTarget)

            ForEach(layout.entries) { entry in
                let isDragged = dragSession?.cardIDs.contains(entry.id) == true
                let translation = isDragged ? dragSession?.translation ?? .zero : .zero
                let dragIndex = dragSession?.cardIDs.firstIndex(of: entry.id)
                let elevatedIndex = dragIndex ?? settlingCardIDs.firstIndex(of: entry.id)
                let isDraggable = !model.hasWon && !entry.isStock && entry.isInteractive && entry.card.isFaceUp
                let isCoveredFannedWaste = !entry.isInteractive && !entry.isStock && entry.source == nil
                    && model.game.drawCount == .three && model.game.waste.contains(where: { $0.id == entry.id })
                let legalTargets = entry.isInteractive && !entry.isStock
                    ? entry.source.map { model.legalTargets(for: $0) } ?? []
                    : []

                CardView(
                    card: entry.card,
                    width: layout.cardWidth,
                    showsShadow: entry.showsShadow || isDragged
                )
                .contentShape(Rectangle())
                .shadow(
                    color: .black.opacity(isDragged ? 0.35 : 0),
                    radius: isDragged ? 12 : 0,
                    y: isDragged ? 8 : 0
                )
                .position(
                    x: entry.origin.x + layout.cardSize.width / 2 + translation.width,
                    y: entry.origin.y + layout.cardSize.height / 2 + translation.height
                )
                .zIndex(elevatedIndex.map { 1_000 + Double($0) } ?? Double(entry.zIndex))
                .allowsHitTesting(entry.isInteractive)
                .onTapGesture {
                    if entry.isStock {
                        model.drawFromStock()
                    } else if let source = entry.source {
                        model.smartMove(from: source)
                    }
                }
                .gesture(dragGesture(for: entry), isEnabled: isDraggable)
                .accessibilityHidden(!entry.isInteractive && !isCoveredFannedWaste)
                .accessibilityLabel(accessibilityLabel(for: entry, isCoveredWaste: isCoveredFannedWaste))
                .accessibilityAddTraits(entry.isInteractive ? .isButton : [])
                .accessibilityHint(entry.isInteractive ? accessibilityHint(for: entry) : "")
                .accessibilityActions {
                    if let source = entry.source {
                        ForEach(legalTargets, id: \.self) { target in
                            Button(accessibilityActionTitle(for: target)) {
                                _ = model.move(from: source, to: target)
                            }
                        }
                    }
                }
            }

            if dragSession == nil, let activeHint {
                hintOverlay(for: activeHint)
            }
        }
        .frame(width: layout.width, height: layout.height, alignment: .topLeading)
        .coordinateSpace(.named(coordinateSpace))
        .animation(reduceMotion ? nil : .snappy(duration: 0.24), value: model.game.boardState)
        .accessibilitySortPriority(1)
        .onDisappear {
            settleTask?.cancel()
        }
    }

    @ViewBuilder
    private func pilePlaceholders(highlightedTarget: DropTarget?) -> some View {
        if model.game.stock.isEmpty {
            Button(action: model.drawFromStock) {
                EmptyPileView(
                    width: layout.cardWidth,
                    systemImage: model.game.waste.isEmpty ? nil : "arrow.counterclockwise"
                )
            }
            .buttonStyle(.plain)
            .disabled(model.game.waste.isEmpty)
            .position(
                x: layout.stockFrame.midX,
                y: layout.stockFrame.midY
            )
            .accessibilityLabel(model.game.waste.isEmpty ? "Empty stock" : "Recycle waste")
            .accessibilityHint(
                model.game.waste.isEmpty ? "" : "Double-tap to turn the waste back into the stock"
            )
        }

        // Always rendered underneath so dragging the last card off a pile
        // immediately reveals the empty slot instead of blank felt.
        EmptyPileView(width: layout.cardWidth)
            .position(x: layout.wasteFrame.midX, y: layout.wasteFrame.midY)
            .zIndex(-1)
            .accessibilityHidden(true)

        ForEach(layout.foundationFrames.indices, id: \.self) { index in
            let frame = layout.foundationFrames[index]
            let isEmpty = model.game.foundations[index].isEmpty
            EmptyPileView(
                width: layout.cardWidth,
                hint: "A",
                isHighlighted: isEmpty && highlightedTarget == .foundation(index)
            )
            .position(x: frame.midX, y: frame.midY)
            .zIndex(-1)
            .accessibilityHidden(!isEmpty)
            .accessibilityLabel("Foundation \(index + 1), empty")

            if !isEmpty && highlightedTarget == .foundation(index) {
                dropHighlight(frame: frame)
            }
        }

        ForEach(layout.tableauFrames.indices, id: \.self) { column in
            let frame = layout.tableauFrames[column]
            let topFrame = layout.topTableauFrames[column]
            let isEmpty = model.game.tableau[column].isEmpty
            EmptyPileView(
                width: layout.cardWidth,
                hint: "K",
                isHighlighted: isEmpty && highlightedTarget == .tableau(column)
            )
            .position(x: frame.midX, y: frame.minY + layout.cardSize.height / 2)
            .zIndex(-1)
            .accessibilityHidden(!isEmpty)
            .accessibilityLabel("Tableau column \(column + 1), empty")

            if !isEmpty && highlightedTarget == .tableau(column) {
                dropHighlight(frame: topFrame)
            }
        }
    }

    private func dropHighlight(frame: CGRect) -> some View {
        RoundedRectangle(cornerRadius: max(5, frame.width * 0.1), style: .continuous)
            .stroke(GameTheme.accent, lineWidth: 2.5)
            .background {
                RoundedRectangle(cornerRadius: max(5, frame.width * 0.1), style: .continuous)
                    .fill(GameTheme.accent.opacity(0.1))
            }
            .shadow(color: GameTheme.accent.opacity(0.35), radius: 8)
            .frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY)
            .zIndex(900)
            .allowsHitTesting(false)
    }

    @ViewBuilder
    private func hintOverlay(for hint: MoveHint) -> some View {
        switch hint {
        case .drawFromStock, .recycleWaste:
            HintRing(frame: layout.stockFrame, isDestination: false, reduceMotion: reduceMotion)
        case let .flip(column, _):
            if layout.topTableauFrames.indices.contains(column) {
                HintRing(frame: layout.topTableauFrames[column], isDestination: false, reduceMotion: reduceMotion)
            }
        case let .move(source, target):
            if let sourceFrame = frame(for: source) {
                HintRing(frame: sourceFrame, isDestination: false, reduceMotion: reduceMotion)
            }
            if let targetFrame = frame(for: target) {
                HintRing(frame: targetFrame, isDestination: true, reduceMotion: reduceMotion)
            }
        }
    }

    private func frame(for source: CardSource) -> CGRect? {
        switch source {
        case .waste:
            guard let entry = layout.entries.last(where: { $0.source == .waste }) else { return nil }
            return CGRect(origin: entry.origin, size: layout.cardSize)
        case let .foundation(index):
            guard layout.foundationFrames.indices.contains(index) else { return nil }
            return layout.foundationFrames[index]
        case let .tableau(column, index):
            guard layout.topTableauFrames.indices.contains(column),
                  let entry = layout.entries.first(where: { $0.source == .tableau(column: column, index: index) }) else {
                return nil
            }
            let bottom = layout.topTableauFrames[column].maxY
            return CGRect(
                x: entry.origin.x,
                y: entry.origin.y,
                width: layout.cardWidth,
                height: max(layout.cardSize.height, bottom - entry.origin.y)
            )
        }
    }

    private func frame(for target: DropTarget) -> CGRect? {
        switch target {
        case let .foundation(index):
            guard layout.foundationFrames.indices.contains(index) else { return nil }
            return layout.foundationFrames[index]
        case let .tableau(column):
            guard layout.topTableauFrames.indices.contains(column) else { return nil }
            return layout.topTableauFrames[column]
        }
    }

    private func dragGesture(for entry: BoardEntry) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .named(coordinateSpace))
            .updating($dragSession) { value, session, _ in
                guard !model.hasWon, !entry.isStock, let source = entry.source else { return }
                if session == nil {
                    let cards = model.draggableCards(from: source)
                    guard !cards.isEmpty else { return }
                    session = DragSession(
                        leadID: entry.id,
                        source: source,
                        cardIDs: cards.map(\.id),
                        translation: value.translation
                    )
                }
                guard session?.leadID == entry.id else { return }
                session?.translation = value.translation
            }
            .onEnded { value in
                // The board may have changed mid-drag, so only drop the card
                // that is still being dragged from its source.
                guard !model.hasWon, !entry.isStock, let source = entry.source else { return }
                let cards = model.draggableCards(from: source)
                guard cards.first?.id == entry.id else { return }

                // Keep dragged cards above other piles while they spring home
                // or glide to their target.
                if !reduceMotion {
                    keepElevatedDuringAnimation(cards.map(\.id))
                }

                let draggedFrame = CGRect(
                    x: entry.origin.x + value.translation.width,
                    y: entry.origin.y + value.translation.height,
                    width: layout.cardWidth,
                    height: layout.cardSize.height
                )
                guard let target = layout.dropTarget(for: draggedFrame, accepting: {
                    model.canMove(from: source, to: $0)
                }) else { return }
                withAnimation(reduceMotion ? nil : .spring(duration: 0.25)) {
                    _ = model.move(from: source, to: target)
                }
            }
    }

    private func keepElevatedDuringAnimation(_ cardIDs: [String]) {
        settlingCardIDs = cardIDs
        settleTask?.cancel()
        settleTask = Task {
            try? await Task.sleep(for: .milliseconds(280))
            guard !Task.isCancelled else { return }
            settlingCardIDs = []
        }
    }

    private func activeTarget() -> DropTarget? {
        guard let session = dragSession,
              let entry = layout.entries.first(where: { $0.id == session.leadID }) else { return nil }
        let frame = CGRect(
            x: entry.origin.x + session.translation.width,
            y: entry.origin.y + session.translation.height,
            width: layout.cardWidth,
            height: layout.cardSize.height
        )
        return layout.dropTarget(for: frame) { model.canMove(from: session.source, to: $0) }
    }

    private func accessibilityLabel(for entry: BoardEntry, isCoveredWaste: Bool) -> String {
        if entry.isStock {
            let count = model.game.stock.count
            return "Stock, \(count) \(count == 1 ? "card" : "cards")"
        }
        if isCoveredWaste {
            return "Waste, covered, \(entry.card.accessibilityName)"
        }
        guard let source = entry.source else {
            return entry.card.isFaceUp ? entry.card.accessibilityName : "Face-down card"
        }
        switch source {
        case .waste:
            return "Waste, \(entry.card.accessibilityName)"
        case let .foundation(index):
            return "Foundation \(index + 1), \(entry.card.accessibilityName)"
        case let .tableau(column, index):
            let pile = model.game.tableau[column]
            if !entry.card.isFaceUp {
                return "Column \(column + 1), face-down card"
            }
            var parts = ["Column \(column + 1)", entry.card.accessibilityName]
            let runCount = pile.count - index
            if runCount > 1 {
                parts.append("stack of \(runCount) cards")
            }
            let hiddenCount = pile[..<index].filter { !$0.isFaceUp }.count
            if hiddenCount > 0 && (index == 0 || !pile[index - 1].isFaceUp) {
                parts.append("\(hiddenCount) face-down below")
            }
            return parts.joined(separator: ", ")
        }
    }

    private func accessibilityHint(for entry: BoardEntry) -> String {
        if entry.isStock {
            return "Double-tap to draw \(model.game.drawCount.rawValue == 1 ? "one card" : "three cards")"
        }
        if !entry.card.isFaceUp {
            return "Double-tap to turn over"
        }
        if case .foundation = entry.source {
            return "Drag or use actions to move back to a column"
        }
        return "Double-tap to auto-place, or drag to move"
    }

    private func accessibilityActionTitle(for target: DropTarget) -> String {
        switch target {
        case let .foundation(index):
            return "Move to Foundation \(index + 1)"
        case let .tableau(column):
            if let top = model.game.tableau[column].last {
                return "Move to Column \(column + 1), on \(top.accessibilityName)"
            }
            return "Move to empty Column \(column + 1)"
        }
    }
}

private struct HintRing: View {
    let frame: CGRect
    let isDestination: Bool
    let reduceMotion: Bool

    @State private var isPulsing = false

    private var cornerRadius: CGFloat { max(5, frame.width * 0.1) }

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .stroke(
                GameTheme.accent,
                style: StrokeStyle(
                    lineWidth: isDestination ? 2.5 : 3,
                    dash: isDestination ? [6, 4] : []
                )
            )
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(GameTheme.accent.opacity(isDestination ? 0.16 : 0.1))
            }
            .shadow(color: GameTheme.accent.opacity(0.55), radius: isPulsing ? 11 : 6)
            .opacity(isPulsing ? 1 : 0.72)
            .frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY)
            .zIndex(isDestination ? 910 : 920)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                guard !reduceMotion else {
                    isPulsing = true
                    return
                }
                withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) {
                    isPulsing = true
                }
            }
    }
}
