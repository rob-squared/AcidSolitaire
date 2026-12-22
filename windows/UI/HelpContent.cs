using System.Reflection;
using System.Text.Json;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace AcidSolitaire.UI;

/// <summary>"How to Play": the rules of Klondike, Spider and Freecell, from help.json (the same text every platform shows).
/// The settings panel shows it in place of its page, with a Back button.</summary>
public static class HelpContent
{
    public static UIElement Build()
    {
        var stack = new StackPanel();
        foreach (var block in Load())
        {
            if (block.TryGetProperty("h", out var h))
            {
                var head = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, stack.Children.Count == 0 ? 4 : 18, 0, 6) };
                if (block.TryGetProperty("game", out var game))
                    head.Children.Add(new Image { Source = Sprites.Get("logo_" + game.GetString()), Width = 44, Height = 44, Margin = new Thickness(0, 0, 12, 0) });
                head.Children.Add(new TextBlock { Text = h.GetString(), FontSize = 16, FontWeight = FontWeights.SemiBold, VerticalAlignment = VerticalAlignment.Center });
                stack.Children.Add(head);
            }
            else if (block.TryGetProperty("p", out var p))
            {
                stack.Children.Add(new TextBlock { Text = p.GetString(), TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 3, 0, 3) });
            }
            else if (block.TryGetProperty("li", out var li))
            {
                var row = new DockPanel { Margin = new Thickness(4, 3, 0, 3) };
                var dot = new TextBlock { Text = "•", Margin = new Thickness(0, 0, 8, 0) };
                DockPanel.SetDock(dot, Dock.Left);
                row.Children.Add(dot);
                row.Children.Add(new TextBlock { Text = li.GetString(), TextWrapping = TextWrapping.Wrap });
                stack.Children.Add(row);
            }
        }
        return stack;
    }

    private static List<JsonElement> Load()
    {
        try
        {
            using var s = Assembly.GetExecutingAssembly().GetManifestResourceStream("help.json");
            if (s == null) return new();
            using var doc = JsonDocument.Parse(s);
            return doc.RootElement.EnumerateArray().Select(e => e.Clone()).ToList();
        }
        catch { return new(); }
    }
}
