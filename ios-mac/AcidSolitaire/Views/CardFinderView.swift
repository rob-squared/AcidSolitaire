import SwiftUI

/// Pick a card and it flashes on the board (face-down cards peek face-up for a moment).
struct CardFinderView: View {
    @EnvironmentObject private var game: GameController
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 3), count: 13)

    init() {}

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(Suit.allCases, id: \.self) { suit in
                        ForEach(1...13, id: \.self) { rank in
                            let card = Card(id: 0, suit: suit, rank: rank, faceUp: true)
                            Button {
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                    game.find(rank: rank, suit: suit)
                                }
                            } label: {
                                Image(card.imageName(style: settings.cardStyle))
                                    .resizable()
                                    .interpolation(.high)
                                    .aspectRatio(72.0 / 100.0, contentMode: .fit)
                            }
                            .buttonStyle(PressScaleStyle())
                            .accessibilityLabel("\(card.rankName) of \(suit.imageName)")
                        }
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
