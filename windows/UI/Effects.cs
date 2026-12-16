using System.Reflection;
using System.Text.Json;
using System.Windows.Media;

namespace AcidSolitaire.UI;

/// <summary>
/// Shared timing and geometry for the effects copied from the original app.
/// The iPhone, Android, web and Linux versions use the same numbers so they all move alike.
/// </summary>
public static class EffectSpec
{
    // Title letters drop in one at a time and bounce into place.
    public const double TitleStagger = 0.09;
    public const double TitleDuration = 0.6;

    /// <summary>Vertical offset, in font sizes, for a letter <paramref name="p"/> (0..1) through its drop.</summary>
    public static double TitleOffset(double p)
    {
        if (p <= 0) return -1.3;
        if (p >= 1) return 0;
        return -1.3 * Math.Exp(-3.6 * p) * Math.Cos(1.5 * Math.PI * p);
    }

    // Fact ticker: each phrase slides in from the right, holds, then slides out to the left.
    public const double TickerSlot = 2.6;
    public const double TickerSlide = 0.4;
    public const double TickerPause = 1.4;

    /// <summary>Horizontal offset, in widths, of phrase <paramref name="j"/>, or null when it's off screen.</summary>
    public static double? TickerOffset(int j, double t)
    {
        double s = j * TickerSlot;
        if (t < s || t > s + TickerSlot + TickerSlide) return null;
        double e = Math.Clamp((t - s) / TickerSlide, 0, 1);
        double x = Math.Clamp((t - s - TickerSlot) / TickerSlide, 0, 1);
        double easeOut = 1 - (1 - e) * (1 - e);
        return (1 - easeOut) * 0.75 - x * x * 0.75;
    }

    public static double TickerCycle(int count) => count * TickerSlot + TickerSlide + TickerPause;

    // Win crawl: lines lie on a floor and slide toward you from the horizon.
    public const double Horizon = 0.52;
    public const double DMin = 0.6;
    public const double DStart = 3.8;
    public const double DFar = 4.2;
    public const double Gap = 0.7;
    public const double Speed = 1.0;
    public const double Font = 0.075;
    public const double DragScale = 2.2;
    public const double Relax = 0.7;

    public static double CrawlCycle(int count) => count * Gap + (DFar - DMin);

    public static double CrawlDistance(int i, double scroll, int count)
    {
        double c = CrawlCycle(count);
        double v = (DStart - DMin + i * Gap - scroll) % c;
        if (v < 0) v += c;
        return DMin + v;
    }

    /// <summary>Futura is what the original used; Century Gothic is the closest font that ships with Windows/Office.</summary>
    public static readonly FontFamily TitleFont = new("Futura, Century Gothic, Segoe UI");
}

/// <summary>The 500 facts shown on the win screen; one is picked at random for each win.</summary>
public static class FactLibrary
{
    private sealed record Fact(string c, string t);

    private static readonly Random Rng = new();

    private static readonly List<Fact> All = Load();

    private static List<Fact> Load()
    {
        try
        {
            using var s = Assembly.GetExecutingAssembly().GetManifestResourceStream("facts.json");
            if (s == null) return new();
            return JsonSerializer.Deserialize<List<Fact>>(s) ?? new();
        }
        catch { return new(); }
    }

    public static List<string> RandomPhrases()
    {
        if (All.Count == 0) return new() { "Thanks For Playing" };
        var f = All[Rng.Next(All.Count)];
        var list = new List<string> { $"{f.c} Fact" };
        list.AddRange(Chunk(f.t));
        return list;
    }

    /// <summary>Greedy word wrap into phrases of at most <paramref name="max"/> characters.</summary>
    public static List<string> Chunk(string text, int max = 20)
    {
        var outList = new List<string>();
        var cur = "";
        foreach (var w in text.Split(' ', StringSplitOptions.RemoveEmptyEntries))
        {
            if (cur.Length == 0) cur = w;
            else if (cur.Length + 1 + w.Length <= max) cur += " " + w;
            else { outList.Add(cur); cur = w; }
        }
        if (cur.Length > 0) outList.Add(cur);
        return outList;
    }
}
