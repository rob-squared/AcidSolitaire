using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace AcidSolitaire.UI;

/// <summary>
/// Draws an image stretched like the iPhone version's resizable images: the corners keep their natural size
/// (the cap insets, in image pixels = WPF units, since the original art is 1x) and only the middle stretches.
/// Used for the original yellow and orange stats boxes so every platform shows the same art.
/// </summary>
public sealed class NineSlice : FrameworkElement
{
    private readonly BitmapSource _image;
    private readonly int _l, _t, _r, _b;
    private readonly CroppedBitmap?[,] _parts = new CroppedBitmap?[3, 3];

    public NineSlice(BitmapSource image, int left, int top, int right, int bottom)
    {
        _image = image;
        (_l, _t, _r, _b) = (left, top, right, bottom);
        int w = image.PixelWidth, h = image.PixelHeight;
        int[] xs = { 0, _l, w - _r, w }, ys = { 0, _t, h - _b, h };
        for (int row = 0; row < 3; row++)
            for (int col = 0; col < 3; col++)
            {
                int sw = xs[col + 1] - xs[col], sh = ys[row + 1] - ys[row];
                if (sw <= 0 || sh <= 0) continue;
                var part = new CroppedBitmap(image, new Int32Rect(xs[col], ys[row], sw, sh));
                part.Freeze();
                _parts[row, col] = part;
            }
        RenderOptions.SetBitmapScalingMode(this, BitmapScalingMode.HighQuality);
        IsHitTestVisible = false;
    }

    protected override void OnRender(DrawingContext dc)
    {
        double w = ActualWidth, h = ActualHeight;
        double dl = _l, dr = _r, dt = _t, db = _b;
        double sx = Math.Min(1, w / (dl + dr)), sy = Math.Min(1, h / (dt + db));   // shrink corners if the box is tiny
        dl *= sx; dr *= sx; dt *= sy; db *= sy;
        double[] xs = { 0, dl, w - dr, w }, ys = { 0, dt, h - db, h };
        for (int row = 0; row < 3; row++)
            for (int col = 0; col < 3; col++)
            {
                var part = _parts[row, col];
                double rw = xs[col + 1] - xs[col], rh = ys[row + 1] - ys[row];
                if (part == null || rw <= 0 || rh <= 0) continue;
                // a hair of overlap hides seams between the pieces
                dc.DrawImage(part, new Rect(xs[col], ys[row], rw + (col < 2 ? 0.5 : 0), rh + (row < 2 ? 0.5 : 0)));
            }
    }

    /// <summary>The image behind <paramref name="content"/>, with <paramref name="padding"/> around the content.</summary>
    public static Grid Wrap(UIElement content, BitmapSource image, int l, int t, int r, int b, Thickness padding)
    {
        var grid = new Grid();
        grid.Children.Add(new NineSlice(image, l, t, r, b));
        grid.Children.Add(new Border { Padding = padding, Child = content, VerticalAlignment = VerticalAlignment.Center });
        return grid;
    }
}
