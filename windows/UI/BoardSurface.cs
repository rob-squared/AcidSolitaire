using System.Windows;
using System.Windows.Input;
using System.Windows.Media;
using AcidSolitaire.Data;
using AcidSolitaire.Game;
using AcidSolitaire.Model;

namespace AcidSolitaire.UI;

/// <summary>
/// Draws the game board and handles dragging, dropping and tapping cards.
/// Cards glide to their new spots, and the "One Useful Move Left", "No Moves Left"
/// and win screens are drawn here too.
/// </summary>
public sealed class BoardSurface : FrameworkElement
{
    private const double TitleHeight = 26;

    private readonly GameController _game;
    private readonly Dictionary<int, Point> _pos = new();
    private readonly Random _random = new();

    private BoardLayout? _layout;
    private double _bottomInset;

    /// <summary>Height of the toolbar drawn over the bottom of this surface. Cards stay above it;
    /// the win screen covers it.</summary>
    public double BottomInset
    {
        get => _bottomInset;
        set
        {
            if (Math.Abs(_bottomInset - value) < 0.5) return;
            _bottomInset = value;
            _layout = null;
            InvalidateVisual();
        }
    }

    private double BoardHeight => Math.Max(ActualHeight - _bottomInset, 100);
    private Board? _layoutBoard;
    private List<CardPlacement> _placements = new();

    // drag state
    private Point _downAt;
    private int? _hitId;
    private List<int> _dragIds = new();
    private Vector _dragOffset;
    private bool _pressed;
    private bool _lifted;

    // animation state
    private TimeSpan _lastFrame = TimeSpan.Zero;
    private double _now;
    private double _oneLeftProgress;
    private double _noMovesProgress;
    private bool _oneLeftVisible;
    private bool _noMovesVisible;
    private double _noMovesShownAt;
    private double _winShownAt = -1;
    private int _lastBurst = -1;
    private double _titleStart = -10;
    private GameKind? _titleKind;
    // win crawl: position along the floor, its speed, and an in-progress drag
    private double _crawlScroll;
    private double _crawlVelocity = EffectSpec.Speed;
    private bool _crawlDragging;
    private double _crawlDragY;
    private DateTime _crawlDragTime;
    private double _crawlDragVelocity;
    private List<string> _phrases = new();

    private static readonly Brush BandBrush = Draw.Frozen(new SolidColorBrush(Color.FromArgb(140, 77, 77, 77)));
    private static readonly Brush HintGlow = Draw.Frozen(new RadialGradientBrush(Color.FromArgb(191, 255, 255, 191), Color.FromArgb(0, 255, 255, 120)));
    private int _hintSeqSeen = -1;
    private double _hintStart;
    private static readonly Pen PeekPen = Draw.Frozen(new Pen(new SolidColorBrush(Color.FromRgb(255, 153, 0)), 3));
    private static readonly Color[] FireworkColors =
    {
        Colors.Red, Colors.Yellow, Colors.Lime, Colors.Cyan, Color.FromRgb(255, 102, 204),
        Color.FromRgb(255, 153, 0), Color.FromRgb(153, 51, 255), Colors.White,
    };
    private static readonly Brush[] FireworkBrushes = FireworkColors.Select(c =>
        (Brush)Draw.Frozen(new RadialGradientBrush(c, Color.FromArgb(0, c.R, c.G, c.B)))).ToArray();

    public BoardSurface(GameController game)
    {
        _game = game;
        Focusable = true;
        ClipToBounds = true;
        RenderOptions.SetBitmapScalingMode(this, BitmapScalingMode.HighQuality);
        _game.Changed += InvalidateVisual;
        CompositionTarget.Rendering += OnFrame;
        Unloaded += (_, _) => CompositionTarget.Rendering -= OnFrame;
        Loaded += (_, _) =>
        {
            CompositionTarget.Rendering -= OnFrame;
            CompositionTarget.Rendering += OnFrame;
        };
    }

    private double Dip => VisualTreeHelper.GetDpi(this).PixelsPerDip;

