import SwiftUI

struct GameView: View {
    @EnvironmentObject private var game: GameController
    @EnvironmentObject private var settings: AppSettings

    var onMenu: () -> Void

    @State private var drag: DragState?
    @State private var showSettings = false
    @State private var showFinder = false
    @State private var confirmNewGame = false
    @State private var confirmRestart = false

    private struct DragState {
        var tappedID: Int?          // card under the finger when the touch began
        var ids: [Int]              // cards that move with the finger (empty if not draggable)
        var translation: CGSize = .zero
        var lifted = false
        var startLocation: CGPoint
    }

    private let titleHeight: CGFloat = 26

    init(onMenu: @escaping () -> Void) {
        self.onMenu = onMenu
    }

    var body: some View {
        ZStack {
            gameContent

            // The win screen covers the whole window, edge to edge, including the toolbar row.
            // Only the New Game button stays, in its usual spot.
            if game.showWin {
                WinOverlayView(kind: game.kind, lines: game.winLines())
                    .transition(.opacity)

                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    toolbar(onlyNewGame: true)
                }
                .transition(.opacity)
            }

            // The game's name drops in, letter by letter, whenever a game is opened.
            AnimatedTitleView(text: game.kind.title, fontSize: titleHeight - 7)
                .id(game.kind)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(.trailing, 6)
                .padding(.top, 1)
        }
        .background(WallpaperBackground().ignoresSafeArea())
        .confirmationDialog("Deal A New Game", isPresented: $confirmNewGame, titleVisibility: .hidden) {
            Button("Deal A New Game", role: .destructive) { game.newGame() }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Restart Current Game", isPresented: $confirmRestart, titleVisibility: .hidden) {
            Button("Restart Current Game", role: .destructive) { game.restart() }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .sheet(isPresented: $showFinder) {
            CardFinderView()
                .presentationDetents([.medium])
        }
    }

    private func toolbar(onlyNewGame: Bool) -> some View {
        GameToolbar(
            onMenu: onMenu,
            onNewGame: {
                if game.needsConfirmation { confirmNewGame = true } else { game.newGame() }
            },
            onRestart: {
                if game.needsConfirmation { confirmRestart = true } else { game.restart() }
            },
            onInfo: { showSettings = true },
            onFinder: { showFinder = true },
            onUndo: { game.undo() },
            onRedo: { game.redo() },
            onHint: { game.hint() },
            canUndo: game.canUndo,
            canRedo: game.canRedo,
            onlyNewGame: onlyNewGame
        )
    }

