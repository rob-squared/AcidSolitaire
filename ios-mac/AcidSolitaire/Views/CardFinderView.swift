import SwiftUI

/// Pick a card and it flashes on the board (face-down cards peek face-up for a moment).
struct CardFinderView: View {
    @EnvironmentObject private var game: GameController
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 3), count: 13)

    private struct Entry: Identifiable {
        let id: Int
        let suit: Suit
        let rank: Int
    }

    /// Every card in suit order (clubs, diamonds, hearts, spades), ace to king.
    private static let deck: [Entry] = Suit.allCases.flatMap { suit in
        (1...13).map { rank in Entry(id: suit.rawValue * 13 + rank, suit: suit, rank: rank) }
    }

    init() {}

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 6) {
                    // One list of all 52 cards, each with its own id. (Nesting a ForEach over ranks 1...13 inside one
                    // over suits gave the four suits the same ids, so SwiftUI only drew the first suit.)
                    ForEach(Self.deck) { entry in
                        let card = Card(id: 0, suit: entry.suit, rank: entry.rank, faceUp: true)
                        Button {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                game.find(rank: entry.rank, suit: entry.suit)
                            }
                        } label: {
                            Image(card.imageName(style: settings.cardStyle))
                                .resizable()
                                .interpolation(.high)
                                .aspectRatio(72.0 / 100.0, contentMode: .fit)
                        }
                        .buttonStyle(PressScaleStyle())
                        .accessibilityLabel("\(card.rankName) of \(entry.suit.imageName)")
                    }
                }
                .padding(8)
            }
            .navigationTitle("Card Finder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