    /// <summary>Drops the game's name in, letter by letter (called when a game is opened).</summary>
    public void StartTitle()
    {
        _titleStart = _now;
        _titleKind = _game.Kind;
        InvalidateVisual();
    }

    private BoardLayout Layout
    {
        get
        {
            double w = Math.Max(ActualWidth, 100), h = BoardHeight;
            if (_layout == null || _layout.Kind != _game.Kind || _layout.Width != w || _layout.Height != h)
            {
                _layout = new BoardLayout(_game.Kind, w, h, TitleHeight);
                _layoutBoard = null;
            }
            if (!ReferenceEquals(_layoutBoard, _game.Board))
            {
                _placements = _layout.Placements(_game.Board);
                _layoutBoard = _game.Board;
            }
            return _layout;
        }
    }

    // ------------------------------------------------------------ animation loop

    private void OnFrame(object? sender, EventArgs e)
    {
        if (e is not RenderingEventArgs re || re.RenderingTime == _lastFrame) return;
        double dt = _lastFrame == TimeSpan.Zero ? 0.016 : Math.Min((re.RenderingTime - _lastFrame).TotalSeconds, 0.1);
        _lastFrame = re.RenderingTime;
        _now += dt;

        var layout = Layout;
        bool dirty = false;

        // Cards glide toward where the board says they belong.
        double k = 1 - Math.Exp(-dt * 18);
        foreach (var p in _placements)
        {
            var target = p.Rect.TopLeft;
            if (_lifted && _dragIds.Contains(p.Card.Id)) target += _dragOffset;
            if (!_pos.TryGetValue(p.Card.Id, out var cur)) { _pos[p.Card.Id] = target; dirty = true; continue; }
            var delta = target - cur;
            if (delta.Length < 0.3) { if (delta.Length > 0) { _pos[p.Card.Id] = target; dirty = true; } continue; }
            _pos[p.Card.Id] = (_lifted && _dragIds.Contains(p.Card.Id)) ? target : cur + delta * k;
            dirty = true;
        }

        // Message bands slide in and out.
        bool oneLeft = _game.MovesStatus == MovesStatus.OneLeft && !_game.ShowWin;
        bool noMoves = _game.MovesStatus == MovesStatus.None && !_game.ShowWin;
        if (noMoves && !_noMovesVisible) _noMovesShownAt = _now;
        _oneLeftVisible = oneLeft;
        _noMovesVisible = noMoves;
        dirty |= Step(ref _oneLeftProgress, oneLeft, dt);
        dirty |= Step(ref _noMovesProgress, noMoves, dt);
        if (_noMovesProgress > 0) dirty = true; // pages flip over time

        // The title drops in again whenever the game type changes.
        if (_titleKind != _game.Kind) StartTitle();
        if (_now - _titleStart < _game.Kind.Title().Length * EffectSpec.TitleStagger + EffectSpec.TitleDuration + 0.1) dirty = true;

        // Win screen runs continuously.
        if (_game.ShowWin)
        {
            if (_winShownAt < 0)
            {
                _winShownAt = _now; _lastBurst = -1;
                _crawlScroll = 0; _crawlVelocity = EffectSpec.Speed; _crawlDragging = false;
                _phrases = FactLibrary.RandomPhrases();
            }
            if (!_crawlDragging)
            {
                _crawlVelocity = EffectSpec.Speed + (_crawlVelocity - EffectSpec.Speed) * Math.Exp(-dt / EffectSpec.Relax);
                _crawlScroll += _crawlVelocity * dt;
            }
            int burst = (int)((_now - _winShownAt) / BurstInterval);
            if (burst != _lastBurst) { _lastBurst = burst; if (burst > 0) _game.Sound.Play(SoundEffect.Firework, 0.5); }
            dirty = true;
        }
        else
        {
            _winShownAt = -1;
        }

        if (_game.HintTarget != null || _game.FoundCardIds.Count > 0) dirty = true;
        if (dirty) InvalidateVisual();
        _ = layout;
    }

