using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using AcidSolitaire.Game;
using AcidSolitaire.Model;

namespace AcidSolitaire.UI;

/// <summary>Pick a card and it flashes on the board (face-down cards peek face-up for a moment).</summary>
public sealed class CardFinderWindow : Window
{
    public CardFinderWindow(GameController game)
    {
        Title = "Card Finder";
        SizeToContent = SizeToContent.WidthAndHeight;
        ResizeMode = ResizeMode.NoResize;
        WindowStartupLocation = WindowStartupLocation.CenterOwner;
        ShowInTaskbar = false;

        var grid = new UniformGrid { Rows = 4, Columns = 13, Margin = new Thickness(10) };
        foreach (var suit in SuitInfo.All)
        {
            for (int rank = 1; rank <= 13; rank++)
            {
                var card = new Card(0, suit, rank, true);
                var img = new System.Windows.Controls.Image
                {
                    Source = Sprites.Get(card.ImageName(game.Settings.CardStyle)),
                    Width = 43,
                    Height = 60,
                    Stretch = Stretch.Fill,
                    Margin = new Thickness(2, 3, 2, 3),
                    Cursor = Cursors.Hand,
                    ToolTip = $"{card.RankName}{suit.Symbol()}",
                };
                RenderOptions.SetBitmapScalingMode(img, BitmapScalingMode.HighQuality);
                int r = rank;
                var s = suit;
                img.MouseLeftButtonUp += (_, _) =>
                {
                    Close();
                    game.Find(r, s);
                };
                grid.Children.Add(img);
            }
        }
        Content = grid;
        KeyDown += (_, e) => { if (e.Key == Key.Escape) Close(); };
    }
}
