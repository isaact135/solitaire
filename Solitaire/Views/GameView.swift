import SwiftUI

struct GameView: View {
    let model: GameModel

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showNewGame = false
    @State private var isStuck = false
    @State private var showStuck = false
    @State private var showWin = false
    @State private var statsBarHeight: CGFloat = 26
    @State private var autoCompleteTask: Task<Void, Never>?
    @State private var activeHint: MoveHint?
    @State private var hintTask: Task<Void, Never>?
    @State private var hintTrigger = 0

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                // The stats line and the board share one placement so the line
                // sits on the board's leading edge, and both avoid the fold.
                let placement = BoardPlacement(
                    containerSize: CGSize(
                        width: proxy.size.width,
                        height: proxy.size.height - statsBarHeight
                    ),
                    fold: proxy.verticalFold
                )
                BoardContainer(
                    model: model,
                    placement: placement,
                    activeHint: activeHint,
                    isAutoCompleting: autoCompleteTask != nil,
                    reduceMotion: reduceMotion,
                    autoComplete: startAutoComplete
                )
                .safeAreaBar(edge: .top, spacing: 0) {
                    GameStatsBar(model: model, placement: placement)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                            statsBarHeight = height
                        }
                }
            }
            .background(GameBackground())
            .navigationTitle("Solitaire")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        clearHint()
                        cancelAutoComplete()
                        model.undo()
                    } label: {
                        Label("Undo", systemImage: "arrow.uturn.backward")
                    }
                    .disabled(!model.canUndo)
                    .accessibilityHint("Restores the previous position")
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button(action: requestHint) {
                        Label("Hint", systemImage: "lightbulb")
                    }
                    .disabled(model.hasWon || autoCompleteTask != nil)
                    .accessibilityHint("Highlights a suggested move")

                    Button {
                        clearHint()
                        cancelAutoComplete()
                        showNewGame = true
                    } label: {
                        Label("New Game", systemImage: "plus")
                    }
                    .accessibilityHint("Choose draw and scoring options, then deal a new game")
                }
            }
        }
        .tint(GameTheme.accent)
        .sensoryFeedback(.impact(weight: .light), trigger: model.game.moves)
        .sensoryFeedback(.selection, trigger: hintTrigger)
        .sensoryFeedback(.success, trigger: model.hasWon) { _, hasWon in hasWon }
        .sheet(isPresented: $showNewGame) {
            NewGameView(
                initialDrawCount: model.game.drawCount,
                initialScoring: model.game.scoring
            ) { drawCount, scoring in
                startNewGame(drawCount: drawCount, scoring: scoring)
            }
        }
        .sheet(isPresented: $showWin) {
            WinView(model: model) {
                startNewGame(drawCount: model.game.drawCount, scoring: model.game.scoring)
            }
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
        }
        .alert("No useful moves left", isPresented: $showStuck) {
            Button("Undo Move", action: model.undo)
                .disabled(!model.canUndo)
            Button("New Deal") {
                startNewGame(drawCount: model.game.drawCount, scoring: model.game.scoring)
            }
            Button("Keep Looking", role: .cancel) {}
        } message: {
            Text(
                model.game.onlyFaceUpCardsLeft
                    ? "The remaining cards can't be cleared to the foundations. Undo a move or start a new deal."
                    : "No move will turn over another card or play one from the deck. Undo a move or start a new deal."
            )
        }
        // Alerts once each time the game becomes stuck, not after every move.
        // Keyed on card positions so timer pauses don't re-run the search.
        .task(id: model.game.boardState) {
            let wasStuck = isStuck
            let stuck = await model.checkIfStuck()
            guard !Task.isCancelled else { return }
            isStuck = stuck
            guard stuck, !wasStuck else { return }
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            showStuck = true
        }
        .onChange(of: model.game.boardState) { _, _ in
            clearHint()
        }
        .onChange(of: model.hasWon) { _, hasWon in
            if hasWon {
                clearHint()
                cancelAutoComplete()
                showWin = true
            }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: model.resume()
            case .inactive, .background:
                clearHint()
                cancelAutoComplete()
                model.pause()
            default: break
            }
        }
        .onAppear {
            showWin = model.hasWon
        }
        .onDisappear {
            clearHint()
            cancelAutoComplete()
        }
    }

    private func startNewGame(drawCount: DrawCount, scoring: ScoringMode) {
        clearHint()
        cancelAutoComplete()
        showNewGame = false
        showWin = false
        showStuck = false
        isStuck = false
        model.newGame(drawCount: drawCount, scoring: scoring)
    }

    private func requestHint() {
        clearHint()
        let board = model.game.boardState
        hintTask = Task {
            let hint = await model.findHint()
            guard !Task.isCancelled, model.game.boardState == board else { return }
            guard let hint else {
                isStuck = true
                showStuck = true
                AccessibilityNotification.Announcement("No useful moves left").post()
                return
            }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                activeHint = hint
            }
            hintTrigger += 1
            AccessibilityNotification.Announcement(model.hintDescription(for: hint)).post()
            try? await Task.sleep(for: .seconds(2.8))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
                activeHint = nil
            }
        }
    }

    private func clearHint() {
        hintTask?.cancel()
        hintTask = nil
        activeHint = nil
    }

    private func startAutoComplete() {
        guard autoCompleteTask == nil, model.canAutoComplete else { return }
        clearHint()
        autoCompleteTask = Task {
            defer { autoCompleteTask = nil }
            while !Task.isCancelled, let step = model.nextAutoCompleteMove() {
                if reduceMotion {
                    _ = model.move(from: step.source, to: step.target)
                } else {
                    withAnimation(.snappy(duration: 0.18)) {
                        _ = model.move(from: step.source, to: step.target)
                    }
                    try? await Task.sleep(for: .milliseconds(65))
                }
            }
        }
    }

    private func cancelAutoComplete() {
        autoCompleteTask?.cancel()
        autoCompleteTask = nil
    }
}

