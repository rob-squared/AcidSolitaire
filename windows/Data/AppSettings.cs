using System.Globalization;
using System.Text.Json;
using System.Windows;
using AcidSolitaire.Model;

namespace AcidSolitaire.Data;

public enum WallpaperMode { Builtin, Photo, Folder }

public sealed record BuiltinWallpaper(string Id, string Title, bool Tiled)
{
    /// <summary>Image file names are lowercase; ids match the iPhone app for backups.</summary>
    public string ImageName => Id.ToLowerInvariant();

    public static readonly BuiltinWallpaper[] All =
    {
        new("bg_galaxy", "Spiral Galaxy", false),
        new("bg_ocean", "Ocean", false),
        new("bg_beach", "Beach", false),
        new("bg_felt", "Green Felt", false),
        new("bg_marbles", "Glass Marbles", false),
    };
    public const string DefaultId = "bg_felt";

    /// <summary>The original four backgrounds were replaced; a saved old one becomes the closest new one.</summary>
    public static string Canonical(string id) => id switch
    {
        "bg_starfield" => "bg_galaxy",
        "bg_water" => "bg_ocean",
        "bg_circuitBoard" or "bg_pinstripes" => DefaultId,
        _ => id,
    };

    public static BuiltinWallpaper Named(string id)
    {
        var c = Canonical(id);
        return All.FirstOrDefault(w => w.Id == c) ?? All.First(w => w.Id == DefaultId);
    }
}

public static class Storage
{
    public static string Folder
    {
        get
        {
            var dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "AcidSolitaire");
            Directory.CreateDirectory(dir);
            return dir;
        }
    }

    public static string PathFor(string file) => Path.Combine(Folder, file);

    public static Dictionary<string, string> ReadMap(string file)
    {
        try
        {
            var path = PathFor(file);
            if (!File.Exists(path)) return new();
            return JsonSerializer.Deserialize<Dictionary<string, string>>(File.ReadAllText(path)) ?? new();
        }
        catch { return new(); }
    }

    public static void WriteMap(string file, Dictionary<string, string> map)
    {
        try { File.WriteAllText(PathFor(file), JsonSerializer.Serialize(map, new JsonSerializerOptions { WriteIndented = true })); }
        catch { /* best effort */ }
    }
}

/// <summary>Every user setting, saved as it changes. Keys match the iPhone and Android apps.</summary>
public sealed class AppSettings
{
    private const string FileName = "settings.json";
    private readonly Dictionary<string, string> _v;

    public event Action? Changed;

    public AppSettings()
    {
        _v = Storage.ReadMap(FileName);
    }

    private string Get(string key, string fallback) => _v.TryGetValue(key, out var s) ? s : fallback;

    private void Set(string key, string value)
    {
        if (_v.TryGetValue(key, out var old) && old == value) return;
        _v[key] = value;
        Storage.WriteMap(FileName, _v);
        Changed?.Invoke();
    }

    private static string B(bool b) => b ? "true" : "false";

    /// <summary>0 = muted, 1 = full volume. Applies to every sound the app makes.</summary>
    public double Volume
    {
        get => double.TryParse(Get("volume", "0.8"), NumberStyles.Float, CultureInfo.InvariantCulture, out var d) ? Math.Clamp(d, 0, 1) : 0.8;
        set => Set("volume", Math.Clamp(value, 0, 1).ToString("0.###", CultureInfo.InvariantCulture));
    }

    public int DrawCount
    {
        get => Get("drawCount", "1") == "3" ? 3 : 1;
        set => Set("drawCount", value == 3 ? "3" : "1");
    }

    public int SpiderSuits
    {
        get => int.TryParse(Get("spiderSuits", "1"), out var n) && (n == 1 || n == 2 || n == 4) ? n : 1;
        set => Set("spiderSuits", value.ToString(CultureInfo.InvariantCulture));
    }

    public CardBack CardBack
    {
        get => CardBackInfo.FromRaw(Get("cardBack", "blue")) ?? CardBack.Blue;
        set => Set("cardBack", value.Raw());
    }

    public CardStyle CardStyle
    {
        get => CardStyleInfo.FromRaw(Get("cardStyle", "default")) ?? CardStyle.Standard;
        set => Set("cardStyle", value.Raw());
    }

    public bool TapToMove
    {
        get => Get("tapToMove", "true") == "true";
        set => Set("tapToMove", B(value));
    }

    public bool AutoMoveToFoundation
    {
        get => Get("autoMoveToFoundation", "true") == "true";
        set => Set("autoMoveToFoundation", B(value));
    }

    /// <summary>"album" in the shared backup format means a folder of pictures on Windows.</summary>
    public WallpaperMode WallpaperMode
    {
        get => Get("wallpaperMode", "builtin") switch
        {
            "photo" => WallpaperMode.Photo,
            "album" => WallpaperMode.Folder,
            _ => WallpaperMode.Builtin,
        };
        set => Set("wallpaperMode", value switch
        {
            WallpaperMode.Photo => "photo",
            WallpaperMode.Folder => "album",
            _ => "builtin",
        });
    }

