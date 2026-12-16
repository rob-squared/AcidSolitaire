namespace AcidSolitaire.Model;

/// <summary>
/// The complete state of one deal. Changes are made on a <see cref="Copy"/> so undo/redo is a stack
/// of boards. Rules match the iPhone and Android versions exactly.
/// </summary>
public sealed class Board
{
    public GameKind Kind { get; }
    public int GameNumber { get; }
    public int DrawCount { get; }
    public int SpiderSuits { get; }

    public List<Card> Stock { get; set; } = new();
    public List<Card> Waste { get; set; } = new();
    public List<List<Card>> Foundations { get; set; } = new();
    public List<List<Card>> Tableau { get; set; } = new();
    public List<Card?> Cells { get; set; } = new();

    public int MoveCount { get; set; }
    public int HintsUsed { get; set; }
    public double Elapsed { get; set; }
    public bool Started { get; set; }
    public bool Finished { get; set; }

    /// <summary>Cards the player dragged off a foundation; auto-move leaves these alone.</summary>
    public HashSet<int> NoAutoMove { get; set; } = new();

    private Board(GameKind kind, int gameNumber, int drawCount, int spiderSuits)
    {
        Kind = kind;
        GameNumber = gameNumber;
        DrawCount = drawCount;
        SpiderSuits = spiderSuits;
    }

    /// <summary>Empty board used when loading a saved game.</summary>
    public static Board Restore(GameKind kind, int gameNumber, int drawCount, int spiderSuits) =>
        new(kind, gameNumber, drawCount, spiderSuits);

    public static Board Deal(GameKind kind, int gameNumber, int drawCount = 1, int spiderSuits = 1)
    {
        var b = new Board(kind, gameNumber, drawCount, spiderSuits);
        ulong seed;
        unchecked { seed = (ulong)(long)gameNumber * 1_000_003UL + kind.SeedSalt(); }
        var rng = new SeededGenerator(seed);
        var deck = new List<Card>();
        int nextId = 0;

        if (kind == GameKind.Spider)
        {
            Suit[] suits = spiderSuits switch
            {
                4 => new[] { Suit.Clubs, Suit.Diamonds, Suit.Hearts, Suit.Spades },
                2 => new[] { Suit.Spades, Suit.Hearts },
                _ => new[] { Suit.Spades },
            };
            for (int d = 0; d < 8 / suits.Length; d++)
                foreach (var s in suits)
                    for (int r = 1; r <= 13; r++)
                        deck.Add(new Card(nextId++, s, r, false));
        }
        else
        {
            foreach (var s in SuitInfo.All)
                for (int r = 1; r <= 13; r++)
                    deck.Add(new Card(nextId++, s, r, false));
        }

        for (int i = deck.Count - 1; i > 0; i--)
        {
            int j = (int)(rng.Next() % (ulong)(i + 1));
            (deck[i], deck[j]) = (deck[j], deck[i]);
        }

        b.Foundations = Enumerable.Range(0, kind.FoundationCount()).Select(_ => new List<Card>()).ToList();
        b.Tableau = Enumerable.Range(0, kind.Columns()).Select(_ => new List<Card>()).ToList();

        switch (kind)
        {
            case GameKind.Solitaire:
                {
                    int idx = 0;
                    for (int col = 0; col < 7; col++)
                        for (int row = 0; row <= col; row++)
                            b.Tableau[col].Add(deck[idx++] with { FaceUp = row == col });
                    b.Stock = deck.Skip(idx).ToList();
                    break;
                }
            case GameKind.Freecell:
                b.Cells = new List<Card?> { null, null, null, null };
                for (int i = 0; i < deck.Count; i++) b.Tableau[i % 8].Add(deck[i] with { FaceUp = true });
                break;
            case GameKind.Spider:
                for (int i = 0; i < 54; i++) b.Tableau[i % 10].Add(deck[i]);
                b.Stock = deck.Skip(54).ToList();
                b.Normalize();
                break;
        }
        return b;
    }

    public Board Copy() => new(Kind, GameNumber, DrawCount, SpiderSuits)
    {
        Stock = new List<Card>(Stock),
        Waste = new List<Card>(Waste),
        Foundations = Foundations.Select(f => new List<Card>(f)).ToList(),
        Tableau = Tableau.Select(t => new List<Card>(t)).ToList(),
        Cells = new List<Card?>(Cells),
        MoveCount = MoveCount,
        HintsUsed = HintsUsed,
        Elapsed = Elapsed,
        Started = Started,
        Finished = Finished,
        NoAutoMove = new HashSet<int>(NoAutoMove),
    };

