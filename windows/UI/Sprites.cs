using System.Globalization;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace AcidSolitaire.UI;

/// <summary>Loads the original art (cards, buttons, logos) by name once and keeps it in memory.</summary>
public static class Sprites
{
    private static readonly Dictionary<string, BitmapSource> Cache = new();

    public static BitmapSource Get(string name)
    {
        if (Cache.TryGetValue(name, out var cached)) return cached;
        BitmapSource result;
        try
        {
            var img = new BitmapImage();
            img.BeginInit();
            img.UriSource = new Uri($"pack://application:,,,/Assets/Images/{name.ToLowerInvariant()}.png", UriKind.Absolute);
            img.CacheOption = BitmapCacheOption.OnLoad;
            img.EndInit();
            img.Freeze();
            result = img;
        }
        catch
        {
            var empty = BitmapSource.Create(1, 1, 96, 96, PixelFormats.Bgra32, null, new byte[4], 4);
            empty.Freeze();
            result = empty;
        }
        Cache[name] = result;
        return result;
    }
}

/// <summary>Small drawing helpers shared by the board, menu and win screen.</summary>
public static class Draw
{
    public static FormattedText Text(string s, double size, Brush brush, double pixelsPerDip, FontWeight? weight = null)
    {
        return new FormattedText(
            s, CultureInfo.CurrentUICulture, FlowDirection.LeftToRight,
            new Typeface(new FontFamily("Segoe UI"), FontStyles.Normal, weight ?? FontWeights.SemiBold, FontStretches.Normal),
            size, brush, pixelsPerDip);
    }

    /// <summary>Draws text centered on a point with a soft dark shadow underneath.</summary>
    public static void CenteredText(DrawingContext dc, string s, double size, Point center, double pixelsPerDip,
        Brush? brush = null, Brush? shadow = null, FontWeight? weight = null, double maxWidth = 0)
    {
        var shadowText = Text(s, size, shadow ?? ShadowBrush, pixelsPerDip, weight);
        var text = Text(s, size, brush ?? Brushes.White, pixelsPerDip, weight);
        double scale = maxWidth > 0 && text.Width > maxWidth ? maxWidth / text.Width : 1;
        if (scale < 1) dc.PushTransform(new ScaleTransform(scale, scale, center.X, center.Y));
        var origin = new Point(center.X - text.Width / 2, center.Y - text.Height / 2);
        dc.DrawText(shadowText, new Point(origin.X + 1, origin.Y + 2));
        dc.DrawText(text, origin);
        if (scale < 1) dc.Pop();
    }

    public static readonly Brush ShadowBrush = Frozen(new SolidColorBrush(Color.FromArgb(190, 0, 0, 0)));

    public static T Frozen<T>(T f) where T : Freezable
    {
        f.Freeze();
        return f;
    }

    /// <summary>Draws an image scaled to cover the rectangle, cropping the overflow (like "fill").</summary>
    public static void ImageFill(DrawingContext dc, ImageSource img, Rect area, double opacity = 1)
    {
        double scale = Math.Max(area.Width / img.Width, area.Height / img.Height);
        double w = img.Width * scale, h = img.Height * scale;
        dc.PushClip(new RectangleGeometry(area));
        if (opacity < 1) dc.PushOpacity(opacity);
        dc.DrawImage(img, new Rect(area.X + (area.Width - w) / 2, area.Y + (area.Height - h) / 2, w, h));
        if (opacity < 1) dc.Pop();
        dc.Pop();
    }
}