    private static bool Step(ref double progress, bool visible, double dt)
    {
        double target = visible ? 1 : 0;
        if (Math.Abs(progress - target) < 0.001) { progress = target; return false; }
        double speed = dt / 0.4;
        progress = visible ? Math.Min(1, progress + speed) : Math.Max(0, progress - speed);
        return true;
    }

    // ------------------------------------------------------------ drawing

    protected override void OnRender(DrawingContext dc)
    {
        var layout = Layout;
        var area = new Rect(0, 0, ActualWidth, ActualHeight);
        dc.DrawRectangle(Brushes.Transparent, null, area);
        var board = _game.Board;
        var style = _game.Settings.CardStyle;
        var back = _game.Settings.CardBack.ImageName();

        // Empty slots
        foreach (var i in Enumerable.Range(0, board.Foundations.Count)) DrawSlot(dc, "slot_green", layout.SlotRect(PileRef.Foundation(i)), 78.0 / 72);
        foreach (var i in Enumerable.Range(0, board.Cells.Count)) DrawSlot(dc, "slot_yellow", layout.SlotRect(PileRef.Cell(i)), 78.0 / 72);
        foreach (var i in Enumerable.Range(0, board.Tableau.Count)) DrawSlot(dc, "slot_empty", layout.SlotRect(PileRef.Tableau(i)), 1, 0.55);
        if (board.Kind == GameKind.Solitaire && board.Stock.Count == 0)
            DrawSlot(dc, board.Waste.Count == 0 ? "slot_empty" : "slot_recycle", layout.SlotRect(PileRef.Stock), 81.0 / 72, board.Waste.Count == 0 ? 0.4 : 1);

        // Cards, lowest first; dragged cards on top
        double radius = layout.CardW * 0.09;
        var ordered = _placements
            .OrderBy(p => _lifted && _dragIds.Contains(p.Card.Id) ? 10_000 + _dragIds.IndexOf(p.Card.Id) : p.Z)
            .ToList();
        foreach (var p in ordered)
        {
            var at = _pos.TryGetValue(p.Card.Id, out var cur) ? cur : p.Rect.TopLeft;
            var rect = new Rect(at, p.Rect.Size);
            bool peek = _game.FoundCardIds.Contains(p.Card.Id);
            bool face = p.Card.FaceUp || peek;
            bool dragging = _lifted && _dragIds.Contains(p.Card.Id);
            if (dragging)
            {
                var shadow = rect;
                shadow.Offset(3, 5);
                dc.DrawRoundedRectangle(Draw.ShadowBrush, null, shadow, radius, radius);
            }
            dc.DrawImage(Sprites.Get(face ? p.Card.ImageName(style) : back), rect);
            if (_game.HintCardId == p.Card.Id)
            {
                dc.DrawRoundedRectangle(null, HintPen(layout.CardW), rect, radius, radius);
            }
            else if (peek)
            {
                dc.DrawRoundedRectangle(null, PeekPen, rect, radius, radius);
            }
        }

        // Sparkle Hint: stars fly from the card to move to where it goes (no outline on the destination).
        if (_game.HintTarget is PileRef target)
        {
            if (_hintSeqSeen != _game.HintSeq) { _hintSeqSeen = _game.HintSeq; _hintStart = _now; }
            Rect r;
            if (target.Kind == PileKind.Tableau && board.Tableau[target.Index].Count > 0)
            {
                var offs = layout.TableauOffsets(board.Tableau[target.Index]);
                r = layout.CardRect(target.Index, layout.TableauY + offs[^1]);
            }
            else r = layout.SlotRect(target);
            Rect? from = null;
            if (_game.HintCardId is int hid)
            {
                foreach (var hp in _placements)
                    if (hp.Card.Id == hid) { from = new Rect(_pos.TryGetValue(hid, out var hat) ? hat : hp.Rect.TopLeft, hp.Rect.Size); break; }
            }
            else if (!r.IsEmpty)
            {
                // "deal from the deck": outline the deck itself
                dc.DrawRoundedRectangle(null, HintPen(layout.CardW), r, radius, radius);
                from = r;
            }
            if (!r.IsEmpty && from is Rect f)
            {
                double inset = layout.CardW * 0.1;
                foreach (var s in EffectSpec.HintStars(_now - _hintStart, f.X + inset, f.Y + inset, r.X + inset, r.Y + inset, layout.CardW, layout.CardH))
                    DrawHintStar(dc, s);
            }
        }

        // Message bands
        if (_oneLeftProgress > 0)
        {
            double y = BoardHeight - 52 - 6;
            DrawBand(dc, "One Useful Move Left", y, _oneLeftProgress, _oneLeftVisible, null, 0);
        }
        if (_noMovesProgress > 0)
        {
            var lines = _game.NoMovesLines();
            int pages = Math.Max(1, (lines.Count + 1) / 2);
            double t = _now - _noMovesShownAt;
            int page = (int)(t / 2.4) % pages;
            int prevPage = (page - 1 + pages) % pages;
            double turn = Math.Min(1, (t % 2.4) / 0.5);
            if (t < 2.4) turn = 1;
            string Line(int i) => i < lines.Count ? lines[i] : "";
            double cy = BoardHeight / 2;
            DrawBand(dc, Line(page * 2), cy - 53, _noMovesProgress, _noMovesVisible, Line(prevPage * 2), turn);
            DrawBand(dc, Line(page * 2 + 1), cy + 1, _noMovesProgress, _noMovesVisible, Line(prevPage * 2 + 1), turn);
        }

        if (_game.ShowWin && _winShownAt >= 0) DrawWin(dc, area, _now - _winShownAt);
        DrawTitle(dc);
    }

