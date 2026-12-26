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
        #if targetEnvironment(macCatalyst)
        // On the Mac, settings is a panel inside the window (same layout as the Windows version).
        .overlay {
            if showSettings {
                MacSettingsPanel(close: { withAnimation(.easeOut(duration: 0.15)) { showSettings = false } })
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: showSettings)
        #else
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        #endif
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

                    hintStars(layout, placements: placements)
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .contentShape(Rectangle())
                .gesture(boardGesture(layout: layout, placements: placements))
                // Screen readers see one element per pile instead of the card pictures (BoardAccessibility.swift).
                .accessibilityElement(children: .contain)
                .accessibilityChildren { BoardAccessibilityLayer(game: game, layout: layout) }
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

        Image(showFace ? p.card.imageName(style: settings.cardStyle) : settings.cardBack.imageName)
            .resizable()
            .interpolation(.high)
            .frame(width: p.frame.width, height: p.frame.height)
            // Switch face/back at once instead of cross-fading during the move. Otherwise, when the waste pile is
            // turned back over, the card landing on top of the deck (the next one drawn) shows its face briefly.
            // The card still glides to its new place: the position animation is applied further out.
            .transaction { $0.animation = nil }
            .overlay {
                if game.hintCardID == p.id {
                    RoundedRectangle(cornerRadius: radius)
                        .stroke(EffectSpec.hintGreen, lineWidth: max(2.5, layout.cardW * 0.05))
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

    /// Sparkle Hint: yellow stars fly from the card to move to where it goes (no outline on the destination).
    /// When the hint is "deal from the deck", the deck gets the green outline and the stars glint there.
    @ViewBuilder
    private func hintStars(_ layout: BoardLayout, placements: [CardPlacement]) -> some View {
        if let target = game.hintTarget {
            let to = hintRect(target, layout: layout)
            let from = game.hintCardID.flatMap { id in placements.first(where: { $0.id == id })?.frame } ?? to
            let start = game.hintStarted
            let inset = layout.cardW * 0.1
            let cardW = layout.cardW, cardH = layout.cardH
            ZStack(alignment: .topLeading) {
                if game.hintCardID == nil {
                    RoundedRectangle(cornerRadius: cardW * 0.09)
                        .stroke(EffectSpec.hintGreen, lineWidth: max(2.5, cardW * 0.05))
                        .frame(width: to.width, height: to.height)
                        .position(x: to.midX, y: to.midY)
                }
                TimelineView(.animation) { timeline in
                    Canvas { ctx, _ in
                        let t = timeline.date.timeIntervalSince(start)
                        let stars = EffectSpec.hintStars(t, x0: from.minX + inset, y0: from.minY + inset,
                                                         x1: to.minX + inset, y1: to.minY + inset, cardW: cardW, cardH: cardH)
                        let images = [false: ctx.resolve(Image("sparkle")), true: ctx.resolve(Image("sparkle2"))]
                        for s in stars where s.alpha > 0 {
                            var c = ctx
                            c.opacity = s.alpha
                            if s.glow > 0 {
                                let rect = CGRect(x: s.x - s.glow, y: s.y - s.glow, width: s.glow * 2, height: s.glow * 2)
                                c.fill(Path(ellipseIn: rect), with: .radialGradient(
                                    Gradient(colors: [Color(red: 1, green: 1, blue: 0.75).opacity(0.75), Color(red: 1, green: 1, blue: 0.47).opacity(0)]),
                                    center: CGPoint(x: s.x, y: s.y), startRadius: 0, endRadius: s.glow))
                            }
                            c.translateBy(x: s.x, y: s.y)
                            c.rotate(by: .radians(s.rotation))
                            c.draw(images[s.glint]!, in: CGRect(x: -s.size / 2, y: -s.size / 2, width: s.size, height: s.size))
                        }
                    }
                }
            }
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

