import SwiftUI
import UniformTypeIdentifiers

/// The info-button sheet: stats, game selection, settings, backup and about.
struct SettingsView: View {
    @EnvironmentObject private var game: GameController
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var stats: StatsStore
    @Environment(\.dismiss) private var dismiss

    @State private var exportDoc: BackupDocument?
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var pendingRestore: Data?
    @State private var message: String?
    @State private var volumeBeforeMute = 0.8

    init() {}

    var body: some View {
        NavigationStack {
            List {
                Section("Stats") {
                    StatsCardView(kind: game.kind, gameLabel: "\(game.kind.numberPrefix)\(game.board.gameNumber)")
                        .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                        .listRowBackground(Color.clear)
                    NavigationLink("Stats Details") { StatsDetailView(initialKind: game.kind) }
                }

                Section("Games") {
                    NavigationLink {
                        SelectGameView(close: { dismiss() })
                    } label: {
                        subtitled("Select Game", "Select game style, or play a specific game number")
                    }
                    NavigationLink {
                        UnfinishedGamesView(close: { dismiss() })
                    } label: {
                        subtitled("Unfinished Games", "Replay lost games to boost win percentage")
                    }
                }

                Section("Settings") {
                    NavigationLink("Select Background Image") { BackgroundSettingsView() }
                    volumeRow
                    if Haptics.isAvailable {
                        Toggle("Haptic Feedback", isOn: $settings.haptics)
                    }
                    NavigationLink {
                        GeneralSettingsView()
                    } label: {
                        Label { Text("General") } icon: { Image("icon_general").resizable().frame(width: 28, height: 28) }
                    }
                }

                Section {
                    Button {
                        exportDoc = BackupDocument(data: BackupXML.makeBackup())
                        showExporter = true
                    } label: {
                        Label("Export Backup (XML)", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        showImporter = true
                    } label: {
                        Label("Restore from Backup…", systemImage: "square.and.arrow.down")
                    }
                } header: {
                    Text("Backup & Restore")
                } footer: {
                    Text("Saves your settings, stats, unfinished game list and games in progress to an XML file you can keep in Files, iCloud Drive or email to yourself.")
                }

                Section("Other Stuff") {
                    NavigationLink {
                        AboutView()
                    } label: {
                        Label { Text("About") } icon: { Image("icon_about").resizable().frame(width: 28, height: 28) }
                    }
                    NavigationLink {
                        HelpView()
                    } label: {
                        Label { Text("How to Play") } icon: { Image("icon_help").resizable().frame(width: 28, height: 28) }
                    }
                }
            }
            .navigationTitle(game.kind.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
            }
            .fileExporter(isPresented: $showExporter, document: exportDoc, contentType: .xml,
                          defaultFilename: BackupXML.suggestedFileName) { result in
                if case .failure(let error) = result { message = error.localizedDescription }
                else { message = "Backup saved." }
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.xml, .data]) { result in
                switch result {
                case .success(let url):
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    do { pendingRestore = try Data(contentsOf: url) }
                    catch { message = error.localizedDescription }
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
                    do {
                        try BackupXML.restore(from: data, controller: game)
                        message = "Backup restored."
                    } catch {
                        message = error.localizedDescription
                    }
                }
                Button("Cancel", role: .cancel) { pendingRestore = nil }
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    private var volumeRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Game Sound")
                Spacer()
                Text(settings.volume < 0.005 ? "Muted" : "\(Int((settings.volume * 100).rounded()))%")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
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
                    Image(systemName: settings.volume < 0.005 ? "speaker.slash.fill" : "speaker.fill")
                        .frame(width: 24)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(settings.volume < 0.005 ? "Unmute" : "Mute")

                Slider(value: $settings.volume, in: 0...1, onEditingChanged: { editing in
                    if !editing { SoundManager.shared.play(.foundation) }
                })
                .accessibilityLabel("Volume")

                Image(systemName: "speaker.wave.3.fill")
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private func subtitled(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(subtitle).font(.caption).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Stats

struct StatsCardView: View {
    @EnvironmentObject private var stats: StatsStore
    let kind: GameKind
    let gameLabel: String

    private let caps = EdgeInsets(top: 24, leading: 24, bottom: 24, trailing: 24)

    init(kind: GameKind, gameLabel: String) {
        self.kind = kind
        self.gameLabel = gameLabel
    }

    var body: some View {
        let s = stats.stats(for: kind)
        VStack(spacing: 6) {
            ZStack {
                Image("box_yellow").resizable(capInsets: caps)
                VStack(spacing: 0) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading) { Text("Won"); Text("\(s.won)") }
                        Spacer()
                        VStack(alignment: .trailing) { Text("Played"); Text("\(s.played)") }
                    }
                    .font(.system(size: 22))
                    Text("Win Percentage").font(.system(size: 22))
                    Text("\(Int(s.winPercentage.rounded(.down)))%")
                        .font(.system(size: 64, weight: .medium))
                        .minimumScaleFactor(0.5)
                }
                .foregroundStyle(Color(white: 0.55))
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
            }
            .frame(height: 190)

            ZStack {
                Image("box_orange").resizable(capInsets: EdgeInsets(top: 14, leading: 18, bottom: 14, trailing: 18))
                HStack {
                    VStack(alignment: .leading, spacing: 0) { Text("Game #"); Text(gameLabel) }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 0) { Text("Win Streak"); Text("\(s.currentWinStreak)") }
                }
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
            }
            .frame(height: 56)
        }
        // Read as one sentence instead of separate numbers.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Won \(s.won) of \(s.played) games, \(Int(s.winPercentage.rounded(.down))) percent. Game number \(gameLabel). Current win streak \(s.currentWinStreak).")
    }
}

struct StatsDetailView: View {
    @EnvironmentObject private var stats: StatsStore
    @State private var initialKind: GameKind
    @State private var confirmReset = false