    private var gameContent: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                let layout = BoardLayout(kind: game.kind, size: geo.size, topInset: titleHeight)
                let placements = layout.placements(for: game.board)
                ZStack(alignment: .topLeading) {
                    Color.clear

                    slots(layout)

                    ForEach(placements) { p in
                        cardView(p, layout: layout)
                    }

                    hintTargetGlow(layout)
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .contentShape(Rectangle())
                .gesture(boardGesture(layout: layout, placements: placements))
                .overlay(alignment: .bottom) {
                    if game.movesStatus == .oneLeft && !game.showWin {
                        OneMoveLeftBanner()
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .overlay {
                    if game.movesStatus == .none && !game.showWin {
                        NoMovesBanner(lines: game.noMovesLines())
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
            }

            toolbar(onlyNewGame: false)
                .opacity(game.showWin ? 0 : 1)
                .allowsHitTesting(!game.showWin)
                .disabled(game.showWin)
        }
    }

    // MARK: - Slots

    @ViewBuilder
    private func slots(_ layout: BoardLayout) -> some View {
        let b = game.board
        let slotScale: CGFloat = 78.0 / 72.0

        ForEach(b.foundations.indices, id: \.self) { i in
            slotImage("slot_green", rect: layout.slotRect(.foundation(i)), scale: slotScale)
        }
        ForEach(b.cells.indices, id: \.self) { i in
            slotImage("slot_yellow", rect: layout.slotRect(.cell(i)), scale: slotScale)
        }
        ForEach(b.tableau.indices, id: \.self) { i in
            slotImage("slot_empty", rect: layout.slotRect(.tableau(i)), scale: 1)
                .opacity(0.55)
        }
        if b.kind == .solitaire, b.stock.isEmpty {
            slotImage(b.waste.isEmpty ? "slot_empty" : "slot_recycle", rect: layout.slotRect(.stock), scale: 81.0 / 72.0)
                .opacity(b.waste.isEmpty ? 0.4 : 1)
        }
    }

    private func slotImage(_ name: String, rect: CGRect, scale: CGFloat) -> some View {
        Image(name)
            .resizable()
            .interpolation(.high)
            .frame(width: rect.width * scale, height: rect.height * scale)
            .position(x: rect.midX, y: rect.midY)
            .allowsHitTesting(false)
    }

    // MARK: - Cards

    @ViewBuilder
    private func cardView(_ p: CardPlacement, layout: BoardLayout) -> some View {
        let dragging = drag?.lifted == true && (drag?.ids.contains(p.id) ?? false)
        let dragIndex = drag?.ids.firstIndex(of: p.id) ?? 0
        let peek = game.foundCardIDs.contains(p.id)
        let showFace = p.card.faceUp || peek
        let radius = layout.cardW * 0.09

        Image(showFace ? p.card.imageName(style: settings.cardStyle) : "card_back")
            .resizable()
            .interpolation(.high)
            .frame(width: p.frame.width, height: p.frame.height)
            .overlay {
                if game.hintCardIDs.contains(p.id) {
                    RoundedRectangle(cornerRadius: radius)
                        .stroke(Color.yellow, lineWidth: 3)
                        .shadow(color: .yellow, radius: 6)
                    SparkleView().frame(width: layout.cardW * 0.6, height: layout.cardW * 0.6)
                } else if peek {
                    RoundedRectangle(cornerRadius: radius)
                        .stroke(Color.orange, lineWidth: 3)
                        .shadow(color: .orange, radius: 8)
                }
            }
            .shadow(color: .black.opacity(dragging ? 0.45 : 0), radius: dragging ? 6 : 0, y: dragging ? 4 : 0)
            .scaleEffect(dragging ? 1.06 : 1)
            .position(x: p.frame.midX, y: p.frame.midY)
            .offset(dragging ? (drag?.translation ?? .zero) : .zero)
            .zIndex(dragging ? 10_000 + Double(dragIndex) : p.z)
            .allowsHitTesting(false)
    }

    @ViewBuilder
    private func hintTargetGlow(_ layout: BoardLayout) -> some View {
        if let target = game.hintTarget {
            let r = hintRect(target, layout: layout)
            RoundedRectangle(cornerRadius: layout.cardW * 0.09)
                .stroke(Color.green, lineWidth: 4)
                .shadow(color: .green, radius: 8)
                .frame(width: r.width + 4, height: r.height + 4)
                .position(x: r.midX, y: r.midY)
                .zIndex(20_000)
                .allowsHitTesting(false)
        }
    }

    private func hintRect(_ target: PileRef, layout: BoardLayout) -> CGRect {
        if case .tableau(let i) = target, let last = layout.tableauOffsets(game.board.tableau[i]).last {
            return layout.cardRect(column: i, y: layout.tableauY + last)
        }
        return layout.slotRect(target)
    }

    // MARK: - Touch handling (drag, drop and tap)

    private func boardGesture(layout: BoardLayout, placements: [CardPlacement]) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                if drag == nil {
                    let hit = placements
                        .sorted { $0.z > $1.z }
                        .first { $0.frame.contains(value.startLocation) }
                    var ids: [Int] = []
                    if let hit, hit.pile != .stock { ids = game.draggableRun(for: hit.id) ?? [] }
                    drag = DragState(tappedID: hit?.id, ids: ids, startLocation: value.startLocation)
                }
                guard var d = drag else { return }
                d.translation = value.translation
                if !d.lifted, !d.ids.isEmpty, hypot(value.translation.width, value.translation.height) > 6 {
                    d.lifted = true
                    game.playPickup()
                }
                drag = d
            }
            .onEnded { value in
                guard let d = drag else { return }
                let distance = hypot(value.translation.width, value.translation.height)

                if distance < 8 {
                    drag = nil
                    if let id = d.tappedID {
                        game.tapCard(id)
                    } else if layout.slotRect(.stock).contains(d.startLocation) {
                        game.tapStock()
                    }
                    return
                }

                guard d.lifted, let leadID = d.ids.first,
                      let lead = placements.first(where: { $0.id == leadID }) else {
                    drag = nil
                    return
                }
                let moved = lead.frame.offsetBy(dx: value.translation.width, dy: value.translation.height)
                let candidates = layout.dropCandidates(for: moved, board: game.board)
                withAnimation(GameController.moveAnimation) { drag = nil }
                game.drop(cardID: leadID, onto: candidates)
            }
    }
}

/// Twinkling sparkle used by the hint button ("Sparkle Hint").
struct SparkleView: View {
    @State private var on = false

    init() {}

    var body: some View {
        Image("sparkle")
            .resizable()
            .scaledToFit()
            .rotationEffect(.degrees(on ? 90 : 0))
            .scaleEffect(on ? 1.2 : 0.7)
            .opacity(on ? 1 : 0.5)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true)) { on = true }
            }
    }
}