    // ------------------------------------------------------------ piles

    public IReadOnlyList<Card> Pile(PileRef p) => p.Kind switch
    {
        PileKind.Stock => Stock,
        PileKind.Waste => Waste,
        PileKind.Foundation => Foundations[p.Index],
        PileKind.Tableau => Tableau[p.Index],
        _ => Cells[p.Index] is Card c ? new List<Card> { c } : new List<Card>(),
    };

    private void SetPile(PileRef p, List<Card> cards)
    {
        switch (p.Kind)
        {
            case PileKind.Stock: Stock = cards; break;
            case PileKind.Waste: Waste = cards; break;
            case PileKind.Foundation: Foundations[p.Index] = cards; break;
            case PileKind.Tableau: Tableau[p.Index] = cards; break;
            case PileKind.Cell: Cells[p.Index] = cards.Count > 0 ? cards[0] : null; break;
        }
    }

    public IEnumerable<PileRef> AllPiles()
    {
        yield return PileRef.Stock;
        yield return PileRef.Waste;
        for (int i = 0; i < Foundations.Count; i++) yield return PileRef.Foundation(i);
        for (int i = 0; i < Tableau.Count; i++) yield return PileRef.Tableau(i);
        for (int i = 0; i < Cells.Count; i++) yield return PileRef.Cell(i);
    }

    public (PileRef Pile, int Index)? Location(int cardId)
    {
        foreach (var p in AllPiles())
        {
            var cards = Pile(p);
            for (int i = 0; i < cards.Count; i++)
                if (cards[i].Id == cardId) return (p, i);
        }
        return null;
    }

    public IEnumerable<Card> AllCards =>
        Stock.Concat(Waste).Concat(Foundations.SelectMany(f => f)).Concat(Tableau.SelectMany(t => t))
            .Concat(Cells.Where(c => c != null).Select(c => c!));

    // ------------------------------------------------------------ rules

    public bool IsValidSequence(IReadOnlyList<Card> run)
    {
        for (int i = 1; i < run.Count; i++)
        {
            var a = run[i - 1];
            var b = run[i];
            if (b.Rank != a.Rank - 1) return false;
            if (Kind == GameKind.Spider) { if (a.Suit != b.Suit) return false; }
            else if (a.IsRed == b.IsRed) return false;
        }
        return true;
    }

    public List<Card>? MovableRun(PileRef p, int index)
    {
        var cards = Pile(p);
        if (index < 0 || index >= cards.Count) return null;
        switch (p.Kind)
        {
            case PileKind.Stock:
                return null;
            case PileKind.Waste:
            case PileKind.Cell:
                return index == cards.Count - 1 ? new List<Card> { cards[index] } : null;
            case PileKind.Foundation:
                return Kind != GameKind.Spider && index == cards.Count - 1 ? new List<Card> { cards[index] } : null;
            default:
                var run = cards.Skip(index).ToList();
                return run.All(c => c.FaceUp) && IsValidSequence(run) ? run : null;
        }
    }

    public int MaxFreecellRun(bool toEmptyColumn)
    {
        int freeCells = Cells.Count(c => c == null);
        int emptyCols = Tableau.Count(t => t.Count == 0);
        if (toEmptyColumn) emptyCols--;
        return (freeCells + 1) * (1 << Math.Max(0, emptyCols));
    }

    public bool CanPlace(IReadOnlyList<Card> run, PileRef dest, PileRef source)
    {
        if (run.Count == 0 || dest == source) return false;
        var first = run[0];
        var target = Pile(dest);
        switch (dest.Kind)
        {
            case PileKind.Stock:
            case PileKind.Waste:
                return false;
            case PileKind.Cell:
                return Kind == GameKind.Freecell && run.Count == 1 && Cells[dest.Index] == null;
            case PileKind.Foundation:
                {
                    if (Kind == GameKind.Spider || run.Count != 1) return false;
                    if (target.Count > 0)
                    {
                        var top = target[^1];
                        return top.Suit == first.Suit && first.Rank == top.Rank + 1;
                    }
                    return first.Rank == 1;
                }
            default:
                {
                    if (target.Count > 0)
                    {
                        var top = target[^1];
                        if (!top.FaceUp || first.Rank != top.Rank - 1) return false;
                        if (Kind != GameKind.Spider && top.IsRed == first.IsRed) return false;
                    }
                    else if (Kind == GameKind.Solitaire && first.Rank != 13)
                    {
                        return false;
                    }
                    return Kind != GameKind.Freecell || run.Count <= MaxFreecellRun(target.Count == 0);
                }
        }
    }

