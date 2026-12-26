using System.Globalization;
using AcidSolitaire.Data;
using AcidSolitaire.Model;

namespace AcidSolitaire.Game;

public enum MovesStatus { Normal, OneLeft, None }

/// <summary>Owns the current deal and turns player actions into board changes, sounds, stats and saves.</summary>
public sealed class GameController
{
    public AppSettings Settings { get; }
    public StatsStore Stats { get; }
    public SoundManager Sound { get; }
    public WallpaperManager Wallpaper { get; }

    public Board Board { get; private set; }
    /// <summary>The card the hint outlines (the first card of the run to move); null with a target means "deal from the deck".</summary>
    public int? HintCardId { get; private set; }
    /// <summary>Bumps on every new hint so the star animation restarts.</summary>
    public int HintSeq { get; private set; }
    public PileRef? HintTarget { get; private set; }
    public HashSet<int> FoundCardIds { get; private set; } = new();
    public bool ShowWin { get; private set; }
    public MovesStatus MovesStatus { get; private set; } = MovesStatus.Normal;

    private readonly List<Board> _undo = new();
    private readonly List<Board> _redo = new();
    public bool CanUndo => _undo.Count > 0;
    public bool CanRedo => _redo.Count > 0;
    public GameKind Kind => Board.Kind;

    /// <summary>Raised whenever anything visible changes.</summary>
    public event Action? Changed;

    private CancellationTokenSource? _autoCts;
    private CancellationTokenSource? _findCts;
    private DateTime? _resumeAt = DateTime.UtcNow;

    public GameController()
    {
        Settings = new AppSettings();
        Stats = new StatsStore();
        Sound = new SoundManager(() => Settings.Volume);
        Wallpaper = new WallpaperManager(Settings);
        Board = Load(Settings.LastKind) ?? Fresh(Settings.LastKind, null);
        ShowWin = Board.Finished;
        UpdateMovesStatus(false);
    }

    private void Notify() => Changed?.Invoke();

    // ------------------------------------------------------------ lifecycle

    private Board Fresh(GameKind kind, int? number) =>
        Board.Deal(kind, number ?? Random.Shared.Next(1, 1_000_000), Settings.DrawCount, Settings.SpiderSuits);

    public void SwitchTo(GameKind kind)
    {
        if (kind == Board.Kind) return;
        FlushTime();
        Save();
        Settings.LastKind = kind;
        CancelTasks();
        Board = Load(kind) ?? Fresh(kind, null);
        _undo.Clear();
        _redo.Clear();
        ShowWin = Board.Finished;
        UpdateMovesStatus(false);
        Notify();
    }

    public void NewGame(int? number = null)
    {
        AbandonIfNeeded();
        CancelTasks();
        Board = Fresh(Board.Kind, number);
        ShowWin = false;
        _undo.Clear();
        _redo.Clear();
        _resumeAt = DateTime.UtcNow;
        Sound.Play(SoundEffect.NewGame);
        UpdateMovesStatus(false);
        Save();
        Notify();
    }

    /// <summary>Replays the same deal from the start without counting a loss.</summary>
    public void Restart()
    {
        FlushTime();
        CancelTasks();
        var b = Board.Deal(Board.Kind, Board.GameNumber, Board.DrawCount, Board.SpiderSuits);
        b.Started = Board.Started && !Board.Finished;
        b.Elapsed = Board.Finished ? 0 : Board.Elapsed;
        b.HintsUsed = Board.Finished ? 0 : Board.HintsUsed;
        Board = b;
        ShowWin = false;
        _undo.Clear();
        _redo.Clear();
        Sound.Play(SoundEffect.NewGame);
        UpdateMovesStatus(false);
        Save();
        Notify();
    }

    private void AbandonIfNeeded()
    {
        if (!Board.Started || Board.Finished) return;
        FlushTime();
        Stats.RecordLoss(Board.Kind, (int)Board.Elapsed, Board.MoveCount, Board.HintsUsed);
    }

    /// <summary>New Game and Restart ask first while a game is underway and hasn't been lost (or won).</summary>
    public bool NeedsConfirmation => Board.Started && !Board.Finished && !Board.IsWon && MovesStatus != MovesStatus.None;

