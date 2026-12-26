using System.Globalization;
using System.Reflection;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Effects;
using Microsoft.Win32;
using AcidSolitaire.Data;
using AcidSolitaire.Game;
using AcidSolitaire.Model;

namespace AcidSolitaire.UI;

/// <summary>
/// Settings: a panel inside the game window (most of its height, centred over the dimmed game) holding one
/// long scrolling page. It is laid out the same as the Mac version (MacSettingsPanel.swift): same sections
/// in the same order, same sizes, colours and spacing. Done, Esc or a click on the dimmed game closes it.
/// </summary>
public sealed class SettingsPanel : Grid
{
    // Shared look (the Mac uses the same values)
    private static readonly Brush PageBg = Frozen(Color.FromRgb(0xF2, 0xF2, 0xF7));
    private static readonly Brush SeparatorBrush = Frozen(Color.FromRgb(0xE5, 0xE5, 0xEA));
    private static readonly Brush Secondary = Frozen(Color.FromRgb(0x6D, 0x6D, 0x72));
    private static readonly Brush Blue = Frozen(Color.FromRgb(0x00, 0x7A, 0xFF));
    private static readonly Brush Red = Frozen(Color.FromRgb(0xFF, 0x3B, 0x30));
    private static readonly Brush SwitchOn = Frozen(Color.FromRgb(0x34, 0xC7, 0x59));
    private static readonly Brush SwitchOff = Frozen(Color.FromRgb(0xE3, 0xE3, 0xE8));
    private static readonly Brush Chevron = Frozen(Color.FromRgb(0xB3, 0xB3, 0xB3));
    private const double BodySize = 13, MaxWidth = 500, HeightShare = 0.92;

    private static Brush Frozen(Color c) { var b = new SolidColorBrush(c); b.Freeze(); return b; }

    public event Action? Closed;

