using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Imaging;
using AcidSolitaire.Data;
using AcidSolitaire.Game;

namespace AcidSolitaire.UI;

public sealed class MainWindow : Window
{
    private readonly GameController _game;
    private readonly Grid _root = new();
    private readonly Grid _wallLayer = new() { IsHitTestVisible = false };
    private readonly Border _wallA = new();
    private readonly Border _wallB = new();
    private bool _wallAOnTop;
    // Board fills the whole window (rows 0-1); the toolbar sits on top of it in row 1,
    // so the win screen can cover the toolbar row too.
    private readonly Grid _gamePanel = new();
    private readonly List<FrameworkElement> _hideOnWin = new();
    private readonly BoardSurface _board;
    private readonly MenuSurface _menu;
    private readonly List<(FrameworkElement Button, Func<bool> Enabled)> _dimmable = new();
    private readonly Canvas _floaters = new() { IsHitTestVisible = false };
    private readonly Grid _splash = new() { Background = Brushes.Black };

    public MainWindow()
    {
        _game = new GameController();
        Title = "AcidSolitaire Collection";
        Width = 560;
        Height = 920;
        MinWidth = 360;
        MinHeight = 560;
        Background = Brushes.Black;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        RestoreWindowPlacement();
        try { Icon = new BitmapImage(new Uri("pack://application:,,,/Assets/app.ico", UriKind.Absolute)); } catch { }

        // Both background layers live in their own panel underneath everything else,
        // so swapping which one is on top (for the cross-fade) never covers the game.
        _wallLayer.Children.Add(_wallA);
        _wallLayer.Children.Add(_wallB);
        _root.Children.Add(_wallLayer);

        _board = new BoardSurface(_game);
        var toolbar = BuildToolbar();
        _gamePanel.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
        _gamePanel.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        Grid.SetRowSpan(_board, 2);
        Grid.SetRow(toolbar, 1);
        _gamePanel.Children.Add(_board);
        _gamePanel.Children.Add(toolbar);
        Grid.SetRowSpan(_floaters, 2);
        _gamePanel.Children.Add(_floaters);
        toolbar.SizeChanged += (_, _) => _board.BottomInset = toolbar.ActualHeight;
        _root.Children.Add(_gamePanel);

        _menu = new MenuSurface(_game.Sound);
        _menu.GameSelected += kind =>
        {
            _game.SwitchTo(kind);
            ShowMenu(false);
        };
        _root.Children.Add(_menu);

        BuildSplash();
        _root.Children.Add(_splash);

        Content = _root;
        // Reopen in the last game type if the app was closed during a game.
        ShowMenu(!_game.Settings.ReopenInGame);
        Loaded += async (_, _) =>
        {
            // The launch screen stays up for a moment, then fades into the game (whose title then drops in).
            await Task.Delay(2400);
            var fade = new DoubleAnimation(1, 0, TimeSpan.FromMilliseconds(350));
            fade.Completed += (_, _) => _root.Children.Remove(_splash);
            _splash.BeginAnimation(OpacityProperty, fade);
            _board.StartTitle();
        };

        ApplyWallpaper(animate: false);
        _game.Settings.Changed += () => ApplyWallpaper(animate: true);
        _game.Wallpaper.Changed += () => ApplyWallpaper(animate: true);
        _game.Changed += RefreshToolbar;
        _game.Settings.Changed += _board.InvalidateVisual;
        RefreshToolbar();

        Activated += (_, _) => _game.Resume();
        Deactivated += (_, _) => _game.Pause();
        Closing += (_, _) =>
        {
            SaveWindowPlacement();
            _game.Pause();
        };
        PreviewKeyDown += OnKey;
    }

    private void ShowMenu(bool show)
    {
        if (!show) _game.Resume();
        else _game.Save();
        _menu.Visibility = show ? Visibility.Visible : Visibility.Collapsed;
        _gamePanel.Visibility = show ? Visibility.Collapsed : Visibility.Visible;
        if (!show) { _board.Focus(); _board.StartTitle(); }
    }