    // ------------------------------------------------------------ player actions

    public void TapStock()
    {
        var b = Board.Copy();
        switch (b.TapStock())
        {
            case Board.StockResult.Blocked: Sound.Play(SoundEffect.Tick); break;
            case Board.StockResult.Recycled: Commit(b, SoundEffect.Recycle); break;
            case Board.StockResult.Dealt: Commit(b, SoundEffect.Draw); break;
        }
    }

    public void TapCard(int id)
    {
        var loc = Board.Location(id);
        if (loc == null) return;
        var (pile, index) = loc.Value;
        if (pile == PileRef.Stock) { TapStock(); return; }
        if (pile.IsFoundation || !Settings.TapToMove) return;
        Sound.Play(SoundEffect.Tick);                                   // the touch
        if (Board.SmartMove(pile, index) is not Move m) return;
        var b = Board.Copy();
        b.Apply(m);
        Commit(b, null);
        MoveSounds(m.To.IsFoundation, 80);
    }

    /// <summary>IDs of the cards lifted by grabbing <paramref name="id"/>, or null if it can't be dragged.</summary>
    public List<int>? DraggableRun(int id)
    {
        if (Board.Finished) return null;
        var loc = Board.Location(id);
        if (loc == null) return null;
        var (pile, index) = loc.Value;
        return Board.MovableRun(pile, index)?.Select(c => c.Id).ToList();
    }

    /// <summary>Tries each candidate pile, best guess first. Returns true if the cards moved.</summary>
    public bool Drop(int cardId, IEnumerable<PileRef> candidates)
    {
        var loc = Board.Location(cardId);
        if (loc == null) return false;
        var (pile, index) = loc.Value;
        foreach (var dest in candidates)
        {
            var m = new Move(pile, index, dest);
            if (!Board.CanApply(m)) continue;
            var b = Board.Copy();
            b.Apply(m);
            Commit(b, null);
            MoveSounds(dest.IsFoundation, 0);
            return true;
        }
        return false;
    }

    public void PlayPickup() => Sound.Play(SoundEffect.Tick);

    public void Undo()
    {
        if (_undo.Count == 0) return;
        CancelTasks();
        FlushTime();
        var prev = _undo[^1];
        _undo.RemoveAt(_undo.Count - 1);
        _redo.Add(Board);
        Board = CarryOver(prev);
        UpdateMovesStatus(false);
        Save();
        Notify();
    }

    public void Redo()
    {
        if (_redo.Count == 0) return;
        CancelTasks();
        FlushTime();
        var next = _redo[^1];
        _redo.RemoveAt(_redo.Count - 1);
        _undo.Add(Board);
        Board = CarryOver(next);
        UpdateMovesStatus(true);
        Save();
        Notify();
    }

    /// <summary>Time, hints and the "started" flag aren't rolled back by undo/redo.</summary>
    private Board CarryOver(Board target)
    {
        var t = target.Copy();
        t.Elapsed = Board.Elapsed;
        t.HintsUsed = Board.HintsUsed;
        t.Started = Board.Started;
        return t;
    }

    public void Hint()
    {
        if (Board.Finished) return;
        ClearHint();
        Board.HintsUsed++;
        if (Board.BestHint() is Move m)
        {
            HintCardId = Board.Pile(m.From)[m.Index].Id;
            HintTarget = m.To;
        }
        else if ((Board.Kind == GameKind.Solitaire && (Board.Stock.Count > 0 || Board.Waste.Count > 0)) ||
                 (Board.Kind == GameKind.Spider && Board.Stock.Count > 0))
        {
            HintTarget = PileRef.Stock;
        }
        else
        {
            return;
        }
        // Like the original: the hint stays up until the next move (or undo, new game…), with its own sound.
        HintSeq++;
        Sound.Play(SoundEffect.Hint);
        Notify();
    }

    public async void Find(int rank, Suit suit)
    {
        _findCts?.Cancel();
        FoundCardIds = Board.AllCards.Where(c => c.Rank == rank && c.Suit == suit).Select(c => c.Id).ToHashSet();
        Notify();
        var cts = _findCts = new CancellationTokenSource();
        try { await Task.Delay(2500, cts.Token); } catch (TaskCanceledException) { return; }
        FoundCardIds = new HashSet<int>();
        Notify();
    }