    /// <summary>The game's name in the top-right corner; each letter drops in and bounces into place.</summary>
    private void DrawTitle(DrawingContext dc)
    {
        const double size = 19;
        var glyphs = TitleGlyphs(size);
        double t = _now - _titleStart;
        double x = ActualWidth - 6 - glyphs.Sum(g => g.Width);
        for (int i = 0; i < glyphs.Count; i++)
        {
            double p = (t - i * EffectSpec.TitleStagger) / EffectSpec.TitleDuration;
            if (p > 0)
            {
                double y = 1 + EffectSpec.TitleOffset(p) * size;
                dc.DrawText(glyphs[i].Shadow, new Point(x + 1, y + 1));
                dc.DrawText(glyphs[i].Text, new Point(x, y));
            }
            x += glyphs[i].Width;
        }
    }

    private GameKind? _glyphKind;
    private double _glyphDip;
    private List<(FormattedText Text, FormattedText Shadow, double Width)> _glyphs = new();

    /// <summary>The title's letters, laid out once per game type (laying text out every frame is slow).</summary>
    private List<(FormattedText Text, FormattedText Shadow, double Width)> TitleGlyphs(double size)
    {
        double dip = Dip;
        if (_glyphKind == _game.Kind && _glyphDip == dip) return _glyphs;
        var face = new Typeface(EffectSpec.TitleFont, FontStyles.Normal, FontWeights.Normal, FontStretches.Normal);
        var culture = System.Globalization.CultureInfo.CurrentUICulture;
        _glyphs = _game.Kind.Title().Select(ch =>
        {
            var text = new FormattedText(ch.ToString(), culture, FlowDirection.LeftToRight, face, size, Brushes.White, dip);
            var shadow = new FormattedText(ch.ToString(), culture, FlowDirection.LeftToRight, face, size, Draw.ShadowBrush, dip);
            return (text, shadow, text.WidthIncludingTrailingWhitespace);
        }).ToList();
        _glyphKind = _game.Kind;
        _glyphDip = dip;
        return _glyphs;
    }

    private static void DrawSlot(DrawingContext dc, string name, Rect r, double scale, double opacity = 1)
    {
        if (r.IsEmpty) return;
        double w = r.Width * scale, h = r.Height * scale;
        var rect = new Rect(r.X + r.Width / 2 - w / 2, r.Y + r.Height / 2 - h / 2, w, h);
        if (opacity < 1) dc.PushOpacity(opacity);
        dc.DrawImage(Sprites.Get(name), rect);
        if (opacity < 1) dc.Pop();
    }

