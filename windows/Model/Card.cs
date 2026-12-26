namespace AcidSolitaire.Model;

public enum Suit { Clubs = 0, Diamonds = 1, Hearts = 2, Spades = 3 }

public static class SuitInfo
{
    public static bool IsRed(this Suit s) => s == Suit.Diamonds || s == Suit.Hearts;

    public static string ImageName(this Suit s) => s switch
    {
        Suit.Clubs => "clubs",
        Suit.Diamonds => "diamonds",
        Suit.Hearts => "hearts",
        _ => "spades",
    };

    public static string Symbol(this Suit s) => s switch
    {
        Suit.Clubs => "♣",
        Suit.Diamonds => "♦",
        Suit.Hearts => "♥",
        _ => "♠",
    };

    public static readonly Suit[] All = { Suit.Clubs, Suit.Diamonds, Suit.Hearts, Suit.Spades };
}

public sealed record Card(int Id, Suit Suit, int Rank, bool FaceUp)
{
    public bool IsRed => Suit.IsRed();

    public string RankName => Rank switch
    {
        1 => "A",
        11 => "J",
        12 => "Q",
        13 => "K",
        _ => Rank.ToString(),
    };

    public string ImageName(CardStyle style) => $"{style.Prefix()}_{Suit.ImageName()}{Rank}";
}

/// <summary>The picture on the back of the cards (Settings › Cards). Blue is the original.</summary>
public enum CardBack { Blue, Saturn, Starfield, Crab, Pickle }

public static class CardBackInfo
{
    public static readonly CardBack[] All = { CardBack.Blue, CardBack.Saturn, CardBack.Starfield, CardBack.Crab, CardBack.Pickle };
    public static string Raw(this CardBack b) => b.ToString().ToLowerInvariant();
    public static string Title(this CardBack b) => b.ToString();
    public static string ImageName(this CardBack b) => b == CardBack.Blue ? "card_back" : "cardback_" + b.Raw();
    public static CardBack? FromRaw(string? raw) => All.Cast<CardBack?>().FirstOrDefault(b => b!.Value.Raw() == raw);
}

public enum CardStyle { Standard, Simple }

public static class CardStyleInfo
{
    public static string Raw(this CardStyle s) => s == CardStyle.Standard ? "default" : "simple";
    public static string Prefix(this CardStyle s) => s == CardStyle.Standard ? "def" : "smp";
    public static string Title(this CardStyle s) => s == CardStyle.Standard ? "Classic" : "Simple";

    public static CardStyle? FromRaw(string? raw) => raw switch
    {
        "default" => CardStyle.Standard,
        "simple" => CardStyle.Simple,
        _ => null,
    };
}

/// <summary>Same SplitMix64 generator as the iPhone and Android versions, so game numbers deal identically.</summary>
public sealed class SeededGenerator
{
    private ulong _state;

    public SeededGenerator(ulong seed) { unchecked { _state = seed + 0x9E3779B97F4A7C15UL; } }

    public ulong Next()
    {
        unchecked
        {
            _state += 0x9E3779B97F4A7C15UL;
            ulong z = _state;
            z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL;
            z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL;
            return z ^ (z >> 31);
        }
    }
}