    public string BuiltinWallpaper
    {
        get => global::AcidSolitaire.Data.BuiltinWallpaper.Canonical(Get("builtinWallpaper", global::AcidSolitaire.Data.BuiltinWallpaper.DefaultId));
        set => Set("builtinWallpaper", value);
    }

    /// <summary>Full path of the chosen pictures folder.</summary>
    public string FolderPath
    {
        get => Get("albumIdentifier", "");
        set => Set("albumIdentifier", value);
    }

    public string FolderTitle
    {
        get => Get("albumTitle", "");
        set => Set("albumTitle", value);
    }

    /// <summary>Path of the photo currently shown (single photo or the folder's current pick).</summary>
    public string CurrentPhoto
    {
        get => Get("currentPhoto", "");
        set => Set("currentPhoto", value);
    }

    public bool RandomWallpaperOnWin
    {
        get => Get("randomWallpaperOnWin", "false") == "true";
        set => Set("randomWallpaperOnWin", B(value));
    }

    public GameKind LastKind
    {
        get => GameKindInfo.FromRaw(Get("lastKind", "solitaire")) ?? GameKind.Solitaire;
        set => Set("lastKind", value.Raw());
    }

    // ------------------------------------------------------------ window (this PC only, not in backups)

    /// <summary>Last normal (not maximized) window position and size as "left,top,width,height".</summary>
    public Rect? WindowBounds
    {
        get
        {
            var parts = Get("windowBounds", "").Split(',');
            if (parts.Length != 4) return null;
            var n = new double[4];
            for (int i = 0; i < 4; i++)
                if (!double.TryParse(parts[i], NumberStyles.Float, CultureInfo.InvariantCulture, out n[i])) return null;
            return new Rect(n[0], n[1], n[2], n[3]);
        }
        set => Set("windowBounds", value is Rect r
            ? string.Join(",", new[] { r.X, r.Y, r.Width, r.Height }.Select(d => d.ToString("0.#", CultureInfo.InvariantCulture)))
            : "");
    }

    public bool WindowMaximized
    {
        get => Get("windowMaximized", "false") == "true";
        set => Set("windowMaximized", B(value));
    }

    /// <summary>True if the app was closed while a game was showing, so it reopens straight into that game.</summary>
    public bool ReopenInGame
    {
        get => Get("reopenInGame", "false") == "true";
        set => Set("reopenInGame", B(value));
    }

    // ------------------------------------------------------------ backup

    private static readonly string[] SharedKeys =
    {
        "volume", "drawCount", "spiderSuits", "cardStyle", "cardBack", "tapToMove", "autoMoveToFoundation",
        "wallpaperMode", "builtinWallpaper", "albumIdentifier", "albumTitle", "randomWallpaperOnWin", "lastKind",
    };

    public Dictionary<string, string> ExportValues()
    {
        var map = new Dictionary<string, string>
        {
            ["volume"] = Volume.ToString("0.###", CultureInfo.InvariantCulture),
            ["drawCount"] = DrawCount.ToString(CultureInfo.InvariantCulture),
            ["spiderSuits"] = SpiderSuits.ToString(CultureInfo.InvariantCulture),
            ["cardStyle"] = CardStyle.Raw(),
            ["cardBack"] = CardBack.Raw(),
            ["tapToMove"] = B(TapToMove),
            ["autoMoveToFoundation"] = B(AutoMoveToFoundation),
            ["wallpaperMode"] = Get("wallpaperMode", "builtin"),
            ["builtinWallpaper"] = BuiltinWallpaper,
            ["albumIdentifier"] = FolderPath,
            ["albumTitle"] = FolderTitle,
            ["randomWallpaperOnWin"] = B(RandomWallpaperOnWin),
            ["lastKind"] = LastKind.Raw(),
        };
        return map;
    }

    public void ImportValues(Dictionary<string, string> v)
    {
        foreach (var key in SharedKeys)
        {
            if (!v.TryGetValue(key, out var value)) continue;
            switch (key)
            {
                case "volume":
                    if (double.TryParse(value, NumberStyles.Float, CultureInfo.InvariantCulture, out var d)) Volume = d;
                    break;
                case "drawCount":
                    if (value == "1" || value == "3") DrawCount = int.Parse(value, CultureInfo.InvariantCulture);
                    break;
                case "spiderSuits":
                    if (value == "1" || value == "2" || value == "4") SpiderSuits = int.Parse(value, CultureInfo.InvariantCulture);
                    break;
                case "cardStyle":
                    if (CardStyleInfo.FromRaw(value) is CardStyle cs) CardStyle = cs;
                    break;
                case "cardBack":
                    if (CardBackInfo.FromRaw(value) is CardBack cb) CardBack = cb;
                    break;
                case "tapToMove":
                case "autoMoveToFoundation":
                case "randomWallpaperOnWin":
                    if (value == "true" || value == "false") Set(key, value);
                    break;
                case "wallpaperMode":
                    if (value == "builtin" || value == "photo" || value == "album") Set(key, value);
                    break;
                case "lastKind":
                    if (GameKindInfo.FromRaw(value) is GameKind k) LastKind = k;
                    break;
                default:
                    Set(key, value);
                    break;
            }
        }
    }
}