    private static Pen HintPen(double cardW) => Draw.Frozen(new Pen(new SolidColorBrush(EffectSpec.HintGreen), Math.Max(2.5, cardW * 0.05)));

    /// <summary>One hint star (see EffectSpec.HintStars): a soft yellow glow with the original star art on top.</summary>
    private static void DrawHintStar(DrawingContext dc, EffectSpec.HintStar s)
    {
        if (s.Alpha <= 0) return;
        dc.PushOpacity(s.Alpha);
        if (s.Glow > 0) dc.DrawEllipse(HintGlow, null, new Point(s.X, s.Y), s.Glow, s.Glow);
        dc.PushTransform(new RotateTransform(s.Rotation * 180 / Math.PI, s.X, s.Y));
        dc.DrawImage(Sprites.Get(s.Glint ? "sparkle2" : "sparkle"), new Rect(s.X - s.Size / 2, s.Y - s.Size / 2, s.Size, s.Size));
        dc.Pop();
        dc.Pop();
    }

    /// <summary>See-through gray band; text slides in from the right and out to the left.</summary>
    private void DrawBand(DrawingContext dc, string text, double y, double progress, bool showing, string? previous, double turn)
    {
        double w = ActualWidth;
        double slide = (1 - EaseOut(progress)) * w * (showing ? 1 : -1);
        dc.PushOpacity(progress);
        dc.PushTransform(new TranslateTransform(slide, 0));
        var band = new Rect(0, y, w, 52);
        dc.DrawRectangle(BandBrush, null, band);
        dc.PushClip(new RectangleGeometry(band));
        double cy = y + 26;
        if (previous != null && turn < 1 && previous != text)
        {
            double e = EaseOut(turn);
            Draw.CenteredText(dc, previous, 24, new Point(w / 2 - e * w, cy), Dip, maxWidth: w - 24);
            Draw.CenteredText(dc, text, 24, new Point(w / 2 + (1 - e) * w, cy), Dip, maxWidth: w - 24);
        }
        else
        {
            Draw.CenteredText(dc, text, 24, new Point(w / 2, cy), Dip, maxWidth: w - 24);
        }
        dc.Pop();
        dc.Pop();
        dc.Pop();
    }

    private static double EaseOut(double t) => 1 - Math.Pow(1 - Math.Clamp(t, 0, 1), 3);

    // ------------------------------------------------------------ win screen

    private const double BurstInterval = 0.8;
    private const double BurstLife = 1.9;

    private static readonly Brush FloorBrush = Draw.Frozen(new LinearGradientBrush(
        Color.FromArgb(225, 0x08, 0x08, 0x4D), Color.FromArgb(225, 0x17, 0x17, 0x94), 90));
    private static readonly Brush TickerBrush = Draw.Frozen(new SolidColorBrush(Color.FromRgb(0xC2, 0xC2, 0xC2)));

    /// <summary>Starfield above a blue floor; the stats slide toward you along the floor, a fact ticks across the top.</summary>
    private void DrawWin(DrawingContext dc, Rect area, double t)
    {
        dc.PushOpacity(Math.Min(1, t / 0.6));
        dc.DrawRectangle(Brushes.Black, null, area);
        Draw.ImageFill(dc, Sprites.Get("bg_starfield"), area, 0.9);
        double horizon = area.Height * EffectSpec.Horizon;
        dc.DrawRectangle(FloorBrush, null, new Rect(0, horizon, area.Width, area.Height - horizon));

        DrawFireworks(dc, area, t);

        dc.PushOpacity(0.4);
        dc.DrawImage(Sprites.Get(_game.Kind.LogoImage()), new Rect(12, 56, 64, 64));
        dc.Pop();

        DrawCrawl(dc, area);
        DrawTicker(dc, area, t);
        dc.Pop();
    }

