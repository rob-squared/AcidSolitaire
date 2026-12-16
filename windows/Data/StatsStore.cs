using System.Text.Json;
using AcidSolitaire.Model;

namespace AcidSolitaire.Data;

/// <summary>Per-game stats as key → number, using the same keys as the iPhone/Android backup format.</summary>
public sealed class GameStats
{
    public Dictionary<string, int> Values { get; }

    public GameStats(Dictionary<string, int>? values = null) { Values = values ?? new(); }

    public int this[string key]
    {
        get => Values.TryGetValue(key, out var v) ? v : 0;
        set => Values[key] = value;
    }

    public int Played => this["played"];
    public int Won => this["won"];
    public double WinPercentage => Played == 0 ? 0 : (double)Won / Played * 100;

    public static readonly (string Key, string Label)[] Fields =
    {
        ("played", "Games Played"),
        ("won", "Games Won"),
        ("currentWinStreak", "Current Win Streak"),
        ("bestWinStreak", "Best Win Streak"),
        ("currentLoseStreak", "Current Lose Streak"),
        ("worstLoseStreak", "Worst Lose Streak"),
        ("secondsPlayed", "Seconds Played"),
        ("lastGameSeconds", "Last Game Seconds"),
        ("fastestGameSeconds", "Fastest Game Seconds"),
        ("totalMoves", "Total Moves"),
        ("hintsUsed", "Hints Used"),
        ("todayPlayed", "Today Played"),
        ("todayWon", "Today Won"),
        ("secondsToday", "Seconds Today"),
        ("todayStamp", "Today Stamp"),
    };
}

public sealed class StatsStore
{
    private const string FileName = "stats.json";

    private sealed class Persisted
    {
        public Dictionary<string, Dictionary<string, int>> Stats { get; set; } = new();
        public Dictionary<string, List<int>> Unfinished { get; set; } = new();
    }

    private Persisted _data = new();

    public event Action? Changed;

    public StatsStore()
    {
        try
        {
            var path = Storage.PathFor(FileName);
            if (File.Exists(path)) _data = JsonSerializer.Deserialize<Persisted>(File.ReadAllText(path)) ?? new();
        }
        catch { _data = new(); }
    }

    private static int TodayStamp
    {
        get
        {
            var d = DateTime.Now;
            return d.Year * 10000 + d.Month * 100 + d.Day;
        }
    }

    public GameStats Stats(GameKind kind)
    {
        var values = _data.Stats.TryGetValue(kind.Raw(), out var v) ? new Dictionary<string, int>(v) : new();
        var s = new GameStats(values);
        if (s["todayStamp"] != TodayStamp)
        {
            s["todayStamp"] = TodayStamp;
            s["todayPlayed"] = 0;
            s["todayWon"] = 0;
            s["secondsToday"] = 0;
        }
        return s;
    }

    public List<int> Unfinished(GameKind kind) =>
        _data.Unfinished.TryGetValue(kind.Raw(), out var l) ? new List<int>(l) : new List<int>();

    private void Update(GameKind kind, Action<GameStats> change)
    {
        var s = Stats(kind);
        change(s);
        _data.Stats[kind.Raw()] = s.Values;
        Persist();
    }

    private static void Add(GameStats s, string key, int n) => s[key] = s[key] + n;

    public void RecordStart(GameKind kind, int number)
    {
        Update(kind, s => { Add(s, "played", 1); Add(s, "todayPlayed", 1); });
        var list = Unfinished(kind).Where(n => n != number).ToList();
        list.Insert(0, number);
        _data.Unfinished[kind.Raw()] = list.Take(200).ToList();
        Persist();
    }

    public void RecordWin(GameKind kind, int number, int seconds, int moves, int hints)
    {
        Update(kind, s =>
        {
            Add(s, "won", 1);
            Add(s, "todayWon", 1);
            Add(s, "currentWinStreak", 1);
            s["bestWinStreak"] = Math.Max(s["bestWinStreak"], s["currentWinStreak"]);
            s["currentLoseStreak"] = 0;
            Add(s, "secondsPlayed", seconds);
            Add(s, "secondsToday", seconds);
            s["lastGameSeconds"] = seconds;
            if (s["fastestGameSeconds"] == 0 || seconds < s["fastestGameSeconds"]) s["fastestGameSeconds"] = seconds;
            Add(s, "totalMoves", moves);
            Add(s, "hintsUsed", hints);
        });
        RemoveUnfinished(kind, number);
    }

    public void RecordLoss(GameKind kind, int seconds, int moves, int hints)
    {
        Update(kind, s =>
        {
            s["currentWinStreak"] = 0;
            Add(s, "currentLoseStreak", 1);
            s["worstLoseStreak"] = Math.Max(s["worstLoseStreak"], s["currentLoseStreak"]);
            Add(s, "secondsPlayed", seconds);
            Add(s, "secondsToday", seconds);
            s["lastGameSeconds"] = seconds;
            Add(s, "totalMoves", moves);
            Add(s, "hintsUsed", hints);
        });
    }

    public void RemoveUnfinished(GameKind kind, int number)
    {
        _data.Unfinished[kind.Raw()] = Unfinished(kind).Where(n => n != number).ToList();
        Persist();
    }

    public void ClearUnfinished(GameKind kind)
    {
        _data.Unfinished[kind.Raw()] = new List<int>();
        Persist();
    }

    public void Reset(GameKind kind)
    {
        _data.Stats[kind.Raw()] = new Dictionary<string, int>();
        Persist();
    }

    public void ReplaceAll(Dictionary<string, Dictionary<string, int>> stats, Dictionary<string, List<int>> unfinished)
    {
        _data = new Persisted { Stats = stats, Unfinished = unfinished };
        Persist();
    }

    private void Persist()
    {
        try { File.WriteAllText(Storage.PathFor(FileName), JsonSerializer.Serialize(_data)); }
        catch { /* best effort */ }
        Changed?.Invoke();
    }
}