    /// <summary>The launch screen: the AcidSolitaire logo at the top, the collection badge in the bottom-right corner.</summary>
    private void BuildSplash()
    {
        var logo = new Image { Source = Sprites.Get("splash_logo"), Stretch = Stretch.Fill, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top };
        var badge = new Image { Source = Sprites.Get("splash_collection"), Stretch = Stretch.Fill, HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Bottom };
        RenderOptions.SetBitmapScalingMode(logo, BitmapScalingMode.HighQuality);
        RenderOptions.SetBitmapScalingMode(badge, BitmapScalingMode.HighQuality);
        _splash.Children.Add(logo);
        _splash.Children.Add(badge);
        _splash.SizeChanged += (_, _) =>
        {
            double w = _splash.ActualWidth, h = _splash.ActualHeight;
            double u = Math.Min(w / 640, h / 1136);
            logo.Width = 464 * u; logo.Height = 140 * u;
            logo.Margin = new Thickness((w - 640 * u) / 2 + 84 * u, h * 0.18, 0, 0);
            badge.Width = 608 * u; badge.Height = 247 * u;
        };
    }

    // ------------------------------------------------------------ "are you sure?"

    /// <summary>New Game and Restart ask first while a game is underway and hasn't been lost.</summary>
    private void Ask(string question, Action action)
    {
        if (!_game.NeedsConfirmation) { action(); return; }
        var r = MessageBox.Show(this, question, "AcidSolitaire", MessageBoxButton.OKCancel, MessageBoxImage.Question, MessageBoxResult.Cancel);
        if (r == MessageBoxResult.OK) action();
    }

    private void AskNewGame() => Ask("Deal A New Game?\n\nThe game in progress will count as a loss.", () => _game.NewGame());
    private void AskRestart() => Ask("Restart Current Game?\n\nThis deal starts over from the beginning.", () => _game.Restart());

    // ------------------------------------------------------------ window size and position

    private void RestoreWindowPlacement()
    {
        var s = _game.Settings;
        if (s.WindowBounds is Rect r && r.Width >= MinWidth && r.Height >= MinHeight)
        {
            // Only use the saved spot if it's still visible (a monitor may have been unplugged).
            var screen = new Rect(SystemParameters.VirtualScreenLeft, SystemParameters.VirtualScreenTop,
                SystemParameters.VirtualScreenWidth, SystemParameters.VirtualScreenHeight);
            var visible = Rect.Intersect(screen, r);
            Width = r.Width;
            Height = r.Height;
            if (!visible.IsEmpty && visible.Width >= 100 && visible.Height >= 100)
            {
                WindowStartupLocation = WindowStartupLocation.Manual;
                Left = r.X;
                Top = r.Y;
            }
        }
        if (s.WindowMaximized) WindowState = WindowState.Maximized;
    }

    private void SaveWindowPlacement()
    {
        var s = _game.Settings;
        var bounds = WindowState == WindowState.Normal ? new Rect(Left, Top, Width, Height) : RestoreBounds;
        if (!bounds.IsEmpty && bounds.Width > 0 && bounds.Height > 0) s.WindowBounds = bounds;
        s.WindowMaximized = WindowState == WindowState.Maximized;
        s.ReopenInGame = _gamePanel.Visibility == Visibility.Visible;
    }

    // ------------------------------------------------------------ toolbar

    private FrameworkElement BuildToolbar()
    {
        var bar = new UniformGrid { Rows = 1, Columns = 8, Margin = new Thickness(4) };
        bar.Children.Add(ToolButton("btn_asc", "Game\nCollection", "Game Collection (Esc)", () => ShowMenu(true)));
        bar.Children.Add(ToolButton("btn_newgame", "New\nGame", "New Game (F2)", AskNewGame, keepOnWin: true));
        bar.Children.Add(ToolButton("btn_restart", "Restart\nGame", "Restart Current Game (Ctrl+R)", AskRestart));
        bar.Children.Add(ToolButton("btn_info", "Settings", "Settings and Stats", OpenSettings));
        bar.Children.Add(ToolButton("btn_cardfinder", "Card\nFinder", "Card Finder", OpenFinder));
        // Note: the original art names are swapped — "btn_redo" is the orange arrow and "btn_undo" the red one.
        bar.Children.Add(ToolButton("btn_redo", "Redo\nMove", "Redo Move (Ctrl+Y)", () => _game.Redo(), () => _game.CanRedo));
        bar.Children.Add(ToolButton("btn_undo", "Undo\nMove", "Undo Move (Ctrl+Z)", () => _game.Undo(), () => _game.CanUndo));
        bar.Children.Add(ToolButton("btn_hint", "Sparkle\nHint", "Sparkle Hint (H)", () => _game.Hint()));
        return bar;
    }