    public bool CanApply(Move m)
    {
        var run = MovableRun(m.From, m.Index);
        return run != null && CanPlace(run, m.To, m.From);
    }

    /// <summary>Applies a move in place. Call on a copy.</summary>
    public bool Apply(Move m)
    {
        var run = MovableRun(m.From, m.Index);
        if (run == null || !CanPlace(run, m.To, m.From)) return false;
        var src = Pile(m.From).Take(m.Index).ToList();
        SetPile(m.From, src);
        var dst = Pile(m.To).ToList();
        dst.AddRange(run);
        SetPile(m.To, dst);

        if (m.From.IsFoundation) NoAutoMove.Add(run[0].Id);
        if (m.To.IsFoundation) NoAutoMove.Remove(run[0].Id);

        MoveCount++;
        Started = true;
        Normalize();
        return true;
    }

    public enum StockResult { Dealt, Recycled, Blocked, Nothing }

    public StockResult TapStock()
    {
        switch (Kind)
        {
            case GameKind.Solitaire:
                if (Stock.Count == 0)
                {
                    if (Waste.Count == 0) return StockResult.Nothing;
                    Stock = Enumerable.Reverse(Waste).Select(c => c with { FaceUp = false }).ToList();
                    Waste = new List<Card>();
                    MoveCount++;
                    Started = true;
                    return StockResult.Recycled;
                }
                int n = Math.Min(DrawCount, Stock.Count);
                for (int i = 0; i < n; i++)
                {
                    var c = Stock[^1];
                    Stock.RemoveAt(Stock.Count - 1);
                    Waste.Add(c with { FaceUp = true });
                }
                MoveCount++;
                Started = true;
                return StockResult.Dealt;

            case GameKind.Spider:
                if (Stock.Count == 0) return StockResult.Nothing;
                if (Tableau.Any(t => t.Count == 0)) return StockResult.Blocked;
                for (int i = 0; i < Tableau.Count && Stock.Count > 0; i++)
                {
                    var c = Stock[^1];
                    Stock.RemoveAt(Stock.Count - 1);
                    Tableau[i].Add(c with { FaceUp = true });
                }
                MoveCount++;
                Started = true;
                Normalize();
                return StockResult.Dealt;

            default:
                return StockResult.Nothing;
        }
    }

    /// <summary>Flips exposed cards and, in Spider, clears completed King-to-Ace runs.</summary>
    public void Normalize()
    {
        FlipTops();
        if (Kind != GameKind.Spider) return;
        bool found = true;
        while (found)
        {
            found = false;
            for (int i = 0; i < Tableau.Count; i++)
            {
                var col = Tableau[i];
                if (col.Count < 13) continue;
                var run = col.Skip(col.Count - 13).ToList();
                if (run[0].Rank != 13 || !run.All(c => c.FaceUp) || !IsValidSequence(run)) continue;
                int slot = Foundations.FindIndex(f => f.Count == 0);
                if (slot < 0) continue;
                run.Reverse();
                Foundations[slot] = run;
                Tableau[i] = col.Take(col.Count - 13).ToList();
                FlipTops();
                found = true;
            }
        }
    }

    private void FlipTops()
    {
        foreach (var col in Tableau)
        {
            if (col.Count > 0 && !col[^1].FaceUp) col[^1] = col[^1] with { FaceUp = true };
        }
    }

    public bool IsWon => Foundations.All(f => f.Count == 13);

    // ------------------------------------------------------------ auto-move

    public int FoundationTop(Suit suit) => Foundations.FirstOrDefault(f => f.Count > 0 && f[0].Suit == suit)?.Count ?? 0;

    public bool IsSafeToAutoMove(Card c)
    {
        if (c.Rank <= 2) return true;
        return SuitInfo.All.Where(s => s.IsRed() != c.IsRed).All(s => FoundationTop(s) >= c.Rank - 1);
    }

    public PileRef? FoundationTarget(Card card, PileRef source)
    {
        var one = new List<Card> { card };
        for (int i = 0; i < Foundations.Count; i++)
            if (CanPlace(one, PileRef.Foundation(i), source)) return PileRef.Foundation(i);
        return null;
    }