    init(initialKind: GameKind) {
        _initialKind = State(initialValue: initialKind)
    }

    var body: some View {
        let s = stats.stats(for: initialKind)
        List {
            Picker("Game", selection: $initialKind) {
                ForEach(GameKind.allCases) { Text($0.shortTitle).tag($0) }
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)

            Section {
                row("Win Percentage", String(format: "%.2f%%", s.winPercentage))
                ForEach(GameStats.fields.filter { $0.key != "todayStamp" }, id: \.key) { f in
                    row(f.label, "\(s[keyPath: f.path])")
                }
            }

            Section {
                Button("Reset \(initialKind.shortTitle) Stats", role: .destructive) { confirmReset = true }
            }
        }
        .navigationTitle("Stats Details")
        .confirmationDialog("Reset all \(initialKind.shortTitle) stats? This can't be undone.",
                            isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset", role: .destructive) { stats.reset(kind: initialKind) }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value).foregroundStyle(.secondary).monospacedDigit()
        }
    }
}

// MARK: - Games

struct SelectGameView: View {
    @EnvironmentObject private var game: GameController
    var close: () -> Void

    @State private var kind: GameKind = .solitaire
    @State private var numberText = ""

    init(close: @escaping () -> Void) {
        self.close = close
    }

    var body: some View {
        Form {
            Section("Game Style") {
                Picker("Game", selection: $kind) {
                    ForEach(GameKind.allCases) { Text($0.shortTitle).tag($0) }
                }
                .pickerStyle(.segmented)
                Button("Play a Random \(kind.shortTitle) Game") { play(nil) }
            }
            Section {
                TextField("Game number", text: $numberText)
                    .keyboardType(.numberPad)
                Button("Play Game #\(numberText.isEmpty ? "…" : numberText)") {
                    play(Int(numberText))
                }
                .disabled(Int(numberText) == nil)
            } header: {
                Text("Specific Game")
            } footer: {
                Text("The same number always deals the same cards, so you can replay a game or challenge a friend.")
            }
        }
        .navigationTitle("Select Game")
        .onAppear { kind = game.kind }
    }

    private func play(_ number: Int?) {
        if kind != game.kind { game.switchTo(kind) }
        game.newGame(number: number)
        close()
    }
}

struct UnfinishedGamesView: View {
    @EnvironmentObject private var game: GameController
    @EnvironmentObject private var stats: StatsStore
    var close: () -> Void

    init(close: @escaping () -> Void) {
        self.close = close
    }

