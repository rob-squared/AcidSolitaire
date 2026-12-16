using System.Globalization;
using System.Text;
using System.Xml.Linq;
using AcidSolitaire.Model;

namespace AcidSolitaire.Data;

/// <summary>
/// Same XML format as the iPhone and Android apps, so a backup made on one restores on the others.
/// <code>
/// &lt;AcidSolitaireBackup version="1" created="..."&gt;
///   &lt;Settings&gt;&lt;Setting key="volume" value="0.8"/&gt;…&lt;/Settings&gt;
///   &lt;Stats&gt;&lt;Game kind="solitaire" played="12" won="9" …/&gt;…&lt;/Stats&gt;
///   &lt;Unfinished&gt;&lt;Game kind="solitaire" numbers="123,456"/&gt;…&lt;/Unfinished&gt;
///   &lt;SavedGames&gt;&lt;Game kind="solitaire"&gt;base64 JSON&lt;/Game&gt;…&lt;/SavedGames&gt;
/// &lt;/AcidSolitaireBackup&gt;
/// </code>
/// </summary>
public static class BackupXml
{
    private const string Root = "AcidSolitaireBackup";

    public sealed class RestoreException : Exception
    {
        public RestoreException(string message) : base(message) { }
    }

    public sealed record Restored(
        Dictionary<string, string> Settings,
        Dictionary<string, Dictionary<string, int>> Stats,
        Dictionary<string, List<int>> Unfinished,
        Dictionary<GameKind, string> Boards);

    public static string SuggestedFileName => $"AcidSolitaire Backup {DateTime.Now:yyyy-MM-dd}.xml";

    public static string Make(AppSettings settings, StatsStore stats, Dictionary<GameKind, string> savedBoards)
    {
        var settingsEl = new XElement("Settings",
            settings.ExportValues().OrderBy(kv => kv.Key, StringComparer.Ordinal)
                .Select(kv => new XElement("Setting", new XAttribute("key", kv.Key), new XAttribute("value", kv.Value))));

        var statsEl = new XElement("Stats",
            GameKindInfo.All.Select(k =>
            {
                var s = stats.Stats(k);
                var el = new XElement("Game", new XAttribute("kind", k.Raw()));
                foreach (var (key, _) in GameStats.Fields) el.Add(new XAttribute(key, s[key].ToString(CultureInfo.InvariantCulture)));
                return el;
            }));

        var unfinishedEl = new XElement("Unfinished",
            GameKindInfo.All.Select(k => new XElement("Game",
                new XAttribute("kind", k.Raw()),
                new XAttribute("numbers", string.Join(",", stats.Unfinished(k))))));

        var savedEl = new XElement("SavedGames",
            savedBoards.Select(kv => new XElement("Game",
                new XAttribute("kind", kv.Key.Raw()),
                Convert.ToBase64String(Encoding.UTF8.GetBytes(kv.Value)))));

        var doc = new XDocument(
            new XDeclaration("1.0", "UTF-8", null),
            new XElement(Root,
                new XAttribute("version", "1"),
                new XAttribute("created", DateTime.UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", CultureInfo.InvariantCulture)),
                settingsEl, statsEl, unfinishedEl, savedEl));

        var sb = new StringBuilder();
        using (var w = new Utf8StringWriter(sb)) doc.Save(w);
        return sb.ToString();
    }

    private sealed class Utf8StringWriter : StringWriter
    {
        public Utf8StringWriter(StringBuilder sb) : base(sb, CultureInfo.InvariantCulture) { }
        public override Encoding Encoding => Encoding.UTF8;
    }

    public static Restored Parse(string xml)
    {
        XDocument doc;
        try { doc = XDocument.Parse(xml); }
        catch { throw new RestoreException("The file couldn't be read as XML."); }
        var root = doc.Root;
        if (root == null || root.Name.LocalName != Root) throw new RestoreException("This isn't an AcidSolitaire backup file.");

        var settings = new Dictionary<string, string>();
        foreach (var s in root.Element("Settings")?.Elements("Setting") ?? Enumerable.Empty<XElement>())
        {
            var k = (string?)s.Attribute("key");
            var v = (string?)s.Attribute("value");
            if (k != null && v != null) settings[k] = v;
        }

        var stats = new Dictionary<string, Dictionary<string, int>>();
        foreach (var g in root.Element("Stats")?.Elements("Game") ?? Enumerable.Empty<XElement>())
        {
            var kind = (string?)g.Attribute("kind");
            if (GameKindInfo.FromRaw(kind) == null) continue;
            var values = new Dictionary<string, int>();
            foreach (var (key, _) in GameStats.Fields)
                if (int.TryParse((string?)g.Attribute(key), NumberStyles.Integer, CultureInfo.InvariantCulture, out var n)) values[key] = n;
            stats[kind!] = values;
        }

        var unfinished = new Dictionary<string, List<int>>();
        foreach (var g in root.Element("Unfinished")?.Elements("Game") ?? Enumerable.Empty<XElement>())
        {
            var kind = (string?)g.Attribute("kind");
            if (GameKindInfo.FromRaw(kind) == null) continue;
            unfinished[kind!] = ((string?)g.Attribute("numbers") ?? "")
                .Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
                .Select(x => int.TryParse(x, NumberStyles.Integer, CultureInfo.InvariantCulture, out var n) ? n : (int?)null)
                .Where(n => n != null).Select(n => n!.Value).ToList();
        }

        var boards = new Dictionary<GameKind, string>();
        foreach (var g in root.Element("SavedGames")?.Elements("Game") ?? Enumerable.Empty<XElement>())
        {
            if (GameKindInfo.FromRaw((string?)g.Attribute("kind")) is not GameKind kind) continue;
            try
            {
                var json = Encoding.UTF8.GetString(Convert.FromBase64String(g.Value.Trim()));
                if (BoardJson.Decode(json) != null) boards[kind] = json;
            }
            catch { /* skip bad entry */ }
        }

        return new Restored(settings, stats, unfinished, boards);
    }
}