    // ------------------------------------------------------------ commit + automatic moves

    /// <summary>The low plink as the card lifts, then the echoing plink as it lands (brighter on a foundation).</summary>
    private void MoveSounds(bool toFoundation, int liftDelayMs)
    {
        if (liftDelayMs > 0) Sound.PlayAfter(SoundEffect.Draw, liftDelayMs); else Sound.Play(SoundEffect.Draw);
        Sound.PlayAfter(toFoundation ? SoundEffect.Foundation : SoundEffect.Land, liftDelayMs + 130);
    }

    private void Commit(Board newBoard, SoundEffect? effect)
    {
        CancelTasks();
        var before = Board;
        _undo.Add(before);
        if (_undo.Count > 1000) _undo.RemoveAt(0);
        _redo.Clear();
        Board = newBoard;
        FlushTime();
        if (!before.Started && Board.Started) Stats.RecordStart(Board.Kind, Board.GameNumber);
        if (effect is SoundEffect e) Sound.Play(e);
        Notify();
        RunAutoMoves();
        Save();
    }

    private async void RunAutoMoves()
    {
        var cts = _autoCts = new CancellationTokenSource();
        try
        {
            int flips = 0;   // deck turns since the last card went up (a safety stop; finishing always succeeds)
            while (Settings.AutoMoveToFoundation)
            {
                if (Board.NextAutoMove() is Move m)
                {
                    await Task.Delay(120, cts.Token);
                    var b = Board.Copy();
                    if (!b.Apply(m)) break;
                    Board = b;
                    Sound.Play(SoundEffect.Foundation);
                    flips = 0;
                    Notify();
                }
                else if (Board.WantsAutoFlip && flips < 2 * (Board.Stock.Count + Board.Waste.Count) + 2)
                {
                    // AUTO-FINISH WITH DECK (Dec 2026): nothing can go up right now, so turn the next deck card over.
                    await Task.Delay(90, cts.Token);
                    var b = Board.Copy();
                    if (!b.AutoFlip()) break;
                    Board = b;
                    Sound.Play(SoundEffect.Draw);
                    flips++;
                    Notify();
                }
                else break;
            }
        }
        catch (TaskCanceledException)
        {
            return;
        }
        if (cts.IsCancellationRequested) return;
        CheckWin();
        UpdateMovesStatus(true);
        Save();
        Notify();
    }

    /// <summary>Wait until the win screen has faded in and covers the game, so the new background is never seen early.</summary>
    private async void RandomizeWallpaperAfterWin()
    {
        await Task.Delay(1000);
        Wallpaper.RandomizeForWin();
    }

    private void CheckWin()
    {
        if (!Board.IsWon || Board.Finished) return;
        FlushTime();
        Board.Finished = true;
        Stats.RecordWin(Board.Kind, Board.GameNumber, (int)Board.Elapsed, Board.MoveCount, Board.HintsUsed);
        _undo.Clear();
        _redo.Clear();
        Sound.Play(SoundEffect.Win);
        ShowWin = true;
        RandomizeWallpaperAfterWin();
        Save();
    }

    private void UpdateMovesStatus(bool playSound)
    {
        var status = Board.Finished || Board.IsWon
            ? MovesStatus.Normal
            : Board.UsefulMoveCount() switch
            {
                0 => MovesStatus.None,
                1 => MovesStatus.OneLeft,
                _ => MovesStatus.Normal,
            };
        if (status == MovesStatus) return;
        if (status == MovesStatus.None && playSound) Sound.Play(SoundEffect.Lose, 0.7);
        MovesStatus = status;
    }

    private void CancelTasks()
    {
        _autoCts?.Cancel();
        _autoCts = null;
        ClearHint();
    }

    private void ClearHint()
    {
        HintCardId = null;
        HintTarget = null;
    }

    // ------------------------------------------------------------ time + persistence