    private readonly GameController _game;
    private readonly Border _panel = new();
    private readonly ScrollViewer _scroll = new() { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled };
    private readonly StackPanel _page = new() { Margin = new Thickness(16, 0, 16, 24) };
    private readonly TextBlock _title = new() { FontSize = 14, FontWeight = FontWeights.SemiBold, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
    private readonly Button _back;
    private double _pageOffset;

    // live parts
    private readonly TextBlock _won = Big(), _played = Big(), _percent = new() { FontSize = 56, FontWeight = FontWeights.Medium, HorizontalAlignment = HorizontalAlignment.Center };
    private readonly TextBlock _gameNumber = White(), _streak = White();
    private readonly StackPanel _statsDetail = new() { Visibility = Visibility.Collapsed };
    private readonly TextBlock _statsChevron = ChevronText();
    private GameKind _detailKind;
    private readonly StackPanel _unfinished = new();
    private bool _showAllUnfinished;
    private readonly Border _preview = new() { Height = 150, CornerRadius = new CornerRadius(10) };
    private readonly List<(Border Frame, string Id)> _tiles = new();
    private readonly TextBlock _sourceLabel = new() { Foreground = Secondary, TextWrapping = TextWrapping.Wrap };
    private readonly Slider _volume = new() { Minimum = 0, Maximum = 1, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(10, 0, 10, 0) };
    private readonly TextBlock _volumeLabel = new() { Width = 50, TextAlignment = TextAlignment.Right, VerticalAlignment = VerticalAlignment.Center, Foreground = Secondary };
    private readonly TextBlock _muteIcon = new() { FontFamily = new FontFamily("Segoe MDL2 Assets"), FontSize = 16, Foreground = Blue, Width = 24, VerticalAlignment = VerticalAlignment.Center };
    private readonly StackPanel _cardSamples = new() { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Center };
    private double _volumeBeforeMute = 0.8;
    private bool _refreshing;

    public SettingsPanel(GameController game)
    {
        _game = game;
        _detailKind = game.Kind;
        TextElement_SetFont(this);

        // dimmed game behind; clicking it closes
        var dim = new Border { Background = new SolidColorBrush(Color.FromArgb(102, 0, 0, 0)) };
        dim.MouseLeftButtonDown += (_, e) => { Close(); e.Handled = true; };
        Children.Add(dim);

        // top bar: title in the middle, Back (help page only) on the left, Done on the right
        _back = TextButton("‹ Back", Blue, ShowPage, 14);
        _back.HorizontalAlignment = HorizontalAlignment.Left;
        _back.Visibility = Visibility.Collapsed;
        var done = TextButton("Done", Blue, Close, 14, bold: true);
        done.HorizontalAlignment = HorizontalAlignment.Right;
        var bar = new Grid { Height = 50, Background = new SolidColorBrush(Color.FromArgb(240, 255, 255, 255)) };
        var barInner = new Grid { Margin = new Thickness(16, 0, 16, 0) };
        barInner.Children.Add(_title);
        barInner.Children.Add(_back);
        barInner.Children.Add(done);
        bar.Children.Add(barInner);
        var barLine = new Border { Height = 1, Background = new SolidColorBrush(Color.FromRgb(0xD1, 0xD1, 0xD6)) };

        var dock = new DockPanel();
        DockPanel.SetDock(bar, Dock.Top);
        DockPanel.SetDock(barLine, Dock.Top);
        dock.Children.Add(bar);
        dock.Children.Add(barLine);
        dock.Children.Add(_scroll);

        _panel.Background = PageBg;
        _panel.CornerRadius = new CornerRadius(14);
        _panel.HorizontalAlignment = HorizontalAlignment.Center;
        _panel.VerticalAlignment = VerticalAlignment.Center;
        _panel.Effect = new DropShadowEffect { BlurRadius = 30, ShadowDepth = 8, Direction = 270, Opacity = 0.35 };
        _panel.Child = dock;
        _panel.MouseLeftButtonDown += (_, e) => e.Handled = true;   // clicks inside don't reach the dim layer
        Children.Add(_panel);

        SizeChanged += (_, _) => Fit();
        _panel.SizeChanged += (_, _) => ClipPanel(dock);

        BuildPage();
        ShowPage();
        Refresh();
        _game.Wallpaper.Changed += Refresh;
        Unloaded += (_, _) => _game.Wallpaper.Changed -= Refresh;

        Opacity = 0;
        Loaded += (_, _) => BeginAnimation(OpacityProperty, new DoubleAnimation(1, TimeSpan.FromMilliseconds(150)));
    }

    private static void TextElement_SetFont(DependencyObject o)
    {
        System.Windows.Documents.TextElement.SetFontSize(o, BodySize);
        System.Windows.Documents.TextElement.SetFontFamily(o, new FontFamily("Segoe UI"));
        System.Windows.Documents.TextElement.SetForeground(o, Brushes.Black);
    }

    private void Fit()
    {
        _panel.Width = Math.Max(280, Math.Min(MaxWidth, ActualWidth - 24));
        _panel.Height = Math.Max(240, ActualHeight * HeightShare);
    }

    private void ClipPanel(FrameworkElement content)
    {
        content.Clip = new RectangleGeometry(new Rect(0, 0, _panel.ActualWidth, _panel.ActualHeight), 14, 14);
    }

    public void Close()
    {
        var fade = new DoubleAnimation(0, TimeSpan.FromMilliseconds(150));
        fade.Completed += (_, _) => Closed?.Invoke();
        BeginAnimation(OpacityProperty, fade);
    }

    /// <summary>Esc closes the help page first, then the panel.</summary>
    public void HandleEscape()
    {
        if (_back.Visibility == Visibility.Visible) ShowPage(); else Close();
    }

    private Window? Owner => Window.GetWindow(this);

    // ------------------------------------------------------------ page / help switching

    private void ShowPage()
    {
        _title.Text = _game.Kind.Title();
        _back.Visibility = Visibility.Collapsed;
        _scroll.Content = _page;
        _scroll.UpdateLayout();
        _scroll.ScrollToVerticalOffset(_pageOffset);
    }

    private void ShowHelp()
    {
        _pageOffset = _scroll.VerticalOffset;
        _title.Text = "How to Play";
        _back.Visibility = Visibility.Visible;
        var help = new Border
        {
            Background = Brushes.White, CornerRadius = new CornerRadius(10), Padding = new Thickness(16),
            Margin = new Thickness(16, 12, 16, 24), Child = HelpContent.Build(),
        };
        _scroll.Content = help;
        _scroll.ScrollToTop();
    }

    // ------------------------------------------------------------ the page

    private void BuildPage()
    {
        // STATS
        SectionHeader("Stats");
        _page.Children.Add(StatsCard());
        var statsHeader = new DockPanel { Cursor = Cursors.Hand, Background = Brushes.Transparent };
        DockPanel.SetDock(_statsChevron, Dock.Right);
        statsHeader.Children.Add(_statsChevron);
        statsHeader.Children.Add(new TextBlock { Text = "Stats Details", VerticalAlignment = VerticalAlignment.Center });
        var statsHeaderRow = RowBox(statsHeader);
        statsHeaderRow.MouseLeftButtonUp += (_, _) => ToggleStatsDetails();
        var statsGroup = Group(statsHeaderRow, _statsDetail);
        statsGroup.Margin = new Thickness(0, 10, 0, 0);
        _page.Children.Add(statsGroup);

        // GAMES
        SectionHeader("Games");
        var pickKind = _game.Kind;
        var randomLink = TextButton("", Blue, () => Play(pickKind, null));
        void SetRandomText() => randomLink.Content = $"Play a Random {pickKind.ShortTitle()} Game";
        SetRandomText();
        var kinds = Segmented(GameKindInfo.All.Select(k => (k, k.ShortTitle())), pickKind, k => { pickKind = k; SetRandomText(); }, null);
        var number = new TextBox { Width = 140, Padding = new Thickness(4, 3, 4, 3), VerticalContentAlignment = VerticalAlignment.Center, FontSize = BodySize };
        var playNumber = TextButton("Play Game #…", Blue, () =>
        {
            if (int.TryParse(number.Text.Trim(), NumberStyles.Integer, CultureInfo.InvariantCulture, out var n) && n > 0) Play(pickKind, n);
        });
        playNumber.IsEnabled = false;
        playNumber.Margin = new Thickness(10, 0, 0, 0);
        number.TextChanged += (_, _) =>
        {
            var t = number.Text.Trim();
            bool ok = int.TryParse(t, NumberStyles.Integer, CultureInfo.InvariantCulture, out var n) && n > 0;
            playNumber.IsEnabled = ok;
            playNumber.Content = $"Play Game #{(t.Length == 0 ? "…" : t)}";
        };
        number.KeyDown += (_, e) => { if (e.Key == Key.Enter && playNumber.IsEnabled) playNumber.RaiseEvent(new RoutedEventArgs(ButtonBase.ClickEvent)); };
        var numberRow = new StackPanel { Orientation = Orientation.Horizontal };
        numberRow.Children.Add(number);
        numberRow.Children.Add(playNumber);
        _page.Children.Add(Group(RowBox(kinds), RowBox(randomLink), RowBox(numberRow)));
        Footnote("The same number always deals the same cards on Windows, the Mac, iPhone, Android and the web.");

        // UNFINISHED GAMES
        SectionHeader("Unfinished Games");
        _page.Children.Add(Group(_unfinished));
        Footnote("Replay lost games to boost your win percentage.");

        // BACKGROUND IMAGE
        SectionHeader("Background Image");
        _page.Children.Add(_preview);
        var tiles = new UniformGrid { Rows = 1, Columns = BuiltinWallpaper.All.Length };
        foreach (var w in BuiltinWallpaper.All)
        {
            var img = new System.Windows.Controls.Image { Source = Sprites.Get(w.ImageName), Stretch = Stretch.UniformToFill, Width = 64, Height = 64 };
            RenderOptions.SetBitmapScalingMode(img, BitmapScalingMode.HighQuality);
            var frame = new Border
            {
                Width = 64, Height = 64, CornerRadius = new CornerRadius(8), BorderThickness = new Thickness(3),
                Child = new Border { CornerRadius = new CornerRadius(6), ClipToBounds = true, Child = img },
            };
            frame.Loaded += (_, _) => ((Border)frame.Child).Clip = new RectangleGeometry(new Rect(0, 0, 58, 58), 6, 6);
            var tile = new StackPanel { Cursor = Cursors.Hand, Background = Brushes.Transparent };
            tile.Children.Add(frame);
            tile.Children.Add(new TextBlock { Text = w.Title, FontSize = 11, TextAlignment = TextAlignment.Center, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(2, 4, 2, 0) });
            var id = w.Id;
            tile.MouseLeftButtonUp += (_, _) => _game.Wallpaper.UseBuiltin(id);
            _tiles.Add((frame, id));
            tiles.Children.Add(tile);
        }
        var bgGroup = Group(
            RowBox(tiles),
            RowBox(TextButton("Choose a Picture…", Blue, ChoosePicture)),
            RowBox(TextButton("Choose a Folder…", Blue, ChooseFolder)),
            RowBox(_sourceLabel),
            RowBox(SwitchRow("New Random Background on Win", _game.Settings.RandomWallpaperOnWin, v => _game.Settings.RandomWallpaperOnWin = v)),
            RowBox(TextButton("Shuffle Now", Blue, () => _game.Wallpaper.Shuffle())));
        bgGroup.Margin = new Thickness(0, 10, 0, 0);
        _page.Children.Add(bgGroup);
        Footnote("Choose a folder and the background is picked at random from the pictures in it (sub-folders included).");

        // GAME SOUND
        SectionHeader("Game Sound");
        _page.Children.Add(Group(RowBox(VolumeRow())));

        // RULES
        var s = _game.Settings;
        SectionHeader("Rules");
        _page.Children.Add(Group(
            RowBox(Labeled("Solitaire Draw", Segmented(new[] { (1, "Draw 1"), (3, "Draw 3") }, s.DrawCount, v => s.DrawCount = v, 180))),
            RowBox(Labeled("Spider Suits", Segmented(new[] { (1, "1 Suit"), (2, "2 Suits"), (4, "4 Suits") }, s.SpiderSuits, v => s.SpiderSuits = v, 220)))));
        Footnote("Rule changes apply to your next new game.");

        // CARDS
        SectionHeader("Cards");
        _page.Children.Add(Group(
            RowBox(Segmented(new[] { (CardStyle.Standard, CardStyle.Standard.Title()), (CardStyle.Simple, CardStyle.Simple.Title()) },
                s.CardStyle, v => { s.CardStyle = v; UpdateCardSamples(); }, null)),
            RowBox(_cardSamples),
            RowBox(CardBackPicker())));
        UpdateCardSamples();

        // MOVING CARDS
        SectionHeader("Moving Cards");
        _page.Children.Add(Group(
            RowBox(SwitchRow("Click to Move", s.TapToMove, v => s.TapToMove = v)),
            RowBox(SwitchRow("Auto-Move to Foundation", s.AutoMoveToFoundation, v => s.AutoMoveToFoundation = v))));
        Footnote("You can drag cards back off the foundation piles. A card you drag off stays where you put it and won't be auto-moved back.");

        // BACKUP & RESTORE
        SectionHeader("Backup & Restore");
        _page.Children.Add(Group(
            RowBox(TextButton("Export Backup (XML)…", Blue, Export)),
            RowBox(TextButton("Restore from Backup…", Blue, Restore))));
        Footnote("Saves your settings, stats, unfinished game list and games in progress to an XML file. Backups also work with the Mac, iPhone and Android versions.");

        // ABOUT + HOW TO PLAY
        SectionHeader("About");
        _page.Children.Add(Group(RowBox(About())));
        var helpRow = new DockPanel { Cursor = Cursors.Hand, Background = Brushes.Transparent };
        var chev = ChevronText();
        DockPanel.SetDock(chev, Dock.Right);
        helpRow.Children.Add(chev);
        var helpLabel = new StackPanel { Orientation = Orientation.Horizontal };
        helpLabel.Children.Add(new System.Windows.Controls.Image { Source = Sprites.Get("icon_help"), Width = 28, Height = 28, Margin = new Thickness(0, 0, 10, 0) });
        helpLabel.Children.Add(new TextBlock { Text = "How to Play", VerticalAlignment = VerticalAlignment.Center });
        helpRow.Children.Add(helpLabel);
        var helpBox = RowBox(helpRow, new Thickness(14, 8, 14, 8));
        helpBox.MouseLeftButtonUp += (_, _) => ShowHelp();
        var helpGroup = Group(helpBox);
        helpGroup.Margin = new Thickness(0, 12, 0, 0);
        _page.Children.Add(helpGroup);
    }

    // ------------------------------------------------------------ stats

    private UIElement StatsCard()
    {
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
        barBox.Margin = new Thickness(0, 6, 0, 0);

        var both = new StackPanel();
        both.Children.Add(card);
        both.Children.Add(barBox);
        return both;
    }

    private void ToggleStatsDetails()
    {
        bool open = _statsDetail.Visibility != Visibility.Visible;
        _statsDetail.Visibility = open ? Visibility.Visible : Visibility.Collapsed;
        _statsChevron.RenderTransform = new RotateTransform(open ? 90 : 0);
        if (open) FillStatsDetail();
    }

    private void FillStatsDetail()
    {
        _statsDetail.Children.Clear();
        _statsDetail.Children.Add(Sep());
        _statsDetail.Children.Add(RowBox(Segmented(GameKindInfo.All.Select(k => (k, k.ShortTitle())), _detailKind, k => { _detailKind = k; FillStatsDetail(); }, null)));
        var s = _game.Stats.Stats(_detailKind);
        var rows = new List<(string, string)> { ("Win Percentage", string.Format(CultureInfo.CurrentCulture, "{0:0.00}%", s.WinPercentage)) };
        foreach (var (key, label) in GameStats.Fields)
            if (key != "todayStamp") rows.Add((label, s[key].ToString(CultureInfo.CurrentCulture)));
        foreach (var (label, value) in rows)
        {
            _statsDetail.Children.Add(Sep());
            _statsDetail.Children.Add(RowBox(ValueRow(label, value)));
        }
        _statsDetail.Children.Add(Sep());
        var kind = _detailKind;
        _statsDetail.Children.Add(RowBox(TextButton($"Reset {kind.ShortTitle()} Stats", Red, () =>
        {
            var answer = MessageBox.Show(Owner!, $"Reset all {kind.ShortTitle()} stats? This can't be undone.", "Reset Stats",
                MessageBoxButton.OKCancel, MessageBoxImage.Warning);
            if (answer == MessageBoxResult.OK) { _game.Stats.Reset(kind); FillStatsDetail(); Refresh(); }
        })));
    }

    // ------------------------------------------------------------ games

    private void Play(GameKind kind, int? number)
    {
        if (kind != _game.Kind) _game.SwitchTo(kind);
        _game.NewGame(number);
        Close();
    }

    private void FillUnfinished()
    {
        _unfinished.Children.Clear();
        var list = _game.Stats.Unfinished(_game.Kind).ToList();
        if (list.Count == 0)
        {
            _unfinished.Children.Add(RowBox(new TextBlock { Text = $"No unfinished {_game.Kind.ShortTitle()} games.", Foreground = Secondary }));
            return;
        }
        var shown = _showAllUnfinished ? list : list.Take(8).ToList();
        for (int i = 0; i < shown.Count; i++)
        {
            int n = shown[i];
            bool inProgress = n == _game.Board.GameNumber && !_game.Board.Finished;
            var row = new DockPanel();
            UIElement right = inProgress
                ? new TextBlock { Text = "In progress", Foreground = Secondary, VerticalAlignment = VerticalAlignment.Center }
                : TextButton("✕", Secondary, () => { _game.Stats.RemoveUnfinished(_game.Kind, n); FillUnfinished(); }, tooltip: "Remove from the list");
            DockPanel.SetDock(right, Dock.Right);
            row.Children.Add(right);
            row.Children.Add(TextButton($"Game #{_game.Kind.NumberPrefix()}{n}", Blue, () =>
            {
                if (!inProgress) _game.NewGame(n);
                Close();
            }));
            if (i > 0) _unfinished.Children.Add(Sep());
            _unfinished.Children.Add(RowBox(row));
        }
        if (list.Count > 8)
        {
            _unfinished.Children.Add(Sep());
            _unfinished.Children.Add(RowBox(TextButton(_showAllUnfinished ? "Show Fewer" : $"Show All ({list.Count})", Blue,
                () => { _showAllUnfinished = !_showAllUnfinished; FillUnfinished(); })));
        }
        _unfinished.Children.Add(Sep());
        _unfinished.Children.Add(RowBox(TextButton("Clear All", Red, () => { _game.Stats.ClearUnfinished(_game.Kind); FillUnfinished(); })));
    }

    // ------------------------------------------------------------ background

    private void ChoosePicture()
    {
        var dlg = new OpenFileDialog
        {
            Title = "Choose a Background Picture",
            Filter = "Pictures|*.jpg;*.jpeg;*.png;*.bmp;*.gif;*.tif;*.tiff;*.jfif;*.webp|All files|*.*",
        };
        if (dlg.ShowDialog(Owner) != true) return;
        if (!_game.Wallpaper.UsePhoto(dlg.FileName))
            MessageBox.Show(Owner!, "That picture couldn't be opened.", "Background");
    }

    private void ChooseFolder()
    {
        var dlg = new OpenFolderDialog { Title = "Choose a Folder of Pictures" };
        if (Directory.Exists(_game.Settings.FolderPath)) dlg.InitialDirectory = _game.Settings.FolderPath;
        if (dlg.ShowDialog(Owner) != true) return;
        int count = _game.Wallpaper.UseFolder(dlg.FolderName);
        if (count == 0) MessageBox.Show(Owner!, "No pictures were found in that folder.", "Background");
    }

    // ------------------------------------------------------------ sound

    private UIElement VolumeRow()
    {
        _volume.Value = _game.Settings.Volume;
        _volume.ValueChanged += (_, e) =>
        {
            if (_refreshing) return;
            _game.Settings.Volume = e.NewValue;
            UpdateVolumeLabel();
        };
        _volume.PreviewMouseLeftButtonUp += (_, _) => _game.Sound.Play(SoundEffect.Foundation);
        var mute = new Button { Content = _muteIcon, Cursor = Cursors.Hand, Template = PlainTemplate() };
        mute.Click += (_, _) =>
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
        var row = new DockPanel();
        DockPanel.SetDock(mute, Dock.Left);
        DockPanel.SetDock(_volumeLabel, Dock.Right);
        row.Children.Add(mute);
        row.Children.Add(_volumeLabel);
        row.Children.Add(_volume);
        UpdateVolumeLabel();
        return row;
    }

    private void UpdateVolumeLabel()
    {
        double v = _game.Settings.Volume;
        _volumeLabel.Text = v < 0.005 ? "Muted" : $"{(int)Math.Round(v * 100)}%";
        _muteIcon.Text = v < 0.005 ? "\uE74F" : "\uE767";   // Mute / Volume glyphs
        _muteIcon.ToolTip = v < 0.005 ? "Unmute" : "Mute";
    }

    // ------------------------------------------------------------ cards

    private void UpdateCardSamples()
    {
        _cardSamples.Children.Clear();
        var samples = new[]
        {
            new Card(0, Suit.Spades, 1, true), new Card(1, Suit.Hearts, 12, true),
            new Card(2, Suit.Diamonds, 10, true), new Card(3, Suit.Clubs, 7, true),
        };
        foreach (var c in samples) _cardSamples.Children.Add(CardImage(c.ImageName(_game.Settings.CardStyle)));
        _cardSamples.Children.Add(CardImage(_game.Settings.CardBack.ImageName()));
    }

    private static UIElement CardImage(string name)
    {
        var img = new System.Windows.Controls.Image { Source = Sprites.Get(name), Width = 54, Height = 75, Stretch = Stretch.Fill, Margin = new Thickness(3, 0, 3, 0) };
        RenderOptions.SetBitmapScalingMode(img, BitmapScalingMode.HighQuality);
        return img;
    }

    /// <summary>Card Back: the five backs as small cards with their names; the chosen one has a blue ring.</summary>
    private UIElement CardBackPicker()
    {
        var panel = new StackPanel();
        panel.Children.Add(new TextBlock { Text = "Card Back", Margin = new Thickness(0, 0, 0, 8) });
        var row = new UniformGrid { Rows = 1, Columns = CardBackInfo.All.Length };
        var frames = new List<(Border Frame, CardBack Back)>();
        void Mark() { foreach (var (f, b) in frames) f.BorderBrush = b == _game.Settings.CardBack ? Blue : Brushes.Transparent; }
        foreach (var back in CardBackInfo.All)
        {
            var img = new System.Windows.Controls.Image { Source = Sprites.Get(back.ImageName()), Width = 44, Height = 61, Stretch = Stretch.Fill };
            RenderOptions.SetBitmapScalingMode(img, BitmapScalingMode.HighQuality);
            var frame = new Border { BorderThickness = new Thickness(3), CornerRadius = new CornerRadius(7), Padding = new Thickness(3), Child = img, HorizontalAlignment = HorizontalAlignment.Center };
            var tile = new StackPanel { Cursor = Cursors.Hand, Background = Brushes.Transparent };
            tile.Children.Add(frame);
            tile.Children.Add(new TextBlock { Text = back.Title(), FontSize = 11, TextAlignment = TextAlignment.Center, Margin = new Thickness(0, 4, 0, 0) });
            var b = back;
            tile.MouseLeftButtonUp += (_, _) => { _game.Settings.CardBack = b; Mark(); UpdateCardSamples(); };
            frames.Add((frame, back));
            row.Children.Add(tile);
        }
        Mark();
        panel.Children.Add(row);
        return panel;
    }

    // ------------------------------------------------------------ backup

    private void Export()
    {
        var dlg = new SaveFileDialog { Title = "Export Backup", FileName = BackupXml.SuggestedFileName, Filter = "XML backup|*.xml", DefaultExt = ".xml" };
        if (dlg.ShowDialog(Owner) != true) return;
        try
        {
            File.WriteAllText(dlg.FileName, _game.MakeBackup(), new System.Text.UTF8Encoding(false));
            MessageBox.Show(Owner!, "Backup saved.", "Backup");
        }
        catch (Exception ex) { MessageBox.Show(Owner!, ex.Message, "Backup"); }
    }

    private void Restore()
    {
        var dlg = new OpenFileDialog { Title = "Restore from Backup", Filter = "XML backup|*.xml|All files|*.*" };
        if (dlg.ShowDialog(Owner) != true) return;
        var answer = MessageBox.Show(Owner!, "Replace your current settings, stats and saved games with this backup?",
            "Restore Backup", MessageBoxButton.OKCancel, MessageBoxImage.Question);
        if (answer != MessageBoxResult.OK) return;
        try
        {
            _game.RestoreBackup(File.ReadAllText(dlg.FileName));
            MessageBox.Show(Owner!, "Backup restored.", "Restore");
            Close();
        }
        catch (Exception ex) { MessageBox.Show(Owner!, ex.Message, "Restore"); }
    }

    // ------------------------------------------------------------ about

    private static UIElement About()
    {
        var p = new StackPanel { HorizontalAlignment = HorizontalAlignment.Center, Margin = new Thickness(0, 6, 0, 6) };
        p.Children.Add(new System.Windows.Controls.Image { Source = Sprites.Get("logo_solitaire"), Width = 80, Height = 80 });
        p.Children.Add(Centered(new TextBlock { Text = "AcidSolitaire Collection", FontSize = 15, FontWeight = FontWeights.SemiBold, Margin = new Thickness(0, 6, 0, 0) }));
        var version = Assembly.GetExecutingAssembly().GetName().Version;
        p.Children.Add(Centered(new TextBlock { Text = $"Version {version?.ToString(2) ?? ""}", Foreground = Secondary, Margin = new Thickness(0, 6, 0, 0) }));
        var privacy = new System.Windows.Documents.Hyperlink(new System.Windows.Documents.Run("Privacy Policy"))
        {
            NavigateUri = new Uri("https://sites.google.com/rob-squared.com/acidsolitaire/home"),
            Foreground = Blue, TextDecorations = null,
        };
        privacy.RequestNavigate += (_, e) =>
        {
            System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(e.Uri.AbsoluteUri) { UseShellExecute = true });
            e.Handled = true;
        };
        p.Children.Add(Centered(new TextBlock(privacy) { Margin = new Thickness(0, 6, 0, 0) }));
        string legal = "";
        try
        {
            using var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("legal.txt");
            if (stream != null) legal = new StreamReader(stream).ReadToEnd().Trim();
        }
        catch { }
        p.Children.Add(new TextBlock { Text = legal, FontSize = 11, Foreground = Secondary, TextWrapping = TextWrapping.Wrap, TextAlignment = TextAlignment.Center, Margin = new Thickness(0, 10, 0, 0) });
        return p;
    }

