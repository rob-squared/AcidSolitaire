import Foundation

struct GameStats: Codable, Equatable {
    var played = 0
    var won = 0
    var currentWinStreak = 0
    var bestWinStreak = 0
    var currentLoseStreak = 0
    var worstLoseStreak = 0
    var secondsPlayed = 0
    var lastGameSeconds = 0
    var fastestGameSeconds = 0
    var totalMoves = 0
    var hintsUsed = 0
    var todayPlayed = 0
    var todayWon = 0
    var secondsToday = 0
    var todayStamp = 0

    var winPercentage: Double { played == 0 ? 0 : Double(won) / Double(played) * 100 }

    /// Field list shared by the Stats Details screen and the XML backup.
    struct Field {
        let key: String
        let label: String
        let path: WritableKeyPath<GameStats, Int>
        init(_ key: String, _ label: String, _ path: WritableKeyPath<GameStats, Int>) {
            self.key = key
            self.label = label
            self.path = path
        }
    }

    static let fields: [Field] = [
        Field("played", "Games Played", \.played),
        Field("won", "Games Won", \.won),
        Field("currentWinStreak", "Current Win Streak", \.currentWinStreak),
        Field("bestWinStreak", "Best Win Streak", \.bestWinStreak),
        Field("currentLoseStreak", "Current Lose Streak", \.currentLoseStreak),
        Field("worstLoseStreak", "Worst Lose Streak", \.worstLoseStreak),
        Field("secondsPlayed", "Seconds Played", \.secondsPlayed),
        Field("lastGameSeconds", "Last Game Seconds", \.lastGameSeconds),
        Field("fastestGameSeconds", "Fastest Game Seconds", \.fastestGameSeconds),
        Field("totalMoves", "Total Moves", \.totalMoves),
        Field("hintsUsed", "Hints Used", \.hintsUsed),
        Field("todayPlayed", "Today Played", \.todayPlayed),
        Field("todayWon", "Today Won", \.todayWon),
        Field("secondsToday", "Seconds Today", \.secondsToday),
        Field("todayStamp", "Today Stamp", \.todayStamp),
    ]
}

final class StatsStore: ObservableObject {
    static let shared = StatsStore()

    @Published private(set) var stats: [String: GameStats] = [:]
    /// Game numbers started but not won, most recent first.
    @Published private(set) var unfinished: [String: [Int]] = [:]

    private let statsKey = "stats.v1"
    private let unfinishedKey = "unfinished.v1"

    private init() {
        let d = UserDefaults.standard
        if let data = d.data(forKey: statsKey),
           let s = try? JSONDecoder().decode([String: GameStats].self, from: data) { stats = s }
        if let data = d.data(forKey: unfinishedKey),
           let u = try? JSONDecoder().decode([String: [Int]].self, from: data) { unfinished = u }
    }

    func stats(for kind: GameKind) -> GameStats {
        var s = stats[kind.rawValue] ?? GameStats()
        rollToday(&s)
        return s
    }

    func unfinished(for kind: GameKind) -> [Int] { unfinished[kind.rawValue] ?? [] }

    private static var todayStamp: Int {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return (c.year ?? 0) * 10000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }

    private func rollToday(_ s: inout GameStats) {
        let today = Self.todayStamp
        if s.todayStamp != today {
            s.todayStamp = today
            s.todayPlayed = 0
            s.todayWon = 0
            s.secondsToday = 0
        }
    }

    private func update(_ kind: GameKind, _ change: (inout GameStats) -> Void) {
        var s = stats(for: kind)
        change(&s)
        stats[kind.rawValue] = s
        persist()
    }

    func recordStart(kind: GameKind, number: Int) {
        update(kind) { s in
            s.played += 1
            s.todayPlayed += 1
        }
        var list = unfinished(for: kind).filter { $0 != number }
        list.insert(number, at: 0)
        unfinished[kind.rawValue] = Array(list.prefix(200))
        persist()
    }

    func recordWin(kind: GameKind, number: Int, seconds: Int, moves: Int, hints: Int) {
        update(kind) { s in
            s.won += 1
            s.todayWon += 1
            s.currentWinStreak += 1
            s.bestWinStreak = max(s.bestWinStreak, s.currentWinStreak)
            s.currentLoseStreak = 0
            s.secondsPlayed += seconds
            s.secondsToday += seconds
            s.lastGameSeconds = seconds
            if s.fastestGameSeconds == 0 || seconds < s.fastestGameSeconds { s.fastestGameSeconds = seconds }
            s.totalMoves += moves
            s.hintsUsed += hints
        }
        removeUnfinished(kind: kind, number: number)
    }

    func recordLoss(kind: GameKind, seconds: Int, moves: Int, hints: Int) {
        update(kind) { s in
            s.currentWinStreak = 0
            s.currentLoseStreak += 1
            s.worstLoseStreak = max(s.worstLoseStreak, s.currentLoseStreak)
            s.secondsPlayed += seconds
            s.secondsToday += seconds
            s.lastGameSeconds = seconds
            s.totalMoves += moves
            s.hintsUsed += hints
        }
    }

    func removeUnfinished(kind: GameKind, number: Int) {
        unfinished[kind.rawValue] = unfinished(for: kind).filter { $0 != number }
        persist()
    }

    func clearUnfinished(kind: GameKind) {
        unfinished[kind.rawValue] = []
        persist()
    }

    func reset(kind: GameKind) {
        stats[kind.rawValue] = GameStats()
        persist()
    }

    private func persist() {
        let d = UserDefaults.standard
        d.set(try? JSONEncoder().encode(stats), forKey: statsKey)
        d.set(try? JSONEncoder().encode(unfinished), forKey: unfinishedKey)
    }

    // MARK: - Backup support

    func replaceAll(stats newStats: [String: GameStats], unfinished newUnfinished: [String: [Int]]) {
        stats = newStats
        unfinished = newUnfinished
        persist()
    }
}