    private void FlushTime()
    {
        var now = DateTime.UtcNow;
        if (_resumeAt is not DateTime r || Board.Finished) { _resumeAt ??= now; return; }
        // Ignore long idle gaps so leaving the game open doesn't inflate the clock.
        Board.Elapsed += Math.Min((now - r).TotalSeconds, 120);
        _resumeAt = now;
    }

    public void Pause()
    {
        FlushTime();
        _resumeAt = null;
        Save();
    }

    public void Resume() => _resumeAt = DateTime.UtcNow;

    private static string BoardFile(GameKind k) => $"board.{k.Raw()}.json";

    public void Save()
    {
        try { File.WriteAllText(Storage.PathFor(BoardFile(Board.Kind)), BoardJson.Encode(Board)); }
        catch { /* best effort */ }
    }

    private static Board? Load(GameKind kind)
    {
        try
        {
            var path = Storage.PathFor(BoardFile(kind));
            if (!File.Exists(path)) return null;
            var b = BoardJson.Decode(File.ReadAllText(path));
            return b != null && b.Kind == kind ? b : null;
        }
        catch { return null; }
    }

    // ------------------------------------------------------------ backup

    public string MakeBackup()
    {
        Save();
        var saved = new Dictionary<GameKind, string>();
        foreach (var k in GameKindInfo.All)
        {
            var path = Storage.PathFor(BoardFile(k));
            if (File.Exists(path)) saved[k] = File.ReadAllText(path);
        }
        return BackupXml.Make(Settings, Stats, saved);
    }

    /// <summary>Throws <see cref="BackupXml.RestoreException"/> if the file isn't a valid backup.</summary>
    public void RestoreBackup(string xml)
    {
        var r = BackupXml.Parse(xml);
        Settings.ImportValues(r.Settings);
        Stats.ReplaceAll(r.Stats, r.Unfinished);
        foreach (var (k, json) in r.Boards) File.WriteAllText(Storage.PathFor(BoardFile(k)), json);
        CancelTasks();
        Board = Load(Settings.LastKind) ?? Fresh(Settings.LastKind, null);
        _undo.Clear();
        _redo.Clear();
        ShowWin = Board.Finished;
        _resumeAt = DateTime.UtcNow;
        UpdateMovesStatus(false);
        // Folder paths from another computer or phone won't exist here; fall back to built-in backgrounds.
        if (Settings.WallpaperMode == WallpaperMode.Folder && !Directory.Exists(Settings.FolderPath))
            Settings.WallpaperMode = WallpaperMode.Builtin;
        Wallpaper.Shuffle();
        Notify();
    }

    // ------------------------------------------------------------ overlay text

    public List<string> WinLines()
    {
        var s = Stats.Stats(Board.Kind);
        return new List<string>
        {
            "You Win!",
            Board.Kind.Title(),
            $"Total Won/Played: {s.Won}/{s.Played}",
            string.Format(CultureInfo.InvariantCulture, "Win Percentage: {0:0.00}%", s.WinPercentage),
            $"Today Won/Played: {s["todayWon"]}/{s["todayPlayed"]}",
            $"Current Win Streak: {s["currentWinStreak"]}",
            $"Best Win Streak: {s["bestWinStreak"]}",
            $"Worst Lose Streak: {s["worstLoseStreak"]}",
            $"Minutes Today: {s["secondsToday"] / 60}",
            $"Minutes Played: {s["secondsPlayed"] / 60}",
            $"Last Game Seconds: {s["lastGameSeconds"]}",
            $"Fastest Game Seconds: {s["fastestGameSeconds"]}",
            $"Last Game Total Moves: {Board.MoveCount}",
            $"This Game Hints Used: {Board.HintsUsed}",
            $"Current Game #: {Board.Kind.NumberPrefix()}{Board.GameNumber}",
        };
    }

    public List<string> NoMovesLines()
    {
        var s = Stats.Stats(Board.Kind);
        return new List<string>
        {
            "No Moves Left", Board.Kind.Title(),
            "You Lose", $"Total Won/Played: {s.Won}/{s.Played}",
            string.Format(CultureInfo.InvariantCulture, "Win Percentage: {0:0.00}%", s.WinPercentage), "Undo or Start a New Game",
        };
    }
}
