using System.Windows;
using System.Windows.Input;
using System.Windows.Media;
using AcidSolitaire.Data;
using AcidSolitaire.Model;

namespace AcidSolitaire.UI;

/// <summary>Collection screen: drifting wall of giant cards with the three game logos.</summary>
public sealed class MenuSurface : FrameworkElement
{
    private readonly SoundManager _sound;
    private TimeSpan _lastFrame = TimeSpan.Zero;
    private double _now;
    private GameKind? _pressed;
    private double _pressedAt;
    private bool _selecting;

    public event Action<GameKind>? GameSelected;

    private static readonly Brush RedBrush = Draw.Frozen(new SolidColorBrush(Color.FromRgb(242, 51, 26)));
    private static readonly Pen CardPen = Draw.Frozen(new Pen(Brushes.Black, 3));

    public MenuSurface(SoundManager sound)
    {
        _sound = sound;
        Cursor = Cursors.Arrow;
        ClipToBounds = true;
        RenderOptions.SetBitmapScalingMode(this, BitmapScalingMode.HighQuality);
        Loaded += (_, _) => CompositionTarget.Rendering += OnFrame;
        Unloaded += (_, _) => CompositionTarget.Rendering -= OnFrame;
    }

    private double Dip => VisualTreeHelper.GetDpi(this).PixelsPerDip;

    private void OnFrame(object? sender, EventArgs e)
    {
        if (e is not RenderingEventArgs re || re.RenderingTime == _lastFrame) return;
        double dt = _lastFrame == TimeSpan.Zero ? 0.016 : Math.Min((re.RenderingTime - _lastFrame).TotalSeconds, 0.1);
        _lastFrame = re.RenderingTime;
        _now += dt;
        InvalidateVisual();
    }

    private double LogoSize => Math.Min(Math.Min(ActualWidth * 0.44, ActualHeight * 0.24), 260);

    /// <summary>Center of each logo circle, relative to the middle of the screen.</summary>
    private static (GameKind Kind, double X, double Y, bool TitleAbove, double Phase)[] Logos(double d) => new[]
    {
        (GameKind.Spider, 0.0, -0.38 * d, true, 1.0),
        (GameKind.Solitaire, -0.5 * d, 0.42 * d, false, -1.0),
        (GameKind.Freecell, 0.5 * d, 0.42 * d, false, 0.5),
    };

    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth, h = ActualHeight;
        var area = new Rect(0, 0, w, h);
        dc.DrawRectangle(Brushes.Black, null, area);
        DrawCardWall(dc, w, h);

        var glow = new RadialGradientBrush
        {
            Center = new Point(0.5, 0),
            GradientOrigin = new Point(0.5, 0),
            RadiusX = 0.9 * h / Math.Max(w, 1),
            RadiusY = 0.9,
        };
        glow.GradientStops.Add(new GradientStop(Color.FromArgb(90, 255, 255, 255), 0));
        glow.GradientStops.Add(new GradientStop(Color.FromArgb(0, 255, 255, 255), 0.5));
        glow.GradientStops.Add(new GradientStop(Color.FromArgb(140, 0, 0, 0), 1));
        dc.DrawRectangle(glow, null, area);

        // Collection title and AcidSolitaire logo
        var title = Sprites.Get("title_collection");
        double tw = Math.Min(w * 0.8, 420), tth = tw * title.Height / Math.Max(title.Width, 1);
        dc.DrawImage(title, new Rect((w - tw) / 2, 24, tw, tth));
        var rm = Sprites.Get("redmercury_logo");
        double rw = Math.Min(w * 0.86, 334), rh = rw * rm.Height / Math.Max(rm.Width, 1);   // image is trimmed to the logo, so this centres it
        dc.PushOpacity(0.85);
        dc.DrawImage(rm, new Rect((w - rw) / 2, h - rh - 20, rw, rh));
        dc.Pop();