    /// <summary>A small copy of the pressed button rises and fades, with the button's name above it.</summary>
    private void FloatLabel(FrameworkElement host, string image, string label)
    {
        var center = host.TranslatePoint(new Point(host.ActualWidth / 2, 0), _floaters);
        var panel = new StackPanel { Orientation = Orientation.Vertical };
        panel.Children.Add(new TextBlock
        {
            Text = label,
            Foreground = Brushes.White,
            FontFamily = EffectSpec.TitleFont,
            FontSize = 13,
            TextAlignment = TextAlignment.Center,
            HorizontalAlignment = HorizontalAlignment.Center,
            Effect = new System.Windows.Media.Effects.DropShadowEffect { BlurRadius = 4, ShadowDepth = 1, Opacity = 1, Color = Colors.Black },
        });
        panel.Children.Add(new Image { Source = Sprites.Get(image), Width = 34, Height = 34 });
        panel.Measure(new Size(double.PositiveInfinity, double.PositiveInfinity));
        var move = new TranslateTransform();
        panel.RenderTransform = move;
        Canvas.SetLeft(panel, center.X - panel.DesiredSize.Width / 2);
        Canvas.SetTop(panel, center.Y - panel.DesiredSize.Height - 4);
        _floaters.Children.Add(panel);
        var duration = TimeSpan.FromSeconds(1);
        var ease = new QuadraticEase { EasingMode = EasingMode.EaseIn };
        move.BeginAnimation(TranslateTransform.YProperty, new DoubleAnimation(0, -44, duration) { EasingFunction = ease });
        var fade = new DoubleAnimation(1, 0, duration) { EasingFunction = ease };
        fade.Completed += (_, _) => _floaters.Children.Remove(panel);
        panel.BeginAnimation(OpacityProperty, fade);
    }

    private FrameworkElement ToolButton(string image, string label, string tip, Action onClick, Func<bool>? enabled = null, bool keepOnWin = false)
    {
        var img = new Image
        {
            Source = Sprites.Get(image),
            Width = 54,
            Height = 54,
            RenderTransformOrigin = new Point(0.5, 1),
            RenderTransform = new ScaleTransform(1, 1),
        };
        RenderOptions.SetBitmapScalingMode(img, BitmapScalingMode.HighQuality);
        var host = new Border
        {
            Background = Brushes.Transparent,
            Height = 58,
            Child = img,
            Cursor = Cursors.Hand,
            ToolTip = tip,
        };
        void SetScale(double s) { var t = (ScaleTransform)img.RenderTransform; t.ScaleX = s; t.ScaleY = s; }
        // Dock-style press: the button swells while it's held.
        host.MouseLeftButtonDown += (_, e) => { SetScale(1.3); Panel.SetZIndex(host, 1); host.CaptureMouse(); e.Handled = true; };
        host.MouseLeftButtonUp += (_, e) =>
        {
            SetScale(1);
            Panel.SetZIndex(host, 0);
            host.ReleaseMouseCapture();
            var p = e.GetPosition(host);
            if (p.X >= 0 && p.Y >= 0 && p.X <= host.ActualWidth && p.Y <= host.ActualHeight)
            {
                FloatLabel(host, image, label);
                onClick();
            }
            e.Handled = true;
        };
        if (enabled != null) _dimmable.Add((img, enabled));
        if (!keepOnWin) _hideOnWin.Add(host);
        return host;
    }

