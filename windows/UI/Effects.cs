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
    // Sparkle Hint, matched to a recording of the original: the card to move gets a thin green outline, and
    // a little group of yellow stars bursts from its top-left corner, flies over the cards in an arc and
    // settles into a glow on the top-left corner of where it goes. Loops until the next move.
    public static readonly Color HintGreen = Color.FromRgb(0x33, 0xEE, 0x33);
    public const double HintPeriod = 1.1, HintFlight = 0.55, HintLag = 0.07, HintArc = 2.2;
    public static readonly double[] HintOffsets = { 0, 0.14, -0.12 };

    /// <summary>One hint star. Glint: drawn with the sparkle2 art, else sparkle.</summary>
    public readonly record struct HintStar(bool Glint, double X, double Y, double Size, double Alpha, double Rotation, double Glow);

    public static List<HintStar> HintStars(double t, double x0, double y0, double x1, double y1, double cw, double ch)
    {
        double tc = t % HintPeriod;
        var output = new List<HintStar>(5);
        static double Ease(double u) => u * u * (3 - 2 * u);
        // the burst at the card being moved
        if (tc < 0.25) output.Add(new HintStar(false, x0, y0, cw * (0.3 + 0.5 * tc / 0.25), 1 - tc / 0.25, 0, cw * 0.3));
        double len = Math.Sqrt((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0));
        if (len > 1)
        {
            // higher arcs for longer sideways trips; never above the top of the board
            double lift = Math.Min(HintArc * ch, 0.6 * Math.Abs(x1 - x0) + 0.8 * ch);
            double cx = (x0 + x1) / 2, cy = Math.Max(0, Math.Min(y0, y1) - lift);
            for (int k = 0; k < HintOffsets.Length; k++)
            {
                double u = (tc - k * HintLag) / HintFlight;
                if (u < 0 || u > 1) continue;
                double e = Ease(u), a = 1 - e;
                double x = a * a * x0 + 2 * a * e * cx + e * e * x1;
                double y = a * a * y0 + 2 * a * e * cy + e * e * y1;
                double s = Math.Sin(Math.PI * u) * HintOffsets[k] * cw;      // spread out mid-flight, together at both ends
                output.Add(new HintStar(true, x - (y1 - y0) / len * s, y + (x1 - x0) / len * s,
                    cw * 0.42 * (0.85 + 0.25 * Math.Sin(tc * 25 + k * 2)), 1, tc * 6 + k, cw * 0.32));
            }
        }
        // the glow where it lands
        if (tc > 0.5)
        {
            double a = tc < 0.6 ? (tc - 0.5) / 0.1 : Math.Max(0, 1 - (tc - 0.6) / 0.5);
            output.Add(new HintStar(true, x1, y1, cw * 0.6, a, tc * 3, cw * 0.5));
        }
        return output;
    }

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