    /// <summary>Each stats line lies on the floor and slides from the horizon toward you, growing as it comes.
    /// Drag up or down to scrub it back and forth.</summary>
    private void DrawCrawl(DrawingContext dc, Rect area)
    {
        var lines = _game.WinLines();
        double h = area.Height, horizon = h * EffectSpec.Horizon, floor = h - horizon;
        var face = new Typeface(EffectSpec.TitleFont, FontStyles.Normal, FontWeights.Normal, FontStretches.Normal);
        dc.PushClip(new RectangleGeometry(area));
        for (int i = 0; i < lines.Count; i++)
        {
            double d = EffectSpec.CrawlDistance(i, _crawlScroll, lines.Count);
            if (d > EffectSpec.DFar) continue;
            double y = horizon + floor / d;
            double size = h * EffectSpec.Font / d * (i < 2 ? 1.15 : 1);
            if (y - size > h + size) continue;
            // Laid out once at a fixed size and scaled, so the line keeps its exact shape as it grows
            // (re-laying it out at every size makes it shimmy sideways).
            var text = new FormattedText(lines[i], System.Globalization.CultureInfo.CurrentUICulture,
                FlowDirection.LeftToRight, face, 100, Brushes.White, Dip);
            double k = size / 100;
            dc.PushOpacity(Math.Clamp((EffectSpec.DFar - d) / 1.0, 0, 1));
            dc.PushTransform(new MatrixTransform(k, 0, 0, k, area.Width / 2, y));
            // baseline sits on the line's spot on the floor
            dc.DrawText(text, new Point(-text.Width / 2, -text.Baseline));
            dc.Pop();
            dc.Pop();
        }
        dc.Pop();
    }

    /// <summary>The fact, a phrase at a time: each slides in from the right, holds, then slides off to the left.</summary>
    private void DrawTicker(DrawingContext dc, Rect area, double t)
    {
        if (_phrases.Count == 0) return;
        double tc = t % EffectSpec.TickerCycle(_phrases.Count);
        double size = Math.Clamp(area.Width * 0.05, 15, 26);
        var face = new Typeface(EffectSpec.TitleFont, FontStyles.Normal, FontWeights.Normal, FontStretches.Normal);
        for (int j = 0; j < _phrases.Count; j++)
        {
            if (EffectSpec.TickerOffset(j, tc) is not double x) continue;
            var text = new FormattedText(_phrases[j], System.Globalization.CultureInfo.CurrentUICulture,
                FlowDirection.LeftToRight, face, size, TickerBrush, Dip);
            dc.DrawText(text, new Point(area.Width / 2 + x * area.Width - text.Width / 2, 45 - text.Height / 2));
        }
    }

    private static void DrawFireworks(DrawingContext dc, Rect area, double t)
    {
        int newest = (int)(t / BurstInterval);
        int oldest = Math.Max(0, newest - (int)(BurstLife / BurstInterval) - 1);
        for (int burst = oldest; burst <= newest; burst++)
        {
            double age = t - burst * BurstInterval;
            if (age < 0 || age >= BurstLife) continue;
            var rng = new SeededGenerator((ulong)burst * 7919UL);
            double R() => (rng.Next() % 1000UL) / 1000.0;
            double ox = area.Width * (0.15 + 0.7 * R());
            double oy = area.Height * (0.12 + 0.4 * R());
            var brush = FireworkBrushes[(int)(rng.Next() % (ulong)FireworkBrushes.Length)];
            double speed = Math.Min(area.Width, area.Height) * (0.22 + 0.12 * R());
            double fade = 1 - age / BurstLife;
            double s = 18 * (0.5 + fade) / 2;
            dc.PushOpacity(fade);
            for (int p = 0; p < 36; p++)
            {
                double angle = p / 36.0 * Math.PI * 2;
                double x = ox + Math.Cos(angle) * speed * age;
                double y = oy + Math.Sin(angle) * speed * age + 60 * age * age;
                dc.DrawEllipse(brush, null, new Point(x, y), s, s);
            }
            dc.Pop();
        }
    }