    var body: some View {
        let list = stats.unfinished(for: game.kind)
        List {
            if list.isEmpty {
                Text("No unfinished \(game.kind.shortTitle) games.")
                    .foregroundStyle(.secondary)
            }
            ForEach(list, id: \.self) { number in
                Button {
                    if number == game.board.gameNumber && !game.board.finished {
                        close()
                    } else {
                        game.newGame(number: number)
                        close()
                    }
                } label: {
                    HStack {
                        Text("Game #\(game.kind.numberPrefix)\(number)")
                        Spacer()
                        if number == game.board.gameNumber && !game.board.finished {
                            Text("In progress").foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .onDelete { offsets in
                for i in offsets { stats.removeUnfinished(kind: game.kind, number: list[i]) }
            }
        }
        .navigationTitle("Unfinished Games")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Clear") { stats.clearUnfinished(kind: game.kind) }
                    .disabled(list.isEmpty)
            }
        }
    }
}

// MARK: - General

struct GeneralSettingsView: View {
    @EnvironmentObject private var settings: AppSettings

    private static let samples = [
        Card(id: 0, suit: .spades, rank: 1, faceUp: true),
        Card(id: 1, suit: .hearts, rank: 12, faceUp: true),
        Card(id: 2, suit: .diamonds, rank: 10, faceUp: true),
        Card(id: 3, suit: .clubs, rank: 7, faceUp: true),
    ]

    init() {}

    var body: some View {
        Form {
            Section {
                Picker("Solitaire Draw", selection: $settings.drawCount) {
                    Text("Draw 1").tag(1)
                    Text("Draw 3").tag(3)
                }
                Picker("Spider Suits", selection: $settings.spiderSuits) {
                    Text("1 Suit").tag(1)
                    Text("2 Suits").tag(2)
                    Text("4 Suits").tag(4)
                }
            } header: {
                Text("Rules")
            } footer: {
                Text("Rule changes apply to your next new game.")
            }

            Section("Cards") {
                Picker("Card Style", selection: $settings.cardStyle) {
                    ForEach(CardStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }
                .pickerStyle(.segmented)
                HStack(spacing: 6) {
                    ForEach(Self.samples, id: \.rank) { card in
                        Image(card.imageName(style: settings.cardStyle))
                            .resizable()
                            .interpolation(.high)
                            .frame(width: 54, height: 75)
                    }
                    Image(settings.cardBack.imageName).resizable().interpolation(.high).frame(width: 54, height: 75)
                }
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
                CardBackPicker(selection: $settings.cardBack)
            }

            Section {
                Toggle("Tap to Move", isOn: $settings.tapToMove)
                Toggle("Auto-Move to Foundation", isOn: $settings.autoMoveToFoundation)
            } header: {
                Text("Moving Cards")
            } footer: {
                Text("You can drag cards back off the foundation piles. A card you drag off stays where you put it and won't be auto-moved back.")
            }

            #if !targetEnvironment(macCatalyst)
            Section {
                Toggle("Status Bar", isOn: $settings.showStatusBar)
            } header: {
                Text("Display")
            } footer: {
                Text("Shows the time and battery along the top of the screen while you play.")
            }
            #endif
        }
        .navigationTitle("General")
    }
}

// MARK: - About

struct AboutView: View {
    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        return "Version \(v) (\(b))"
    }

    private var legal: String {
        guard let url = Bundle.main.url(forResource: "legal", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return text
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Image("logo_solitaire")
                    .resizable()
                    .frame(width: 110, height: 110)
                    .accessibilityHidden(true)
                    .padding(.top, 20)
                Text("AcidSolitaire Collection")
                    .font(.title2.weight(.semibold))
                Text(version)
                    .foregroundStyle(.secondary)
                Link("Privacy Policy", destination: URL(string: "https://sites.google.com/rob-squared.com/acidsolitaire/home")!)
                Text(legal)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .padding()
            }
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("About")
    }
}

/// Card Back: the five backs as small cards with their names; the chosen one has a blue ring.
struct CardBackPicker: View {
    @Binding var selection: CardBack

    init(selection: Binding<CardBack>) {
        _selection = selection
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Card Back")
            HStack(alignment: .top, spacing: 0) {
                ForEach(CardBack.allCases) { back in
                    let on = selection == back
                    Button { selection = back } label: {
                        VStack(spacing: 4) {
                            Image(back.imageName)
                                .resizable()
                                .interpolation(.high)
                                .frame(width: 44, height: 61)
                                .padding(3)
                                .overlay(RoundedRectangle(cornerRadius: 7).stroke(on ? Color.accentColor : .clear, lineWidth: 3))
                                .accessibilityHidden(true)
                            Text(back.title).font(.caption).foregroundStyle(.primary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .padding(.vertical, 4)
    }
}
