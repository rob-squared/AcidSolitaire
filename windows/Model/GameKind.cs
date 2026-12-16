namespace AcidSolitaire.Model;

public enum GameKind { Solitaire, Freecell, Spider }

public static class GameKindInfo
{
    public static readonly GameKind[] All = { GameKind.Solitaire, GameKind.Freecell, GameKind.Spider };

    public static string Raw(this GameKind k) => k switch
    {
        GameKind.Solitaire => "solitaire",
        GameKind.Freecell => "freecell",
        _ => "spider",
    };

    public static GameKind? FromRaw(string? raw) => raw switch
    {
        "solitaire" => GameKind.Solitaire,
        "freecell" => GameKind.Freecell,
        "spider" => GameKind.Spider,
        _ => null,
    };

    public static string Title(this GameKind k) => k switch
    {
        GameKind.Solitaire => "AcidSolitaire",
        GameKind.Freecell => "AcidFreecell",
        _ => "AcidSpider",
    };

    public static string ShortTitle(this GameKind k) => k switch
    {
        GameKind.Solitaire => "Solitaire",
        GameKind.Freecell => "Freecell",
        _ => "Spider",
    };

    public static int Columns(this GameKind k) => k switch
    {
        GameKind.Solitaire => 7,
        GameKind.Freecell => 8,
        _ => 10,
    };

    public static int FoundationCount(this GameKind k) => k == GameKind.Spider ? 8 : 4;

    public static string NumberPrefix(this GameKind k) => k switch
    {
        GameKind.Solitaire => "S",
        GameKind.Freecell => "F",
        _ => "P",
    };

    public static ulong SeedSalt(this GameKind k) => k switch
    {
        GameKind.Solitaire => 0x51UL,
        GameKind.Freecell => 0xF3UL,
        _ => 0x5DUL,
    };

    public static string LogoImage(this GameKind k) => "logo_" + k.Raw();
    public static string TitleTextImage(this GameKind k) => "title_" + k.Raw();
}

public enum PileKind { Stock, Waste, Foundation, Tableau, Cell }

public readonly record struct PileRef(PileKind Kind, int Index = 0)
{
    public static readonly PileRef Stock = new(PileKind.Stock);
    public static readonly PileRef Waste = new(PileKind.Waste);
    public static PileRef Foundation(int i) => new(PileKind.Foundation, i);
    public static PileRef Tableau(int i) => new(PileKind.Tableau, i);
    public static PileRef Cell(int i) => new(PileKind.Cell, i);

    public bool IsFoundation => Kind == PileKind.Foundation;
    public bool IsTableau => Kind == PileKind.Tableau;
    public bool IsCell => Kind == PileKind.Cell;
}

public readonly record struct Move(PileRef From, int Index, PileRef To);