    public bool CanAutoFinish => Kind switch
    {
        // AUTO-FINISH WITH DECK (Dec 2026): Solitaire now finishes by itself as soon as no face-down cards are left
        // in the columns, even with cards still in the deck/waste. To undo, add back `Stock.Count == 0 && Waste.Count == 0 &&`
        // here, restore the plain NoAutoMove check in NextAutoMove, and drop AutoFlip/WantsAutoFlip (+ their use in
        // GameController.RunAutoMoves).
        GameKind.Solitaire => Tableau.All(t => t.All(c => c.FaceUp)),
        GameKind.Freecell => Tableau.All(t => t.Zip(t.Skip(1)).All(p => p.First.Rank > p.Second.Rank)),
        _ => false,
    };

    /// <summary>AUTO-FINISH WITH DECK: while Solitaire is finishing itself, is there deck/waste left to turn over?</summary>
    public bool WantsAutoFlip => Kind == GameKind.Solitaire && CanAutoFinish && (Stock.Count > 0 || Waste.Count > 0);

    /// <summary>AUTO-FINISH WITH DECK: turns one deck card over (one at a time, whatever the draw setting, so every card
    /// comes up), or turns the waste back into the deck when the deck is empty. Not counted as a move.</summary>
    public bool AutoFlip()
    {
        if (!WantsAutoFlip) return false;
        if (Stock.Count > 0)
        {
            var c = Stock[^1];
            Stock.RemoveAt(Stock.Count - 1);
            Waste.Add(c with { FaceUp = true });
            return true;
        }
        Stock = Enumerable.Reverse(Waste).Select(c => c with { FaceUp = false }).ToList();
        Waste = new List<Card>();
        return true;
    }

    public Move? NextAutoMove()
    {
        if (Kind == GameKind.Spider) return null;
        bool finishing = CanAutoFinish;
        var sources = new List<PileRef>();
        if (Kind == GameKind.Solitaire) sources.Add(PileRef.Waste);
        for (int i = 0; i < Cells.Count; i++) sources.Add(PileRef.Cell(i));
        for (int i = 0; i < Tableau.Count; i++) sources.Add(PileRef.Tableau(i));

        Move? best = null;
        int bestRank = int.MaxValue;
        foreach (var s in sources)
        {
            var cards = Pile(s);
            if (cards.Count == 0) continue;
            var c = cards[^1];
            // While finishing, cards the player dragged back down off a top stack go back up too (AUTO-FINISH WITH DECK).
            if (!c.FaceUp || (!finishing && NoAutoMove.Contains(c.Id))) continue;
            if (!finishing && !IsSafeToAutoMove(c)) continue;
            if (FoundationTarget(c, s) is not PileRef dest) continue;
            var m = new Move(s, cards.Count - 1, dest);
            if (!finishing) return m;
            if (c.Rank < bestRank) { best = m; bestRank = c.Rank; }
        }
        return best;
    }

    // ------------------------------------------------------------ tap to move

    public Move? SmartMove(PileRef s, int index)
    {
        var run = MovableRun(s, index);
        if (run == null) return null;

        if (run.Count == 1 && Kind != GameKind.Spider && !s.IsFoundation && FoundationTarget(run[0], s) is PileRef f)
            return new Move(s, index, f);

        Move? best = null;
        int bestScore = int.MinValue;
        for (int i = 0; i < Tableau.Count; i++)
        {
            var d = PileRef.Tableau(i);
            if (!CanPlace(run, d, s)) continue;
            if (Tableau[i].Count == 0 && s.IsTableau && index == 0) continue;
            int score = Tableau[i].Count == 0 ? 1 : 10;
            if (Kind == GameKind.Spider && Tableau[i].Count > 0 && Tableau[i][^1].Suit == run[0].Suit) score += 10;
            if (score > bestScore) { best = new Move(s, index, d); bestScore = score; }
        }
        if (best != null) return best;

        if (Kind == GameKind.Freecell && run.Count == 1 && !s.IsCell)
        {
            int free = Cells.FindIndex(c => c == null);
            if (free >= 0) return new Move(s, index, PileRef.Cell(free));
        }
        return null;
    }

    // ------------------------------------------------------------ hints

