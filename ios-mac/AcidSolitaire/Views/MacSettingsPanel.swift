import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

/// Settings on the Mac: a panel inside the game window (most of its height, centred over the dimmed game)
/// holding one long scrolling page. It is laid out the same as the Windows version (SettingsPanel.cs):
/// same sections in the same order, same sizes, colours and spacing.
/// iPhone and iPad keep the page-by-page SettingsView.
struct MacSettingsPanel: View {
    var close: () -> Void

    @EnvironmentObject private var game: GameController
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var stats: StatsStore
    @EnvironmentObject private var wallpaper: WallpaperManager

    @State private var showHelp = false
    @State private var showStatsDetails = false
    @State private var detailKind: GameKind = .solitaire
    @State private var confirmReset = false
    @State private var pickKind: GameKind = .solitaire
    @State private var numberText = ""
    @State private var showAllUnfinished = false
    @State private var photoItem: PhotosPickerItem?
    @State private var showAlbums = false
    @State private var showFolderPicker = false
    @State private var volumeBeforeMute = 0.8
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var exportDoc: BackupDocument?
    @State private var pendingRestore: Data?
    @State private var message: String?

    init(close: @escaping () -> Void) {
        self.close = close
    }

    // Shared look (Windows uses the same values)
    private enum Look {
        static let page = Color(red: 0.949, green: 0.949, blue: 0.969)        // #F2F2F7
        static let separator = Color(red: 0.898, green: 0.898, blue: 0.918)   // #E5E5EA
        static let secondary = Color(red: 0.427, green: 0.427, blue: 0.447)   // #6D6D72
        static let blue = Color(red: 0, green: 0.478, blue: 1)                // #007AFF
        static let red = Color(red: 1, green: 0.231, blue: 0.188)             // #FF3B30
        static let body = Font.system(size: 13)
        static let maxWidth: CGFloat = 500
        static let heightShare: CGFloat = 0.92
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.opacity(0.4)
                    .ignoresSafeArea()
                    .onTapGesture { close() }
                VStack(spacing: 0) {
                    header
                    Rectangle().fill(Color(red: 0.82, green: 0.82, blue: 0.84)).frame(height: 1)
                    if showHelp {
                        ScrollView { HelpContent().padding(.horizontal, 16).padding(.vertical, 12) }
                    } else {
                        ScrollView { page.padding(.horizontal, 16).padding(.bottom, 24) }
                    }
                }
                .frame(width: min(Look.maxWidth, geo.size.width - 24), height: geo.size.height * Look.heightShare)
                .background(Look.page)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .shadow(color: .black.opacity(0.35), radius: 24, y: 8)
                .environment(\.colorScheme, .light)
            }
        }
        .font(Look.body)
        .onAppear { pickKind = game.kind; detailKind = game.kind }
        .sheet(isPresented: $showAlbums) {
            NavigationStack {
                AlbumPickerView()
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showAlbums = false } } }
            }
            .frame(minWidth: 380, minHeight: 460)
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) { await wallpaper.usePhoto(data: data) }
                photoItem = nil
            }
        }
        .fileExporter(isPresented: $showExporter, document: exportDoc, contentType: .xml,
                      defaultFilename: BackupXML.suggestedFileName) { result in
            if case .failure(let error) = result { message = error.localizedDescription } else { message = "Backup saved." }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.xml, .data]) { result in
            switch result {
            case .success(let url):
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                do { pendingRestore = try Data(contentsOf: url) } catch { message = error.localizedDescription }
            case .failure(let error):
                message = error.localizedDescription
            }
        }
        .confirmationDialog("Replace your current settings, stats and saved games with this backup?",
                            isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }),
                            titleVisibility: .visible) {
            Button("Restore", role: .destructive) {
                guard let data = pendingRestore else { return }
                pendingRestore = nil
                do { try BackupXML.restore(from: data, controller: game); close() } catch { message = error.localizedDescription }
            }
            Button("Cancel", role: .cancel) { pendingRestore = nil }
        }
        .confirmationDialog("Reset all \(detailKind.shortTitle) stats? This can't be undone.",
                            isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset", role: .destructive) { stats.reset(kind: detailKind) }
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    // MARK: - Top bar

    private var header: some View {
        ZStack {
            Text(showHelp ? "How to Play" : game.kind.title)
                .font(.system(size: 14, weight: .semibold))
            HStack {
                if showHelp {
                    Button { showHelp = false } label: { Text("‹ Back").font(.system(size: 14)) }
                        .buttonStyle(.borderless).foregroundStyle(Look.blue)
                }
                Spacer()
                Button { close() } label: { Text("Done").font(.system(size: 14, weight: .semibold)) }
                    .buttonStyle(.borderless).foregroundStyle(Look.blue)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 16)
        }
        .frame(height: 50)
        .background(Color.white.opacity(0.94))
    }

    // MARK: - The page

    private var page: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader("Stats")
            StatsCardView(kind: game.kind, gameLabel: "\(game.kind.numberPrefix)\(game.board.gameNumber)")
            group { statsDetails }
                .padding(.top, 10)

            sectionHeader("Games")
            group {
                row {
                    Picker("Game", selection: $pickKind) {
                        ForEach(GameKind.allCases) { Text($0.shortTitle).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden()
                }
                divider
                row { link("Play a Random \(pickKind.shortTitle) Game") { play(nil) } }
                divider
                row {
                    HStack(spacing: 10) {
                        TextField("Game number", text: $numberText)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 140)
                        link("Play Game #\(numberText.isEmpty ? "…" : numberText)") { play(Int(numberText)) }
                            .disabled(Int(numberText) == nil)
                    }
                }
            }
            footnote("The same number always deals the same cards on the Mac, iPhone, Android, Windows and the web.")

            sectionHeader("Unfinished Games")
            group { unfinishedRows }
            footnote("Replay lost games to boost your win percentage.")

            sectionHeader("Background Image")
            ZStack {
                WallpaperBackground()
                if wallpaper.isLoading { ProgressView().tint(.white) }
            }
            .frame(height: 150)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            group {
                row { wallpaperTiles }
                divider
                row {
                    PhotosPicker(selection: $photoItem, matching: .images) { Text("Choose a Photo…").foregroundStyle(Look.blue) }
                        .buttonStyle(.borderless)
                }
                divider
                row { link("Choose an Album…") { showAlbums = true } }
                divider
                row {
                    // Its own file importer, on this row: two on the same view (the backup one is on the page)
                    // can stop one of them from opening.
                    link("Choose a Folder…") { showFolderPicker = true }
                        .fileImporter(isPresented: $showFolderPicker, allowedContentTypes: [.folder]) { result in
                            guard case .success(let url) = result else { return }
                            Task {
                                if await wallpaper.useFolder(url) == 0 {
                                    message = "There are no pictures in \"\(url.lastPathComponent)\" (JPEG, PNG, HEIC, GIF, TIFF, BMP or WebP)."
                                }
                            }
                        }
                }
                divider
                row { Text(sourceText).foregroundStyle(Look.secondary) }
                divider
                row { switchRow("New Random Background on Win", isOn: $settings.randomWallpaperOnWin) }
                divider
                row { link("Shuffle Now") { Task { await wallpaper.shuffle() } }.disabled(settings.wallpaperMode == .photo) }
            }
            .padding(.top, 10)
            footnote("Choose a Photos album or a folder on your Mac, and the background is picked at random from its pictures (a folder's sub-folders count too).")

            sectionHeader("Game Sound")
            group { row { volumeRow } }

            sectionHeader("Rules")
            group {
                row { labeled("Solitaire Draw") { segmented([(1, "Draw 1"), (3, "Draw 3")], $settings.drawCount, width: 180) } }
                divider
                row { labeled("Spider Suits") { segmented([(1, "1 Suit"), (2, "2 Suits"), (4, "4 Suits")], $settings.spiderSuits, width: 220) } }
            }
            footnote("Rule changes apply to your next new game.")

            sectionHeader("Cards")
            group {
                row { segmented(CardStyle.allCases.map { ($0, $0.title) }, $settings.cardStyle, width: nil) }
                divider
                row { cardSamples }
                divider
                row { CardBackPicker(selection: $settings.cardBack) }
            }

            sectionHeader("Moving Cards")
            group {
                row { switchRow("Click to Move", isOn: $settings.tapToMove) }
                divider
                row { switchRow("Auto-Move to Foundation", isOn: $settings.autoMoveToFoundation) }
            }
            footnote("You can drag cards back off the foundation piles. A card you drag off stays where you put it and won't be auto-moved back.")

            sectionHeader("Backup & Restore")
            group {
                row { link("Export Backup (XML)…") { exportDoc = BackupDocument(data: BackupXML.makeBackup()); showExporter = true } }
                divider
                row { link("Restore from Backup…") { showImporter = true } }
            }
            footnote("Saves your settings, stats, unfinished game list and games in progress to an XML file. Backups also work with the iPhone, Android and Windows versions.")

            sectionHeader("About")
            group { row { about } }
            group {
                Button { showHelp = true } label: {
                    HStack(spacing: 10) {
                        Image("icon_help").resizable().frame(width: 28, height: 28)
                        Text("How to Play").foregroundStyle(.black)
                        Spacer()
                        Text("›").font(.system(size: 20)).foregroundStyle(Color(white: 0.7))
                    }
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 12)
        }
    }

    // MARK: - Sections

    @ViewBuilder
    private var statsDetails: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) { showStatsDetails.toggle() }
        } label: {
            HStack {
                Text("Stats Details").foregroundStyle(.black)
                Spacer()
                Text("›").font(.system(size: 20)).foregroundStyle(Color(white: 0.7))
                    .rotationEffect(.degrees(showStatsDetails ? 90 : 0))
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        if showStatsDetails {
            let s = stats.stats(for: detailKind)
            divider
            row {
                Picker("Game", selection: $detailKind) {
                    ForEach(GameKind.allCases) { Text($0.shortTitle).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden()
            }
            divider
            row { valueRow("Win Percentage", String(format: "%.2f%%", s.winPercentage)) }
            ForEach(GameStats.fields.filter { $0.key != "todayStamp" }, id: \.key) { f in
                divider
                row { valueRow(f.label, "\(s[keyPath: f.path])") }
            }
            divider
            row { link("Reset \(detailKind.shortTitle) Stats", destructive: true) { confirmReset = true } }
        }
    }

    @ViewBuilder
    private var unfinishedRows: some View {
        let list = stats.unfinished(for: game.kind)
        let shown = showAllUnfinished ? list : Array(list.prefix(8))
        if list.isEmpty {
            row { Text("No unfinished \(game.kind.shortTitle) games.").foregroundStyle(Look.secondary) }
        }
        ForEach(Array(shown.enumerated()), id: \.element) { i, number in
            if i > 0 { divider }
            let inProgress = number == game.board.gameNumber && !game.board.finished
            row {
                HStack {
                    link("Game #\(game.kind.numberPrefix)\(number)") {
                        if !inProgress { game.newGame(number: number) }
                        close()
                    }
                    Spacer()
                    if inProgress {
                        Text("In progress").foregroundStyle(Look.secondary)
                    } else {
                        Button { stats.removeUnfinished(kind: game.kind, number: number) } label: {
                            Text("✕").foregroundStyle(Look.secondary)
                        }
                        .buttonStyle(.borderless)
                        .help("Remove from the list")
                    }
                }
            }
        }
        if list.count > 8 {
            divider
            row { link(showAllUnfinished ? "Show Fewer" : "Show All (\(list.count))") { showAllUnfinished.toggle() } }
        }
        if !list.isEmpty {
            divider
            row { link("Clear All", destructive: true) { stats.clearUnfinished(kind: game.kind) } }
        }
    }

    private var wallpaperTiles: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(BuiltinWallpaper.all) { w in
                let on = settings.wallpaperMode == .builtin && settings.builtinWallpaper == w.id
                Button { wallpaper.useBuiltin(w.id) } label: {
                    VStack(spacing: 4) {
                        Image(w.id).resizable().scaledToFill()
                            .accessibilityHidden(true)
                            .frame(width: 64, height: 64)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(on ? Look.blue : Color.clear, lineWidth: 3))
                        Text(w.title).font(.system(size: 11)).foregroundStyle(.black)
                            .lineLimit(2).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private var sourceText: String {
        switch settings.wallpaperMode {
        case .builtin: return "Using a built-in background."
        case .photo: return "Using a photo you chose."
        case .album: return "Using album: \(settings.albumTitle)"
        case .folder: return "Using folder: \(settings.folderTitle)"
        }
    }

    private var volumeRow: some View {
        HStack(spacing: 10) {
            Button {
                if settings.volume > 0.005 {
                    volumeBeforeMute = settings.volume
                    settings.volume = 0
                } else {
                    settings.volume = max(volumeBeforeMute, 0.2)
                    SoundManager.shared.play(.tick)
                }
            } label: {
                Image(systemName: settings.volume < 0.005 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .frame(width: 24)
                    .foregroundStyle(Look.blue)
            }
            .buttonStyle(.borderless)
            .help(settings.volume < 0.005 ? "Unmute" : "Mute")
            Slider(value: $settings.volume, in: 0...1, onEditingChanged: { editing in
                if !editing { SoundManager.shared.play(.foundation) }
            })
            Text(settings.volume < 0.005 ? "Muted" : "\(Int((settings.volume * 100).rounded()))%")
                .foregroundStyle(Look.secondary)
                .monospacedDigit()
                .frame(width: 50, alignment: .trailing)
        }
    }

    private static let samples = [
        Card(id: 0, suit: .spades, rank: 1, faceUp: true),
        Card(id: 1, suit: .hearts, rank: 12, faceUp: true),
        Card(id: 2, suit: .diamonds, rank: 10, faceUp: true),
        Card(id: 3, suit: .clubs, rank: 7, faceUp: true),
    ]

    private var cardSamples: some View {
        HStack(spacing: 6) {
            ForEach(Self.samples, id: \.rank) { card in
                Image(card.imageName(style: settings.cardStyle)).resizable().interpolation(.high).frame(width: 54, height: 75)
            }
            Image(settings.cardBack.imageName).resizable().interpolation(.high).frame(width: 54, height: 75)
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    private var about: some View {
        VStack(spacing: 6) {
            Image("logo_solitaire").resizable().frame(width: 80, height: 80).accessibilityHidden(true)
            Text("AcidSolitaire Collection").font(.system(size: 15, weight: .semibold))
            Text(versionText).foregroundStyle(Look.secondary)
            Link("Privacy Policy", destination: URL(string: "https://sites.google.com/rob-squared.com/acidsolitaire/home")!)
                .foregroundStyle(Look.blue)
            Text(legalText)
                .font(.system(size: 11))
                .foregroundStyle(Look.secondary)
                .multilineTextAlignment(.center)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }

    private var versionText: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        return "Version \(v)"
    }

    private var legalText: String {
        guard let url = Bundle.main.url(forResource: "legal", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return text
    }

    private func play(_ number: Int?) {
        if pickKind != game.kind { game.switchTo(pickKind) }
        game.newGame(number: number)
        close()
    }

    // MARK: - Building blocks (mirrored in SettingsPanel.cs)

    private func sectionHeader(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Look.secondary)
            .padding(.leading, 14)
            .padding(.top, 22)
            .padding(.bottom, 6)
    }

    private func group<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func row<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
    }

    private var divider: some View {
        Rectangle().fill(Look.separator).frame(height: 1).padding(.leading, 14)
    }

    private func footnote(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(Look.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14)
            .padding(.top, 6)
    }

    private func link(_ title: String, destructive: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).foregroundStyle(destructive ? Look.red : Look.blue) }
            .buttonStyle(.borderless)
    }

    private func labeled<Content: View>(_ label: String, @ViewBuilder _ control: () -> Content) -> some View {
        HStack {
            Text(label)
            Spacer()
            control()
        }
    }

    private func valueRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value).foregroundStyle(Look.secondary).monospacedDigit()
        }
    }

    private func switchRow(_ label: String, isOn: Binding<Bool>) -> some View {
        Toggle(label, isOn: isOn)
            .toggleStyle(.switch)
            .tint(Color(red: 0.204, green: 0.78, blue: 0.349))   // #34C759
    }

    private func segmented<T: Hashable>(_ options: [(T, String)], _ selection: Binding<T>, width: CGFloat?) -> some View {
        Picker("", selection: selection) {
            ForEach(options.indices, id: \.self) { i in Text(options[i].1).tag(options[i].0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(width: width)
    }
}

/// The "How to Play" text (help.json) without its own scroll view, so the Mac settings panel can show it.
struct HelpContent: View {
    private struct Block: Decodable { let h: String?; let p: String?; let li: String?; let game: String? }
    private let blocks: [Block] = {
        guard let url = Bundle.main.url(forResource: "help", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([Block].self, from: data) else { return [] }
        return list
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { i, b in
                if let h = b.h {
                    HStack(spacing: 12) {
                        if let g = b.game { Image("logo_\(g)").resizable().frame(width: 44, height: 44).accessibilityHidden(true) }
                        Text(h).font(.system(size: 16, weight: .semibold)).accessibilityAddTraits(.isHeader)
                    }
                    .padding(.top, i == 0 ? 4 : 18)
                } else if let p = b.p {
                    Text(p).fixedSize(horizontal: false, vertical: true)
                } else if let li = b.li {
                    HStack(alignment: .top, spacing: 8) {
                        Text("•")
                        Text(li).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.leading, 4)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}