    // ------------------------------------------------------------ mouse / touch

    protected override void OnMouseLeftButtonDown(MouseButtonEventArgs e)
    {
        base.OnMouseLeftButtonDown(e);
        Focus();
        if (_game.ShowWin)
        {
            // Drag up or down to scrub the stats back and forth.
            _crawlDragging = true;
            _crawlDragY = e.GetPosition(this).Y;
            _crawlDragTime = DateTime.UtcNow;
            _crawlDragVelocity = 0;
            CaptureMouse();
            e.Handled = true;
            return;
        }
        _ = Layout;
        _downAt = e.GetPosition(this);
        _pressed = true;
        _lifted = false;
        _dragOffset = new Vector();
        var hit = _placements.Where(p => p.Rect.Contains(_downAt)).OrderByDescending(p => p.Z).Cast<CardPlacement?>().FirstOrDefault();
        _hitId = hit?.Card.Id;
        _dragIds = hit is CardPlacement h && h.Pile.Kind != PileKind.Stock ? _game.DraggableRun(h.Card.Id) ?? new List<int>() : new List<int>();
        CaptureMouse();
        e.Handled = true;
    }

    protected override void OnMouseMove(MouseEventArgs e)
    {
        base.OnMouseMove(e);
        if (_crawlDragging)
        {
            double y = e.GetPosition(this).Y;
            var now = DateTime.UtcNow;
            double floor = ActualHeight * (1 - EffectSpec.Horizon);
            double ds = (y - _crawlDragY) / Math.Max(floor, 1) * EffectSpec.DragScale;
            double dt = Math.Max((now - _crawlDragTime).TotalSeconds, 0.001);
            _crawlScroll += ds;
            _crawlDragVelocity = _crawlDragVelocity * 0.6 + ds / dt * 0.4;
            _crawlDragY = y;
            _crawlDragTime = now;
            return;
        }
        if (!_pressed) return;
        _dragOffset = e.GetPosition(this) - _downAt;
        if (!_lifted && _dragIds.Count > 0 && _dragOffset.Length > 6)
        {
            _lifted = true;
            _game.PlayPickup();
        }
        if (_lifted) InvalidateVisual();
    }

    protected override void OnMouseLeftButtonUp(MouseButtonEventArgs e)
    {
        base.OnMouseLeftButtonUp(e);
        if (_crawlDragging)
        {
            _crawlDragging = false;
            _crawlVelocity = Math.Clamp(_crawlDragVelocity, -8, 8);
            ReleaseMouseCapture();
            e.Handled = true;
            return;
        }
        if (!_pressed) return;
        _pressed = false;
        ReleaseMouseCapture();
        var offset = e.GetPosition(this) - _downAt;
        var layout = Layout;

        if (offset.Length < 8)
        {
            _lifted = false;
            if (_hitId is int tapped) _game.TapCard(tapped);
            else if (layout.SlotRect(PileRef.Stock).Contains(_downAt)) _game.TapStock();
        }
        else if (_lifted)
        {
            var leadId = _dragIds[0];
            var lead = _placements.FirstOrDefault(p => p.Card.Id == leadId);
            // Keep the cards where the finger left them so they glide to the new spot (or back).
            foreach (var cardId in _dragIds)
            {
                var pl = _placements.FirstOrDefault(p => p.Card.Id == cardId);
                _pos[cardId] = pl.Rect.TopLeft + offset;
            }
            _lifted = false;
            var moved = lead.Rect;
            moved.Offset(offset);
            _game.Drop(leadId, layout.DropCandidates(moved, _game.Board));
        }
        _lifted = false;
        _dragIds = new List<int>();
        InvalidateVisual();
        e.Handled = true;
    }

    protected override void OnLostMouseCapture(MouseEventArgs e)
    {
        base.OnLostMouseCapture(e);
        _crawlDragging = false;
        if (_pressed)
        {
            _pressed = false;
            _lifted = false;
            _dragIds = new List<int>();
            InvalidateVisual();
        }
    }
}