    public List<Move> AllMoves()
    {
        var sources = new List<(PileRef, int)>();
        if (Kind == GameKind.Solitaire && Waste.Count > 0) sources.Add((PileRef.Waste, Waste.Count - 1));
        for (int i = 0; i < Cells.Count; i++) if (Cells[i] != null) sources.Add((PileRef.Cell(i), 0));
        for (int i = 0; i < Tableau.Count; i++)
            for (int j = 0; j < Tableau[i].Count; j++)
                if (Tableau[i][j].FaceUp && MovableRun(PileRef.Tableau(i), j) != null) sources.Add((PileRef.Tableau(i), j));

        var dests = new List<PileRef>();
        for (int i = 0; i < Foundations.Count; i++) dests.Add(PileRef.Foundation(i));
        for (int i = 0; i < Tableau.Count; i++) dests.Add(PileRef.Tableau(i));
        for (int i = 0; i < Cells.Count; i++) dests.Add(PileRef.Cell(i));

        var outList = new List<Move>();
        foreach (var (s, idx) in sources)
        {
            var run = MovableRun(s, idx);
            if (run == null) continue;
            foreach (var d in dests) if (CanPlace(run, d, s)) outList.Add(new Move(s, idx, d));
        }
        return outList;
    }

    public int HintScore(Move m)
    {
        var src = Pile(m.From);
        var first = src[m.Index];
        switch (m.To.Kind)
        {
            case PileKind.Foundation: return 100;
            case PileKind.Cell: return 2;
            case PileKind.Tableau:
                {
                    var target = Tableau[m.To.Index];
                    Card? top = target.Count > 0 ? target[^1] : null;
                    if (!m.From.IsTableau) return target.Count == 0 ? 40 : 60;
                    bool revealsHidden = m.Index > 0 && !src[m.Index - 1].FaceUp;
                    // Moving cards off a face-up card that can then go up to a foundation (e.g. shifting a run from
                    // one red 7 onto the other red 7 to free the first one) is real progress too.
                    bool freesFoundationCard = m.Index > 0 && src[m.Index - 1].FaceUp && Kind != GameKind.Spider
                        && FoundationTarget(src[m.Index - 1], m.From) != null;
                    bool emptiesColumn = m.Index == 0;
                    if (target.Count == 0 && emptiesColumn) return -1;
                    int s;
                    if (revealsHidden) s = 80;
                    else if (freesFoundationCard) s = 70;
                    // In Solitaire only a king can use an empty column, so emptying one helps only if a king is waiting.
                    else if (emptiesColumn && (Kind != GameKind.Solitaire || KingWaiting)) s = 50;
                    else if (Kind == GameKind.Spider && top != null && top.Suit == first.Suit && src[m.Index - 1].Suit != first.Suit) s = 45;
                    else return -1;
                    if (Kind == GameKind.Spider && top != null && top.Suit == first.Suit) s += 15;
                    if (target.Count == 0) s -= 30;
                    return s;
                }
            default: return 0;
        }
    }

    /// <summary>Solitaire: is there a king that would gain from an empty column (in the stock/waste, or on face-down cards)?</summary>
    public bool KingWaiting =>
        Stock.Concat(Waste).Any(c => c.Rank == 13) ||
        Tableau.Any(col => Enumerable.Range(1, Math.Max(col.Count - 1, 0)).Any(i => col[i].Rank == 13 && col[i].FaceUp && !col[i - 1].FaceUp));

    /// <summary>How many different cards can still make progress ("One Useful Move Left" / "No Moves Left").</summary>
    public int UsefulMoveCount()
    {
        var movable = new HashSet<int>();
        foreach (var m in AllMoves())
            if (HintScore(m) > 0) movable.Add(Pile(m.From)[m.Index].Id);

        switch (Kind)
        {
            case GameKind.Solitaire:
                foreach (var c in Stock.Concat(Waste))
                {
                    var card = c with { FaceUp = true };
                    var one = new List<Card> { card };
                    bool playable = FoundationTarget(card, PileRef.Waste) != null ||
                        Enumerable.Range(0, Tableau.Count).Any(i => CanPlace(one, PileRef.Tableau(i), PileRef.Waste));
                    if (playable) movable.Add(c.Id);
                }
                return movable.Count;
            case GameKind.Spider:
                bool canDeal = Stock.Count > 0 && Tableau.All(t => t.Count > 0);
                return movable.Count + (canDeal ? 1 : 0);
            default:
                return movable.Count;
        }
    }

    public Move? BestHint()
    {
        Move? best = null;
        int bestScore = 0;
        foreach (var m in AllMoves())
        {
            int s = HintScore(m);
            if (s > bestScore) { best = m; bestScore = s; }
        }
        return best;
    }
}