    private void RefreshToolbar()
    {
        foreach (var (el, enabled) in _dimmable) el.Opacity = enabled() ? 1 : 0.45;
        // On the win screen only New Game stays; the others keep their space so it doesn't move.
        foreach (var host in _hideOnWin) host.Visibility = _game.ShowWin ? Visibility.Hidden : Visibility.Visible;
    }

    private SettingsPanel? _settings;

    /// <summary>Settings opens as a panel over the dimmed game, inside this window (same as the Mac version).</summary>
    private void OpenSettings()
    {
        if (_settings != null) return;
        var panel = new SettingsPanel(_game);
        Grid.SetRowSpan(panel, 2);
        panel.Closed += () =>
        {
            _root.Children.Remove(panel);
            _settings = null;
            _board.InvalidateVisual();
            RefreshToolbar();
            Focus();
        };
        _settings = panel;
        _root.Children.Add(panel);   // above the game (and the menu, which is hidden while playing)
    }

    private void OpenFinder()
    {
        var w = new CardFinderWindow(_game) { Owner = this };
        w.ShowDialog();
    }

    private void OnKey(object sender, KeyEventArgs e)
    {
        // While settings is open, game shortcuts are off (so typing a game number can't deal a new game).
        if (_settings != null)
        {
            if (e.Key == Key.Escape) { _settings.HandleEscape(); e.Handled = true; }
            return;
        }
        if (_menu.Visibility == Visibility.Visible) return;
        bool ctrl = Keyboard.Modifiers.HasFlag(ModifierKeys.Control);
        bool shift = Keyboard.Modifiers.HasFlag(ModifierKeys.Shift);
        switch (e.Key)
        {
            case Key.Z when ctrl && shift:
            case Key.Y when ctrl:
                _game.Redo(); e.Handled = true; break;
            case Key.Z when ctrl:
                _game.Undo(); e.Handled = true; break;
            case Key.F2:
            case Key.N when ctrl:
                AskNewGame(); e.Handled = true; break;
            case Key.R when ctrl && !_game.ShowWin:
                AskRestart(); e.Handled = true; break;
            case Key.H:
                _game.Hint(); e.Handled = true; break;
            case Key.Escape:
                ShowMenu(true); e.Handled = true; break;
        }
    }

    // ------------------------------------------------------------ background

    /// <summary>Brush for the current background; also used by the preview in Settings.</summary>
    public static Brush WallpaperBrush(GameController game)
    {
        var s = game.Settings;
        if (s.WallpaperMode != WallpaperMode.Builtin && game.Wallpaper.Photo is ImageSource photo)
            return new ImageBrush(photo) { Stretch = Stretch.UniformToFill };
        var w = BuiltinWallpaper.Named(s.BuiltinWallpaper);
        var img = Sprites.Get(w.ImageName);
        if (w.Tiled)
        {
            return new ImageBrush(img)
            {
                TileMode = TileMode.Tile,
                Stretch = Stretch.Fill,
                ViewportUnits = BrushMappingMode.Absolute,
                Viewport = new Rect(0, 0, img.Width, img.Height),
            };
        }
        return new ImageBrush(img) { Stretch = Stretch.UniformToFill };
    }

    private object? _lastWallpaperKey;

    private void ApplyWallpaper(bool animate)
    {
        var s = _game.Settings;
        object key = s.WallpaperMode != WallpaperMode.Builtin && _game.Wallpaper.Photo != null
            ? _game.Wallpaper.Photo
            : s.BuiltinWallpaper;
        if (Equals(key, _lastWallpaperKey)) return;
        _lastWallpaperKey = key;

        var top = _wallAOnTop ? _wallB : _wallA;
        var bottom = _wallAOnTop ? _wallA : _wallB;
        _wallAOnTop = !_wallAOnTop;
        top.Background = WallpaperBrush(_game);
        Panel.SetZIndex(top, 1);
        Panel.SetZIndex(bottom, 0);
        if (animate)
        {
            top.Opacity = 0;
            top.BeginAnimation(OpacityProperty, new DoubleAnimation(0, 1, TimeSpan.FromMilliseconds(600)));
        }
        else
        {
            top.BeginAnimation(OpacityProperty, null);
            top.Opacity = 1;
        }
    }
}