private struct GameBackground: View {
    var body: some View {
        ZStack {
            GameTheme.table
            RadialGradient(
                colors: [GameTheme.tableLight.opacity(0.75), GameTheme.table.opacity(0)],
                center: .top,
                startRadius: 10,
                endRadius: 650
            )
            LinearGradient(
                colors: [.clear, .black.opacity(0.18)],
                startPoint: .center,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }
}

private struct BoardContainer: View {
    let model: GameModel
    let placement: BoardPlacement
    let activeHint: MoveHint?
    let isAutoCompleting: Bool
    let reduceMotion: Bool
    let autoComplete: () -> Void

    private var showsAutoComplete: Bool {
        model.canAutoComplete && !isAutoCompleting
    }

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 16) {
                GameBoardView(model: model, placement: placement, activeHint: activeHint)
                if !model.canAutoComplete {
                    Text("Tap a card to auto-place it, or drag to move stacks.")
                        .font(.footnote)
                        .foregroundStyle(GameTheme.tableForeground.opacity(0.65))
                        .multilineTextAlignment(.center)
                        .frame(width: placement.leadingWidth)
                        .accessibilityHidden(true)
                }
            }
            .padding(.leading, placement.originX)
            .padding(.vertical, 12)
            .padding(.bottom, showsAutoComplete ? 64 : 0)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .overlay(alignment: .bottomLeading) {
            if showsAutoComplete {
                Button(action: autoComplete) {
                    Label("Auto-Complete", systemImage: "sparkles")
                }
                .buttonStyle(.glassProminent)
                .foregroundStyle(GameTheme.ink)
                .controlSize(.large)
                .frame(width: placement.leadingWidth)
                .padding(.leading, placement.originX)
                .padding(.bottom, 12)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: showsAutoComplete)
    }
}

extension GeometryProxy {
    /// The span of an active vertical fold, such as a half-open iPhone Duo's
    /// hinge, in this proxy's coordinate space.
    var verticalFold: ClosedRange<CGFloat>? {
        guard #available(iOS 27.1, *),
              let fold = reservedRegions(kind: .division).first(where: {
                  $0.isActive && $0.frame.height > $0.frame.width
              }) else { return nil }
        return fold.frame.minX...fold.frame.maxX
    }
}

