using System.Text.Json.Nodes;
using AcidSolitaire.Model;

namespace AcidSolitaire.Data;

/// <summary>Board JSON with the same keys as the iPhone and Android apps, so saved games travel in backups.</summary>
public static class BoardJson
{
    private static JsonObject CardNode(Card c) => new()
    {
        ["id"] = c.Id,
        ["suit"] = (int)c.Suit,
        ["rank"] = c.Rank,
        ["faceUp"] = c.FaceUp,
    };

    private static JsonArray Cards(IEnumerable<Card> list)
    {
        var a = new JsonArray();
        foreach (var c in list) a.Add(CardNode(c));
        return a;
    }

    public static string Encode(Board b)
    {
        var foundations = new JsonArray();
        foreach (var f in b.Foundations) foundations.Add(Cards(f));
        var tableau = new JsonArray();
        foreach (var t in b.Tableau) tableau.Add(Cards(t));
        var cells = new JsonArray();
        foreach (var c in b.Cells) cells.Add(c == null ? null : CardNode(c));
        var noAuto = new JsonArray();
        foreach (var id in b.NoAutoMove) noAuto.Add(id);

        var o = new JsonObject
        {
            ["kind"] = b.Kind.Raw(),
            ["gameNumber"] = b.GameNumber,
            ["drawCount"] = b.DrawCount,
            ["spiderSuits"] = b.SpiderSuits,
            ["stock"] = Cards(b.Stock),
            ["waste"] = Cards(b.Waste),
            ["foundations"] = foundations,
            ["tableau"] = tableau,
            ["cells"] = cells,
            ["moveCount"] = b.MoveCount,
            ["hintsUsed"] = b.HintsUsed,
            ["elapsed"] = b.Elapsed,
            ["started"] = b.Started,
            ["finished"] = b.Finished,
            ["noAutoMove"] = noAuto,
        };
        return o.ToJsonString();
    }

    private static Card ReadCard(JsonNode n) =>
        new((int)n["id"]!, (Suit)(int)n["suit"]!, (int)n["rank"]!, (bool)n["faceUp"]!);

    private static List<Card> ReadCards(JsonNode? n) =>
        n is JsonArray a ? a.Where(x => x != null).Select(x => ReadCard(x!)).ToList() : new List<Card>();

    public static Board? Decode(string json)
    {
        try
        {
            var o = JsonNode.Parse(json) as JsonObject;
            if (o == null) return null;
            if (GameKindInfo.FromRaw((string?)o["kind"]) is not GameKind kind) return null;
            int drawCount = o["drawCount"] is JsonNode dc ? (int)dc : 1;
            int spiderSuits = o["spiderSuits"] is JsonNode ss ? (int)ss : 1;
            var b = Board.Restore(kind, (int)o["gameNumber"]!, drawCount, spiderSuits);
            b.Stock = ReadCards(o["stock"]);
            b.Waste = ReadCards(o["waste"]);
            b.Foundations = (o["foundations"] as JsonArray ?? new JsonArray()).Select(ReadCards).ToList();
            b.Tableau = (o["tableau"] as JsonArray ?? new JsonArray()).Select(ReadCards).ToList();
            b.Cells = (o["cells"] as JsonArray ?? new JsonArray()).Select(x => x == null ? null : ReadCard(x)).ToList();
            b.MoveCount = o["moveCount"] is JsonNode mc ? (int)mc : 0;
            b.HintsUsed = o["hintsUsed"] is JsonNode hu ? (int)hu : 0;
            b.Elapsed = o["elapsed"] is JsonNode el ? (double)el : 0;
            b.Started = o["started"] is JsonNode st && (bool)st;
            b.Finished = o["finished"] is JsonNode fi && (bool)fi;
            b.NoAutoMove = o["noAutoMove"] is JsonArray na ? na.Where(x => x != null).Select(x => (int)x!).ToHashSet() : new HashSet<int>();
            if (b.Foundations.Count != kind.FoundationCount() || b.Tableau.Count != kind.Columns()) return null;
            if (kind == GameKind.Freecell && b.Cells.Count != 4) return null;
            return b;
        }
        catch
        {
            return null;
        }
    }
}
