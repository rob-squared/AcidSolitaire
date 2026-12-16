using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace AcidSolitaire.Data;

/// <summary>
/// Supplies the game background: a built-in texture, one chosen picture, or a random picture from a folder.
/// </summary>
public sealed class WallpaperManager
{
    private static readonly string[] Extensions = { ".jpg", ".jpeg", ".png", ".bmp", ".gif", ".tif", ".tiff", ".jfif", ".webp" };

    private readonly AppSettings _settings;
    private readonly Random _random = new();

    /// <summary>The picture shown in Photo or Folder mode.</summary>
    public ImageSource? Photo { get; private set; }

    public event Action? Changed;

    public WallpaperManager(AppSettings settings)
    {
        _settings = settings;
        if (_settings.WallpaperMode != WallpaperMode.Builtin && File.Exists(_settings.CurrentPhoto))
            Photo = Load(_settings.CurrentPhoto);
    }

    public void UseBuiltin(string id)
    {
        _settings.BuiltinWallpaper = id;
        _settings.WallpaperMode = WallpaperMode.Builtin;
        Changed?.Invoke();
    }

    public bool UsePhoto(string path)
    {
        var img = Load(path);
        if (img == null) return false;
        Photo = img;
        _settings.CurrentPhoto = path;
        _settings.WallpaperMode = WallpaperMode.Photo;
        Changed?.Invoke();
        return true;
    }

    /// <summary>Uses a folder of pictures (including sub-folders). Returns how many pictures were found.</summary>
    public int UseFolder(string folder)
    {
        int count = PicturesIn(folder).Count;
        if (count == 0) return 0;
        _settings.FolderPath = folder;
        _settings.FolderTitle = new DirectoryInfo(folder).Name;
        _settings.WallpaperMode = WallpaperMode.Folder;
        ShuffleFromFolder();
        return count;
    }

    /// <summary>Called after every win.</summary>
    public void RandomizeForWin()
    {
        if (_settings.RandomWallpaperOnWin) Shuffle();
    }

    public void Shuffle()
    {
        switch (_settings.WallpaperMode)
        {
            case WallpaperMode.Folder:
                ShuffleFromFolder();
                break;
            case WallpaperMode.Builtin:
                var others = BuiltinWallpaper.All.Where(w => w.Id != _settings.BuiltinWallpaper).ToArray();
                if (others.Length > 0) _settings.BuiltinWallpaper = others[_random.Next(others.Length)].Id;
                Changed?.Invoke();
                break;
        }
    }

    public static List<string> PicturesIn(string folder)
    {
        try
        {
            if (!Directory.Exists(folder)) return new List<string>();
            var options = new EnumerationOptions { RecurseSubdirectories = true, IgnoreInaccessible = true };
            return Directory.EnumerateFiles(folder, "*", options)
                .Where(f => Extensions.Contains(Path.GetExtension(f).ToLowerInvariant()))
                .ToList();
        }
        catch
        {
            return new List<string>();
        }
    }

    private void ShuffleFromFolder()
    {
        var files = PicturesIn(_settings.FolderPath);
        if (files.Count == 0) return;
        if (files.Count > 1) files.Remove(_settings.CurrentPhoto);
        // Try a few in case one can't be decoded.
        for (int attempt = 0; attempt < 5 && files.Count > 0; attempt++)
        {
            var pick = files[_random.Next(files.Count)];
            var img = Load(pick);
            if (img != null)
            {
                Photo = img;
                _settings.CurrentPhoto = pick;
                Changed?.Invoke();
                return;
            }
            files.Remove(pick);
        }
    }

    /// <summary>Loads a picture scaled to about screen size, turned the right way up using its EXIF orientation.</summary>
    public static ImageSource? Load(string path)
    {
        try
        {
            byte[] bytes = File.ReadAllBytes(path);
            int orientation = 1;
            try
            {
                using var ms0 = new MemoryStream(bytes);
                var frame = BitmapFrame.Create(ms0, BitmapCreateOptions.DelayCreation, BitmapCacheOption.None);
                if (frame.Metadata is BitmapMetadata meta && meta.ContainsQuery("/app1/ifd/{ushort=274}"))
                {
                    orientation = Convert.ToInt32(meta.GetQuery("/app1/ifd/{ushort=274}"));
                }
            }
            catch { /* no EXIF */ }

            var bmp = new BitmapImage();
            bmp.BeginInit();
            bmp.CacheOption = BitmapCacheOption.OnLoad;
            bmp.StreamSource = new MemoryStream(bytes);
            bmp.DecodePixelHeight = 2000;
            bmp.EndInit();
            bmp.Freeze();

            double angle = orientation switch { 3 => 180, 6 => 90, 8 => 270, _ => 0 };
            if (angle == 0) return bmp;
            var rotated = new TransformedBitmap(bmp, new RotateTransform(angle));
            rotated.Freeze();
            return rotated;
        }
        catch
        {
            return null;
        }
    }
}
