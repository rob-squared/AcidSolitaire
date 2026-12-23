import SwiftUI

/// "How to Play": the rules of Klondike, Spider and Freecell, from help.json (the same text every platform shows).
struct HelpView: View {
    private struct Block: Decodable {
        let h: String?
        let p: String?
        let li: String?
        let game: String?
    }

    private static let blocks: [Block] = {
        guard let url = Bundle.main.url(forResource: "help", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([Block].self, from: data) else { return [] }
        return list
    }()

    init() {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(Self.blocks.enumerated()), id: \.offset) { i, block in
                    if let h = block.h {
                        HStack(spacing: 12) {
                            if let game = block.game {
                                Image("logo_\(game)")
                                    .resizable()
                                    .frame(width: 44, height: 44)
                                    .accessibilityHidden(true)
                            }
                            Text(h)
                                .font(.title3.weight(.semibold))
                                .accessibilityAddTraits(.isHeader)
                        }
                        .padding(.top, i == 0 ? 4 : 18)
                    } else if let p = block.p {
                        Text(p)
                    } else if let li = block.li {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("•")
                            Text(li)
                        }
                        .padding(.leading, 4)
                    }
                }
            }
            .frame(maxWidth: 640, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("How to Play")
        .navigationBarTitleDisplayMode(.inline)
    }
}
