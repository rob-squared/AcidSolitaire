using System.Windows;
using AcidSolitaire.Model;

namespace AcidSolitaire.UI;

public readonly record struct CardPlacement(Card Card, PileRef Pile, int Index, Rect Rect, double Z);

/// <summary>Works out where every slot and card sits. Same proportions as the phone versions.</summary>
public sealed class BoardLayout
{
    public GameKind Kind { get; }
    public double Width { get; }
    public double Height { get; }
    public double Gap { get; }
    public double CardW { get; }
    public double CardH { get; }
    public double OriginX { get; }
    public double TopY { get; }
    public double TableauY { get; }

    public BoardLayout(GameKind kind, double width, double height, double topInset)
    {
        Kind = kind;
        Width = width;
        Height = height;
        int n = kind.Columns();
        double margin = 4;
        Gap = Math.Max(2, width * 0.008);
        double w = (width - 2 * margin - (n - 1) * Gap) / n;
        w = Math.Min(w, Math.Min(130, (height - topInset) / 5.2 * 0.72));
        CardW = Math.Max(w, 10);
        CardH = CardW * 100 / 72;
        double total = n * CardW + (n - 1) * Gap;
        OriginX = (width - total) / 2;
        TopY = topInset;
        TableauY = topInset + CardH + Gap * 3;
    }

    public double ColumnX(int i) => OriginX + i * (CardW + Gap);

    public Rect CardRect(int column, double y) => new(ColumnX(column), y, CardW, CardH);

    public Rect SlotRect(PileRef p)
    {
        switch (Kind)
        {
            case GameKind.Solitaire when p.Kind == PileKind.Foundation: return CardRect(p.Index, TopY);
            case GameKind.Solitaire when p.Kind == PileKind.Waste: return CardRect(5, TopY);
            case GameKind.Solitaire when p.Kind == PileKind.Stock: return CardRect(6, TopY);
            case GameKind.Freecell when p.Kind == PileKind.Cell: return CardRect(p.Index, TopY);
            case GameKind.Freecell when p.Kind == PileKind.Foundation: return CardRect(4 + p.Index, TopY);
            case GameKind.Spider when p.Kind == PileKind.Foundation: return CardRect(p.Index, TopY);
            case GameKind.Spider when p.Kind == PileKind.Stock: return CardRect(9, TopY);
        }
        return p.Kind == PileKind.Tableau ? CardRect(p.Index, TableauY) : Rect.Empty;
    }

    public Rect DropRect(PileRef p, Board board)
    {
        if (p.Kind != PileKind.Tableau)
        {
            var r = SlotRect(p);
            if (!r.IsEmpty) r.Inflate(Gap / 2, Gap);
            return r;
        }
        var offsets = TableauOffsets(board.Tableau[p.Index]);
        double bottom = TableauY + (offsets.Count > 0 ? offsets[^1] : 0) + CardH;
        double x = ColumnX(p.Index) - Gap / 2;
        double y = TableauY - Gap;
        return new Rect(x, y, CardW + Gap, Math.Max(bottom, TableauY + CardH) - y + CardH * 0.5);
    }

    /// <summary>Vertical offset of each card in a column, squeezed to fit the window.</summary>
    public List<double> TableauOffsets(IReadOnlyList<Card> cards)
    {
        var result = new List<double>(cards.Count);
        if (cards.Count == 0) return result;
        double down = CardH * 0.13;
        double up = CardH * (Kind == GameKind.Spider ? 0.26 : 0.30);
        var steps = new List<double>();
        for (int i = 0; i < cards.Count - 1; i++) steps.Add(cards[i].FaceUp ? up : down);
        double needed = steps.Sum();
        double available = Height - TableauY - CardH - 6;
        double factor = needed > available && needed > 0 ? Math.Max(available / needed, 0.12) : 1;
        double y = 0;
        result.Add(0);
        foreach (var s in steps)
        {
            y += s * factor;
            result.Add(y);
        }
        return result;
    }

    public List<CardPlacement> Placements(Board board)
    {
        var list = new List<CardPlacement>(110);
        var stockRect = SlotRect(PileRef.Stock);
        for (int i = 0; i < board.Stock.Count; i++)
            list.Add(new CardPlacement(board.Stock[i], PileRef.Stock, i, stockRect, i));

        var wasteRect = SlotRect(PileRef.Waste);
        int fan = board.DrawCount > 1 ? Math.Min(3, board.Waste.Count) : 1;
        for (int i = 0; i < board.Waste.Count; i++)
        {
            int fromTop = board.Waste.Count - 1 - i;
            var r = wasteRect;
            if (fromTop < fan) r.Offset(-fromTop * CardW * 0.32, 0);
            list.Add(new CardPlacement(board.Waste[i], PileRef.Waste, i, r, 300 + i));
        }

        for (int f = 0; f < board.Foundations.Count; f++)
        {
            var r = SlotRect(PileRef.Foundation(f));
            for (int i = 0; i < board.Foundations[f].Count; i++)
                list.Add(new CardPlacement(board.Foundations[f][i], PileRef.Foundation(f), i, r, 600 + i));
        }

        for (int c = 0; c < board.Cells.Count; c++)
            if (board.Cells[c] is Card card)
                list.Add(new CardPlacement(card, PileRef.Cell(c), 0, SlotRect(PileRef.Cell(c)), 900));

        for (int col = 0; col < board.Tableau.Count; col++)
        {
            var pile = board.Tableau[col];
            var offsets = TableauOffsets(pile);
            for (int i = 0; i < pile.Count; i++)
                list.Add(new CardPlacement(pile[i], PileRef.Tableau(col), i, CardRect(col, TableauY + offsets[i]), 100 + i));
        }
        return list;
    }

    /// <summary>Piles the player might be aiming at, best overlap first.</summary>
    public List<PileRef> DropCandidates(Rect dragged, Board board)
    {
        var piles = new List<PileRef>();
        for (int i = 0; i < board.Foundations.Count; i++) piles.Add(PileRef.Foundation(i));
        for (int i = 0; i < board.Tableau.Count; i++) piles.Add(PileRef.Tableau(i));
        for (int i = 0; i < board.Cells.Count; i++) piles.Add(PileRef.Cell(i));

        double cardArea = CardW * CardH;
        var center = new Point(dragged.X + dragged.Width / 2, dragged.Y + dragged.Height / 2);
        var scored = new List<(PileRef Pile, double Score)>();
        foreach (var p in piles)
        {
            var r = DropRect(p, board);
            if (r.IsEmpty) continue;
            var o = Rect.Intersect(r, dragged);
            if (o.IsEmpty) continue;
            double score = o.Width * o.Height;
            if (r.Contains(center)) score += cardArea;
            if (score > cardArea * 0.08) scored.Add((p, score));
        }
        return scored.OrderByDescending(s => s.Score).Select(s => s.Pile).ToList();
    }
}
