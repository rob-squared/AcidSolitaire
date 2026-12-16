using System.Globalization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using AcidSolitaire.Data;
using AcidSolitaire.Game;
using AcidSolitaire.Model;

namespace AcidSolitaire.UI;

/// <summary>Every stat for each game, with a reset button.</summary>
public sealed class StatsWindow : Window
{
    private readonly GameController _game;
    private readonly ComboBox _kind = new() { Width = 150, Margin = new Thickness(0, 0, 0, 10), HorizontalAlignment = HorizontalAlignment.Left };
    private readonly Grid _grid = new();

    public StatsWindow(GameController game)
    {
        _game = game;
        Title = "Stats Details";
        Width = 380;
        Height = 600;
        WindowStartupLocation = WindowStartupLocation.CenterOwner;
        ShowInTaskbar = false;

        foreach (var k in GameKindInfo.All) _kind.Items.Add(k.ShortTitle());
        _kind.SelectedIndex = Array.IndexOf(GameKindInfo.All, game.Kind);
        _kind.SelectionChanged += (_, _) => Fill();

        _grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        _grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

        var reset = new Button { Content = "Reset Stats…", Padding = new Thickness(10, 4, 10, 4), Margin = new Thickness(0, 12, 0, 0), HorizontalAlignment = HorizontalAlignment.Left };
        reset.Click += (_, _) =>
        {
            var kind = SelectedKind;
            var answer = MessageBox.Show(this, $"Reset all {kind.ShortTitle()} stats? This can't be undone.", "Reset Stats",
                MessageBoxButton.OKCancel, MessageBoxImage.Warning);
            if (answer == MessageBoxResult.OK) { _game.Stats.Reset(kind); Fill(); }
        };

        var stack = new StackPanel { Margin = new Thickness(16) };
        stack.Children.Add(_kind);
        stack.Children.Add(_grid);
        stack.Children.Add(reset);
        Content = new ScrollViewer { Content = stack, VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
        Fill();
    }

    private GameKind SelectedKind => GameKindInfo.All[Math.Max(0, _kind.SelectedIndex)];

    private void Fill()
    {
        _grid.Children.Clear();
        _grid.RowDefinitions.Clear();
        var s = _game.Stats.Stats(SelectedKind);
        var rows = new List<(string, string)> { ("Win Percentage", string.Format(CultureInfo.CurrentCulture, "{0:0.00}%", s.WinPercentage)) };
        foreach (var (key, label) in GameStats.Fields)
            if (key != "todayStamp") rows.Add((label, s[key].ToString(CultureInfo.CurrentCulture)));

        for (int i = 0; i < rows.Count; i++)
        {
            _grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            var name = new TextBlock { Text = rows[i].Item1, Margin = new Thickness(0, 4, 12, 4) };
            var value = new TextBlock { Text = rows[i].Item2, Foreground = Brushes.DimGray, Margin = new Thickness(0, 4, 0, 4) };
            Grid.SetRow(name, i);
            Grid.SetRow(value, i);
            Grid.SetColumn(value, 1);
            _grid.Children.Add(name);
            _grid.Children.Add(value);
        }
    }
}