        // Three game logos
        double d = LogoSize;
        var shadow = Sprites.Get("logo_shadow");
        foreach (var (kind, lx, ly, titleAbove, phase) in Logos(d))
        {
            double bob = Math.Sin(_now * Math.PI / 2.2) * 4 * phase;
            var c = new Point(w / 2 + lx, h / 2 + ly + bob);
            double scale = 1;
            if (_pressed == kind)
            {
                double t = Math.Clamp((_now - _pressedAt) / 0.15, 0, 1);
                scale = 1 + 0.15 * Math.Sin(t * Math.PI / 2);
            }
            dc.PushTransform(new ScaleTransform(scale, scale, c.X, c.Y));
            double sd = d * 1.17;
            dc.DrawImage(shadow, new Rect(c.X - sd / 2 + d * 0.03, c.Y - sd / 2 + d * 0.05, sd, sd));
            dc.DrawImage(Sprites.Get(kind.LogoImage()), new Rect(c.X - d / 2, c.Y - d / 2, d, d));
            var label = Sprites.Get(kind.TitleTextImage());
            double lh = d * 0.14, lw = label.Width * lh / Math.Max(label.Height, 1);
            double labelY = titleAbove ? c.Y - d / 2 - lh - 2 : c.Y + d / 2 + 2;
            dc.DrawImage(label, new Rect(c.X - lw / 2, labelY, lw, lh));
            dc.Pop();
        }
    }

    private void DrawCardWall(DrawingContext dc, double w, double h)
    {
        double cardW = Math.Max(w / 3.4, 90);
        double cardH = cardW * 1.4;
        const double gap = 8;
        double rowH = cardH + gap, colW = cardW + gap;
        int cols = (int)(w / colW) + 3, rows = (int)(h / rowH) + 3;
        double vy = 14, vx = 6;
        double shiftY = (_now * vy) % rowH, shiftX = (_now * vx) % colW;
        int rowBase = (int)(_now * vy / rowH), colBase = (int)(_now * vx / colW);
        double corner = cardW * 0.07;
        double fontSize = cardH * 0.36;

        for (int r = 0; r < rows; r++)
        {
            for (int c = 0; c < cols; c++)
            {
                long seed = (r + rowBase) * 31L + (c + colBase) * 7L;
                long n = ((seed * 2_654_435_761L) % 52 + 52) % 52;
                var suit = SuitInfo.All[n / 13];
                int rank = (int)(n % 13) + 1;
                string label = new Card(0, suit, rank, true).RankName + suit.Symbol();
                double x = c * colW - shiftX - colW, y = r * rowH - shiftY - rowH;
                var rect = new Rect(x, y, cardW, cardH);
                dc.DrawRoundedRectangle(Brushes.White, CardPen, rect, corner, corner);
                var text = Draw.Text(label, fontSize, suit.IsRed() ? RedBrush : Brushes.Black, Dip, FontWeights.Light);
                dc.DrawText(text, new Point(x + (cardW - text.Width) / 2, y + (cardH - text.Height) / 2));
            }
        }
    }

    protected override void OnMouseLeftButtonUp(MouseButtonEventArgs e)
    {
        base.OnMouseLeftButtonUp(e);
        if (_selecting) return;
        var p = e.GetPosition(this);
        double d = LogoSize;
        // Check the front-most logos first (Freecell and Solitaire overlap Spider).
        foreach (var (kind, lx, ly, _, _) in Logos(d).Reverse())
        {
            var c = new Point(ActualWidth / 2 + lx, ActualHeight / 2 + ly);
            if ((p - c).Length <= d / 2) { Select(kind); break; }
        }
    }

    private async void Select(GameKind kind)
    {
        _selecting = true;
        _pressed = kind;
        _pressedAt = _now;
        await Task.Delay(250);
        _pressed = null;
        _selecting = false;
        GameSelected?.Invoke(kind);
    }
}