    private static TextBlock Centered(TextBlock t) { t.HorizontalAlignment = HorizontalAlignment.Center; return t; }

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
        FillUnfinished();

        _preview.Background = MainWindow.WallpaperBrush(_game);
        var settings = _game.Settings;
        foreach (var (frame, id) in _tiles)
            frame.BorderBrush = settings.WallpaperMode == WallpaperMode.Builtin && settings.BuiltinWallpaper == id ? Blue : Brushes.Transparent;
        _sourceLabel.Text = settings.WallpaperMode switch
        {
            WallpaperMode.Folder => $"Using folder: {settings.FolderPath}",
            WallpaperMode.Photo => $"Using picture: {Path.GetFileName(settings.CurrentPhoto)}",
            _ => "Using a built-in background.",
        };
        _refreshing = false;
    }

    // ------------------------------------------------------------ building blocks (mirrored in MacSettingsPanel.swift)

    private void SectionHeader(string text) => _page.Children.Add(new TextBlock
    {
        Text = text.ToUpperInvariant(),
        FontSize = 11,
        FontWeight = FontWeights.SemiBold,
        Foreground = Secondary,
        Margin = new Thickness(14, 22, 14, 6),
    });

    private void Footnote(string text) => _page.Children.Add(new TextBlock
    {
        Text = text,
        FontSize = 11,
        Foreground = Secondary,
        TextWrapping = TextWrapping.Wrap,
        Margin = new Thickness(14, 6, 14, 0),
    });

    /// <summary>A white rounded group; separators go between its rows.</summary>
    private static Border Group(params UIElement[] rows)
    {
        var stack = new StackPanel();
        for (int i = 0; i < rows.Length; i++)
        {
            if (i > 0 && rows[i] is not StackPanel { Visibility: Visibility.Collapsed }) stack.Children.Add(Sep());
            stack.Children.Add(rows[i]);
        }
        return new Border { Background = Brushes.White, CornerRadius = new CornerRadius(10), Child = stack, ClipToBounds = true };
    }

    private static Border RowBox(UIElement content, Thickness? padding = null) => new()
    {
        Padding = padding ?? new Thickness(14, 10, 14, 10),
        MinHeight = 44,
        Background = Brushes.Transparent,
        Child = content,
    };

    private static Border Sep() => new() { Height = 1, Background = SeparatorBrush, Margin = new Thickness(14, 0, 0, 0) };

    private static TextBlock ChevronText() => new()
    {
        Text = "›", FontSize = 20, Foreground = Chevron, VerticalAlignment = VerticalAlignment.Center,
        RenderTransformOrigin = new Point(0.5, 0.5), Margin = new Thickness(0, -4, 0, 0),
    };

    private static UIElement Labeled(string label, UIElement control)
    {
        var d = new DockPanel();
        DockPanel.SetDock(control, Dock.Right);
        d.Children.Add(control);
        d.Children.Add(new TextBlock { Text = label, VerticalAlignment = VerticalAlignment.Center });
        return d;
    }

    private static UIElement ValueRow(string label, string value)
    {
        var d = new DockPanel();
        var v = new TextBlock { Text = value, Foreground = Secondary };
        DockPanel.SetDock(v, Dock.Right);
        d.Children.Add(v);
        d.Children.Add(new TextBlock { Text = label });
        return d;
    }

    private static ControlTemplate PlainTemplate()
    {
        var t = new ControlTemplate(typeof(ButtonBase));
        var cp = new FrameworkElementFactory(typeof(ContentPresenter));
        cp.SetValue(ContentPresenter.VerticalAlignmentProperty, VerticalAlignment.Center);
        var bd = new FrameworkElementFactory(typeof(Border));
        bd.SetValue(Border.BackgroundProperty, Brushes.Transparent);
        bd.AppendChild(cp);
        t.VisualTree = bd;
        return t;
    }

    /// <summary>A text-only button like the Mac's blue (or red) links.</summary>
    private static Button TextButton(string text, Brush color, Action onClick, double size = BodySize, bool bold = false, string? tooltip = null)
    {
        var b = new Button
        {
            Content = text, Foreground = color, FontSize = size, FontWeight = bold ? FontWeights.SemiBold : FontWeights.Normal,
            Cursor = Cursors.Hand, Template = PlainTemplate(), HorizontalAlignment = HorizontalAlignment.Left,
            VerticalAlignment = VerticalAlignment.Center, ToolTip = tooltip, Focusable = false,
        };
        b.IsEnabledChanged += (_, _) => b.Opacity = b.IsEnabled ? 1 : 0.4;
        b.MouseEnter += (_, _) => { if (b.IsEnabled) b.Opacity = 0.7; };
        b.MouseLeave += (_, _) => b.Opacity = b.IsEnabled ? 1 : 0.4;
        b.Click += (_, _) => onClick();
        return b;
    }

    /// <summary>An on/off switch on the right of a labelled row.</summary>
    private static UIElement SwitchRow(string label, bool initial, Action<bool> onChange)
    {
        bool on = initial;
        var knobMove = new TranslateTransform(on ? 18 : 0, 0);
        var knob = new Border
        {
            Width = 24, Height = 24, CornerRadius = new CornerRadius(12), Background = Brushes.White, Margin = new Thickness(2),
            HorizontalAlignment = HorizontalAlignment.Left, RenderTransform = knobMove,
            Effect = new DropShadowEffect { BlurRadius = 4, ShadowDepth = 1, Direction = 270, Opacity = 0.3 },
        };
        var track = new Border { Width = 46, Height = 28, CornerRadius = new CornerRadius(14), Background = on ? SwitchOn : SwitchOff, Child = knob, Cursor = Cursors.Hand };
        var row = new DockPanel { Background = Brushes.Transparent, Cursor = Cursors.Hand };
        DockPanel.SetDock(track, Dock.Right);
        row.Children.Add(track);
        row.Children.Add(new TextBlock { Text = label, VerticalAlignment = VerticalAlignment.Center });
        row.MouseLeftButtonUp += (_, _) =>
        {
            on = !on;
            track.Background = on ? SwitchOn : SwitchOff;
            knobMove.BeginAnimation(TranslateTransform.XProperty, new DoubleAnimation(on ? 18 : 0, TimeSpan.FromMilliseconds(140)) { EasingFunction = new QuadraticEase() });
            onChange(on);
        };
        return row;
    }

    /// <summary>A segmented control: grey track, the chosen option on a white pill.</summary>
    private static UIElement Segmented<T>(IEnumerable<(T Value, string Label)> options, T selected, Action<T> onSelect, double? width)
    {
        var list = options.ToList();
        var grid = new UniformGrid { Rows = 1, Columns = list.Count };
        var pills = new List<(Border Pill, TextBlock Text, T Value)>();
        void Select(T value)
        {
            foreach (var (pill, text, v) in pills)
            {
                bool isOn = EqualityComparer<T>.Default.Equals(v, value);
                pill.Background = isOn ? Brushes.White : Brushes.Transparent;
                pill.Effect = isOn ? new DropShadowEffect { BlurRadius = 3, ShadowDepth = 1, Direction = 270, Opacity = 0.18 } : null;
                text.FontWeight = isOn ? FontWeights.SemiBold : FontWeights.Normal;
            }
        }
        foreach (var (value, label) in list)
        {
            var text = new TextBlock { Text = label, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, FontSize = 12 };
            var pill = new Border { CornerRadius = new CornerRadius(6), Padding = new Thickness(8, 3, 8, 3), Child = text, Cursor = Cursors.Hand, Background = Brushes.Transparent };
            var v = value;
            pill.MouseLeftButtonUp += (_, _) => { Select(v); onSelect(v); };
            pills.Add((pill, text, v));
            grid.Children.Add(pill);
        }
        Select(selected);
        var track = new Border { Background = SwitchOff, CornerRadius = new CornerRadius(8), Padding = new Thickness(2), Child = grid, Height = 28 };
        if (width is double w) track.Width = w;
        return track;
    }

    private static TextBlock Big() => new() { FontSize = 20 };
    private static TextBlock White() => new() { Foreground = Brushes.White, FontWeight = FontWeights.SemiBold };
    private static TextBlock White(string text) { var t = White(); t.Text = text; return t; }
}
