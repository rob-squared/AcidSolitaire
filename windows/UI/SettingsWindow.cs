using System.Globalization;
using System.Reflection;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using Microsoft.Win32;
using AcidSolitaire.Data;
using AcidSolitaire.Game;
using AcidSolitaire.Model;

namespace AcidSolitaire.UI;

/// <summary>The info-button window: stats, game selection, background, sound, general options, backup and about.</summary>
public sealed class SettingsWindow : Window
{
    private readonly GameController _game;
    private readonly StackPanel _stack = new() { Margin = new Thickness(16, 8, 16, 16) };

    private readonly TextBlock _won = Big(), _played = Big(), _percent = new() { FontSize = 56, FontWeight = FontWeights.Medium, HorizontalAlignment = HorizontalAlignment.Center };
    private readonly TextBlock _gameNumber = White(), _streak = White();
    private readonly ListBox _unfinished = new() { Height = 130 };
    private readonly Border _preview = new() { Height = 150, CornerRadius = new CornerRadius(10), Margin = new Thickness(0, 4, 0, 8) };
    private readonly TextBlock _sourceLabel = new() { Foreground = Brushes.DimGray, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 4, 0, 0) };
    private readonly TextBlock _volumeLabel = new() { Width = 56, TextAlignment = TextAlignment.Right, VerticalAlignment = VerticalAlignment.Center };
    private readonly Slider _volume = new() { Minimum = 0, Maximum = 1, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(8, 0, 8, 0) };
    private readonly Button _muteButton = new() { Width = 40, FontSize = 16, FontFamily = new FontFamily("Segoe UI Emoji") };
    private readonly List<(RadioButton Radio, string Id)> _builtinRadios = new();
    private readonly StackPanel _cardPreview = new() { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 6, 0, 0) };
    private double _volumeBeforeMute = 0.8;
    private bool _refreshing;

    public SettingsWindow(GameController game)
    {
        _game = game;
        Title = game.Kind.Title();
        Width = 480;
        Height = 820;
        MinWidth = 400;
        WindowStartupLocation = WindowStartupLocation.CenterOwner;
        ShowInTaskbar = false;

        var done = new Button { Content = "Done", Width = 90, IsCancel = true, IsDefault = true, Margin = new Thickness(8), HorizontalAlignment = HorizontalAlignment.Right };
        done.Click += (_, _) => Close();
        var dock = new DockPanel();
        DockPanel.SetDock(done, Dock.Bottom);
        dock.Children.Add(done);
        dock.Children.Add(new ScrollViewer { Content = _stack, VerticalScrollBarVisibility = ScrollBarVisibility.Auto });
        Content = dock;

        BuildStats();
        BuildGames();
        BuildBackground();
        BuildSound();
        BuildGeneral();
        BuildBackup();
        BuildAbout();
        Refresh();

        _game.Wallpaper.Changed += Refresh;
        Closed += (_, _) => _game.Wallpaper.Changed -= Refresh;
    }

    // ------------------------------------------------------------ helpers

    private static TextBlock Big() => new() { FontSize = 20 };
    private static TextBlock White() => new() { Foreground = Brushes.White, FontWeight = FontWeights.SemiBold };

    private void Header(string text) => _stack.Children.Add(new TextBlock
    {
        Text = text.ToUpperInvariant(),
        FontSize = 12,
        FontWeight = FontWeights.SemiBold,
        Foreground = new SolidColorBrush(Color.FromRgb(0x2B, 0x57, 0x9A)),
        Margin = new Thickness(0, 18, 0, 6),
    });

    private void Note(string text) => _stack.Children.Add(new TextBlock
    {
        Text = text,
        FontSize = 11.5,
        Foreground = Brushes.DimGray,
        TextWrapping = TextWrapping.Wrap,
        Margin = new Thickness(0, 4, 0, 0),
    });

    private static Button Btn(string text, Action onClick)
    {
        var b = new Button { Content = text, Padding = new Thickness(10, 4, 10, 4), Margin = new Thickness(0, 0, 6, 0) };
        b.Click += (_, _) => onClick();
        return b;
    }

    private static StackPanel Row(params UIElement[] children)
    {
        var p = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 3, 0, 3) };
        foreach (var c in children) p.Children.Add(c);
        return p;
    }

    private static StackPanel Radios<T>(string group, IEnumerable<(T Value, string Label)> options, T selected, Action<T> onSelect)
    {
        var p = new StackPanel { Orientation = Orientation.Horizontal, Margin = new Thickness(0, 3, 0, 3) };
        foreach (var (value, label) in options)
        {
            var r = new RadioButton
            {
                Content = label,
                GroupName = group,
                IsChecked = EqualityComparer<T>.Default.Equals(value, selected),
                Margin = new Thickness(0, 0, 16, 0),
            };
            var v = value;
            r.Checked += (_, _) => onSelect(v);
            p.Children.Add(r);
        }
        return p;
    }

    private static TextBlock Label(string text) => new() { Text = text, Margin = new Thickness(0, 6, 0, 0) };

    // ------------------------------------------------------------ stats

    private void BuildStats()
    {
        Header("Stats");
        var gray = new SolidColorBrush(Color.FromRgb(140, 140, 140));
        foreach (var t in new[] { _won, _played, _percent }) t.Foreground = gray;

        var grid = new Grid();
        grid.ColumnDefinitions.Add(new ColumnDefinition());
        grid.ColumnDefinitions.Add(new ColumnDefinition());
        var left = new StackPanel();
        left.Children.Add(new TextBlock { Text = "Won", FontSize = 20, Foreground = gray });
        left.Children.Add(_won);
        var right = new StackPanel { HorizontalAlignment = HorizontalAlignment.Right };
        right.Children.Add(new TextBlock { Text = "Played", FontSize = 20, Foreground = gray, HorizontalAlignment = HorizontalAlignment.Right });
        _played.HorizontalAlignment = HorizontalAlignment.Right;
        right.Children.Add(_played);
        Grid.SetColumn(right, 1);
        grid.Children.Add(left);
        grid.Children.Add(right);

        var inner = new StackPanel();
        inner.Children.Add(grid);
        inner.Children.Add(new TextBlock { Text = "Win Percentage", FontSize = 20, Foreground = gray, HorizontalAlignment = HorizontalAlignment.Center });
        inner.Children.Add(_percent);

        // The original yellow and orange box art, stretched like the iPhone version (same look on every platform).
        var card = NineSlice.Wrap(inner, Sprites.Get("box_yellow"), 24, 24, 24, 24, new Thickness(18, 10, 18, 10));
        card.MinHeight = 190;
        _stack.Children.Add(card);

        var bar = new Grid();
        bar.ColumnDefinitions.Add(new ColumnDefinition());
        bar.ColumnDefinitions.Add(new ColumnDefinition());
        var gl = new StackPanel();
        gl.Children.Add(White("Game #"));
        gl.Children.Add(_gameNumber);
        var gr = new StackPanel { HorizontalAlignment = HorizontalAlignment.Right };
        gr.Children.Add(White("Win Streak"));
        _streak.HorizontalAlignment = HorizontalAlignment.Right;
        gr.Children.Add(_streak);
        Grid.SetColumn(gr, 1);
        bar.Children.Add(gl);
        bar.Children.Add(gr);
        var barBox = NineSlice.Wrap(bar, Sprites.Get("box_orange"), 18, 14, 18, 14, new Thickness(16, 8, 16, 8));
        barBox.MinHeight = 56;
        barBox.Margin = new Thickness(0, 6, 0, 6);
        _stack.Children.Add(barBox);

        _stack.Children.Add(Row(Btn("Stats Details…", () => new StatsWindow(_game) { Owner = this }.ShowDialog())));
    }

    private static TextBlock White(string text)
    {
        var t = White();
        t.Text = text;
        return t;
    }

    // ------------------------------------------------------------ games

    private void BuildGames()
    {
        Header("Games");
        _stack.Children.Add(Label("Select game style, or play a specific game number"));
        var kindBox = new ComboBox { Width = 130, Margin = new Thickness(0, 0, 6, 0) };
        foreach (var k in GameKindInfo.All) kindBox.Items.Add(k.ShortTitle());
        kindBox.SelectedIndex = Array.IndexOf(GameKindInfo.All, _game.Kind);
        GameKind SelectedKind() => GameKindInfo.All[Math.Max(0, kindBox.SelectedIndex)];

        void Play(int? number)
        {
            var kind = SelectedKind();
            if (kind != _game.Kind) _game.SwitchTo(kind);
            _game.NewGame(number);
            Close();
        }

        _stack.Children.Add(Row(kindBox, Btn("Play a Random Game", () => Play(null))));
        var numberBox = new TextBox { Width = 130, Margin = new Thickness(0, 0, 6, 0), VerticalContentAlignment = VerticalAlignment.Center };
        var playNumber = Btn("Play Game #", () =>
        {
            if (int.TryParse(numberBox.Text.Trim(), NumberStyles.Integer, CultureInfo.InvariantCulture, out var n) && n > 0) Play(n);
            else MessageBox.Show(this, "Type a game number first.", "Select Game");
        });
        _stack.Children.Add(Row(numberBox, playNumber));
        Note("The same number deals the same cards on Windows, iPhone and Android.");

        _stack.Children.Add(Label("Unfinished Games — replay lost games to boost win percentage"));
        _stack.Children.Add(_unfinished);
        _unfinished.MouseDoubleClick += (_, _) => PlayUnfinished();
        _stack.Children.Add(Row(
            Btn("Play Selected", PlayUnfinished),
            Btn("Remove", () =>
            {
                if (_unfinished.SelectedItem is ListBoxItem { Tag: int n }) _game.Stats.RemoveUnfinished(_game.Kind, n);
                Refresh();
            }),
            Btn("Clear All", () =>
            {
                _game.Stats.ClearUnfinished(_game.Kind);
                Refresh();
            })));
    }

    private void PlayUnfinished()
    {
        if (_unfinished.SelectedItem is not ListBoxItem { Tag: int n }) return;
        if (!(n == _game.Board.GameNumber && !_game.Board.Finished)) _game.NewGame(n);
        Close();
    }

    // ------------------------------------------------------------ background

    private void BuildBackground()
    {
        Header("Background Image");
        _stack.Children.Add(_preview);
        foreach (var w in BuiltinWallpaper.All)
        {
            var thumb = new System.Windows.Controls.Image { Source = Sprites.Get(w.ImageName), Width = 36, Height = 36, Stretch = Stretch.UniformToFill, Margin = new Thickness(0, 0, 8, 0) };
            var content = new StackPanel { Orientation = Orientation.Horizontal };
            content.Children.Add(thumb);
            content.Children.Add(new TextBlock { Text = w.Title, VerticalAlignment = VerticalAlignment.Center });
            var r = new RadioButton { Content = content, GroupName = "wall", VerticalContentAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 2, 0, 2) };
            var id = w.Id;
            r.Checked += (_, _) => { if (!_refreshing) _game.Wallpaper.UseBuiltin(id); };
            _builtinRadios.Add((r, id));
            _stack.Children.Add(r);
        }

        _stack.Children.Add(Row(
            Btn("Choose a Picture…", ChoosePicture),
            Btn("Choose a Folder…", ChooseFolder)));
        _stack.Children.Add(_sourceLabel);

        var random = new CheckBox { Content = "New random background each time you win", IsChecked = _game.Settings.RandomWallpaperOnWin, Margin = new Thickness(0, 8, 0, 4) };
        random.Checked += (_, _) => _game.Settings.RandomWallpaperOnWin = true;
        random.Unchecked += (_, _) => _game.Settings.RandomWallpaperOnWin = false;
        _stack.Children.Add(random);
        _stack.Children.Add(Row(Btn("Shuffle Now", () => _game.Wallpaper.Shuffle())));
        Note("Choose a folder and the background is picked at random from the pictures in it (sub-folders included).");
    }

    private void ChoosePicture()
    {
        var dlg = new OpenFileDialog
        {
            Title = "Choose a Background Picture",
            Filter = "Pictures|*.jpg;*.jpeg;*.png;*.bmp;*.gif;*.tif;*.tiff;*.jfif;*.webp|All files|*.*",
        };
        if (dlg.ShowDialog(this) != true) return;
        if (!_game.Wallpaper.UsePhoto(dlg.FileName))
            MessageBox.Show(this, "That picture couldn't be opened.", "Background");
    }

    private void ChooseFolder()
    {
        var dlg = new OpenFolderDialog { Title = "Choose a Folder of Pictures" };
        if (Directory.Exists(_game.Settings.FolderPath)) dlg.InitialDirectory = _game.Settings.FolderPath;
        if (dlg.ShowDialog(this) != true) return;
        int count = _game.Wallpaper.UseFolder(dlg.FolderName);
        if (count == 0) MessageBox.Show(this, "No pictures were found in that folder.", "Background");
    }

    // ------------------------------------------------------------ sound

    private void BuildSound()
    {
        Header("Game Sound");
        _volume.Value = _game.Settings.Volume;
        _volume.ValueChanged += (_, e) =>
        {
            if (_refreshing) return;
            _game.Settings.Volume = e.NewValue;
            UpdateVolumeLabel();
        };
        _volume.PreviewMouseLeftButtonUp += (_, _) => _game.Sound.Play(SoundEffect.Foundation);
        _muteButton.Click += (_, _) =>
        {
            if (_game.Settings.Volume > 0.005)
            {
                _volumeBeforeMute = _game.Settings.Volume;
                _game.Settings.Volume = 0;
            }
            else
            {
                _game.Settings.Volume = Math.Max(_volumeBeforeMute, 0.2);
                _game.Sound.Play(SoundEffect.Tick);
            }
            _refreshing = true;
            _volume.Value = _game.Settings.Volume;
            _refreshing = false;
            UpdateVolumeLabel();
        };
        var grid = new DockPanel();
        DockPanel.SetDock(_muteButton, Dock.Left);
        DockPanel.SetDock(_volumeLabel, Dock.Right);
        grid.Children.Add(_muteButton);
        grid.Children.Add(_volumeLabel);
        grid.Children.Add(_volume);
        _stack.Children.Add(grid);
        UpdateVolumeLabel();
    }

    private void UpdateVolumeLabel()
    {
        double v = _game.Settings.Volume;
        _volumeLabel.Text = v < 0.005 ? "Muted" : $"{(int)Math.Round(v * 100)}%";
        _muteButton.Content = v < 0.005 ? "🔇" : "🔊";
        _muteButton.ToolTip = v < 0.005 ? "Unmute" : "Mute";
    }

    // ------------------------------------------------------------ general

    private void BuildGeneral()
    {
        var s = _game.Settings;
        Header("General");
        _stack.Children.Add(Label("Solitaire draw"));
        _stack.Children.Add(Radios("draw", new[] { (1, "Draw 1"), (3, "Draw 3") }, s.DrawCount, v => s.DrawCount = v));
        _stack.Children.Add(Label("Spider suits"));
        _stack.Children.Add(Radios("suits", new[] { (1, "1 Suit"), (2, "2 Suits"), (4, "4 Suits") }, s.SpiderSuits, v => s.SpiderSuits = v));
        Note("Rule changes apply to your next new game.");

        _stack.Children.Add(Label("Card style"));
        _stack.Children.Add(Radios("style", new[] { (CardStyle.Standard, CardStyle.Standard.Title()), (CardStyle.Simple, CardStyle.Simple.Title()) },
            s.CardStyle, v => { s.CardStyle = v; UpdateCardPreview(); }));
        _stack.Children.Add(_cardPreview);
        UpdateCardPreview();

        var tap = new CheckBox { Content = "Click a card to move it automatically", IsChecked = s.TapToMove, Margin = new Thickness(0, 10, 0, 2) };
        tap.Checked += (_, _) => s.TapToMove = true;
        tap.Unchecked += (_, _) => s.TapToMove = false;
        _stack.Children.Add(tap);
        var auto = new CheckBox { Content = "Auto-move cards to the foundation", IsChecked = s.AutoMoveToFoundation, Margin = new Thickness(0, 2, 0, 2) };
        auto.Checked += (_, _) => s.AutoMoveToFoundation = true;
        auto.Unchecked += (_, _) => s.AutoMoveToFoundation = false;
        _stack.Children.Add(auto);
        Note("You can drag cards back off the foundation piles. A card you drag off stays where you put it and won't be auto-moved back.");
    }

    private void UpdateCardPreview()
    {
        _cardPreview.Children.Clear();
        var samples = new[]
        {
            new Card(0, Suit.Spades, 1, true), new Card(1, Suit.Hearts, 12, true),
            new Card(2, Suit.Diamonds, 10, true), new Card(3, Suit.Clubs, 7, true),
        };
        foreach (var c in samples)
            _cardPreview.Children.Add(CardImage(c.ImageName(_game.Settings.CardStyle)));
        _cardPreview.Children.Add(CardImage("card_back"));
    }

    private static UIElement CardImage(string name)
    {
        var img = new System.Windows.Controls.Image { Source = Sprites.Get(name), Width = 54, Height = 75, Stretch = Stretch.Fill, Margin = new Thickness(0, 0, 6, 0) };
        RenderOptions.SetBitmapScalingMode(img, BitmapScalingMode.HighQuality);
        return img;
    }

    // ------------------------------------------------------------ backup

    private void BuildBackup()
    {
        Header("Backup & Restore");
        _stack.Children.Add(Row(Btn("Export Backup (XML)…", Export), Btn("Restore from Backup…", Restore)));
        Note("Saves your settings, stats, unfinished game list and games in progress to an XML file. Backups also work with the iPhone and Android versions.");
    }

    private void Export()
    {
        var dlg = new SaveFileDialog
        {
            Title = "Export Backup",
            FileName = BackupXml.SuggestedFileName,
            Filter = "XML backup|*.xml",
            DefaultExt = ".xml",
        };
        if (dlg.ShowDialog(this) != true) return;
        try
        {
            File.WriteAllText(dlg.FileName, _game.MakeBackup(), new System.Text.UTF8Encoding(false));
            MessageBox.Show(this, "Backup saved.", "Backup");
        }
        catch (Exception ex)
        {
            MessageBox.Show(this, ex.Message, "Backup");
        }
    }

    private void Restore()
    {
        var dlg = new OpenFileDialog { Title = "Restore from Backup", Filter = "XML backup|*.xml|All files|*.*" };
        if (dlg.ShowDialog(this) != true) return;
        var answer = MessageBox.Show(this, "Replace your current settings, stats and saved games with this backup?",
            "Restore Backup", MessageBoxButton.OKCancel, MessageBoxImage.Question);
        if (answer != MessageBoxResult.OK) return;
        try
        {
            _game.RestoreBackup(File.ReadAllText(dlg.FileName));
            MessageBox.Show(this, "Backup restored.", "Restore");
            Close();
        }
        catch (Exception ex)
        {
            MessageBox.Show(this, ex.Message, "Restore");
        }
    }

    // ------------------------------------------------------------ about

    private void BuildAbout()
    {
        Header("About");
        var row = new StackPanel { Orientation = Orientation.Horizontal };
        row.Children.Add(new System.Windows.Controls.Image { Source = Sprites.Get("logo_solitaire"), Width = 64, Height = 64, Margin = new Thickness(0, 0, 12, 0) });
        var text = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
        text.Children.Add(new TextBlock { Text = "AcidSolitaire Collection", FontSize = 16, FontWeight = FontWeights.SemiBold });
        var version = Assembly.GetExecutingAssembly().GetName().Version;
        text.Children.Add(new TextBlock { Text = $"Version {version?.ToString(2) ?? ""}", Foreground = Brushes.DimGray });
        var privacy = new System.Windows.Documents.Hyperlink(new System.Windows.Documents.Run("Privacy Policy"))
        {
            NavigateUri = new Uri("https://sites.google.com/rob-squared.com/acidsolitaire/home"),
        };
        privacy.RequestNavigate += (_, e) =>
        {
            System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(e.Uri.AbsoluteUri) { UseShellExecute = true });
            e.Handled = true;
        };
        text.Children.Add(new TextBlock(privacy) { Margin = new Thickness(0, 2, 0, 0) });
        row.Children.Add(text);
        _stack.Children.Add(row);

        string legal = "";
        try
        {
            using var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("legal.txt");
            if (stream != null) legal = new StreamReader(stream).ReadToEnd();
        }
        catch { }
        _stack.Children.Add(new TextBlock { Text = legal, TextWrapping = TextWrapping.Wrap, Foreground = Brushes.DimGray, FontSize = 11.5, Margin = new Thickness(0, 8, 0, 0) });

        // Full-width "How to Play" button under About.
        var label = new StackPanel { Orientation = Orientation.Horizontal };
        label.Children.Add(new System.Windows.Controls.Image { Source = Sprites.Get("icon_help"), Width = 28, Height = 28, Margin = new Thickness(0, 0, 10, 0) });
        label.Children.Add(new TextBlock { Text = "How to Play", FontSize = 14, VerticalAlignment = VerticalAlignment.Center });
        var help = new Button
        {
            Content = label,
            HorizontalAlignment = HorizontalAlignment.Stretch,
            HorizontalContentAlignment = HorizontalAlignment.Left,
            Padding = new Thickness(10, 6, 10, 6),
            Margin = new Thickness(0, 14, 0, 0),
        };
        help.Click += (_, _) => new HelpWindow { Owner = this }.ShowDialog();
        _stack.Children.Add(help);
    }

    // ------------------------------------------------------------ refresh

    private void Refresh()
    {
        _refreshing = true;
        var s = _game.Stats.Stats(_game.Kind);
        _won.Text = s.Won.ToString(CultureInfo.CurrentCulture);
        _played.Text = s.Played.ToString(CultureInfo.CurrentCulture);
        _percent.Text = $"{(int)s.WinPercentage}%";
        _gameNumber.Text = $"{_game.Kind.NumberPrefix()}{_game.Board.GameNumber}";
        _streak.Text = s["currentWinStreak"].ToString(CultureInfo.CurrentCulture);

        _unfinished.Items.Clear();
        foreach (var n in _game.Stats.Unfinished(_game.Kind))
        {
            bool inProgress = n == _game.Board.GameNumber && !_game.Board.Finished;
            _unfinished.Items.Add(new ListBoxItem
            {
                Content = $"Game #{_game.Kind.NumberPrefix()}{n}" + (inProgress ? "   (in progress)" : ""),
                Tag = n,
            });
        }

        _preview.Background = MainWindow.WallpaperBrush(_game);
        var settings = _game.Settings;
        foreach (var (radio, id) in _builtinRadios)
            radio.IsChecked = settings.WallpaperMode == WallpaperMode.Builtin && settings.BuiltinWallpaper == id;
        _sourceLabel.Text = settings.WallpaperMode switch
        {
            WallpaperMode.Folder => $"Using folder: {settings.FolderPath}",
            WallpaperMode.Photo => $"Using picture: {Path.GetFileName(settings.CurrentPhoto)}",
            _ => "Using a built-in background.",
        };
        _refreshing = false;
    }
}
