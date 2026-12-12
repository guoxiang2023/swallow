using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Avalonia.Platform;
using Avalonia.Threading;
using Swallow.Windows.Contracts;
using Swallow.Windows.Features.Common;

namespace Swallow.Windows.Features.Capture;

public sealed class PinnedWindow : Window
{
    private static readonly List<PinnedWindow> OpenWindows = new();
    private readonly byte[] _png;
    private readonly Bitmap _bitmap;
    private readonly IOutputStore _output;
    private readonly IClipboardService _clipboard;

    public PinnedWindow(byte[] png, PixelRect screenBounds, double screenScale,
        IOutputStore output, IClipboardService clipboard)
    {
        _png = png;
        _output = output;
        _clipboard = clipboard;
        using var stream = new MemoryStream(png, writable: false);
        _bitmap = new Bitmap(stream);

        var logicalWidth = _bitmap.PixelSize.Width / Math.Max(0.1, screenScale);
        var logicalHeight = _bitmap.PixelSize.Height / Math.Max(0.1, screenScale);
        var maxWidth = screenBounds.Width / Math.Max(0.1, screenScale) * 0.75;
        var maxHeight = screenBounds.Height / Math.Max(0.1, screenScale) * 0.75;
        var factor = Math.Min(1, Math.Min(maxWidth / logicalWidth, maxHeight / logicalHeight));
        Width = Math.Max(1, logicalWidth * factor);
        Height = Math.Max(1, logicalHeight * factor);

        Title = "Swallow 贴图";
        WindowDecorations = WindowDecorations.None;
        CanResize = false;
        ShowInTaskbar = false;
        Topmost = true;
        WindowStartupLocation = WindowStartupLocation.Manual;
        Background = new SolidColorBrush(Color.Parse("#202124"));
        Position = new PixelPoint(
            screenBounds.X + (screenBounds.Width - (int)(Width * screenScale)) / 2,
            screenBounds.Y + (screenBounds.Height - (int)(Height * screenScale)) / 2);

        var image = new Image
        {
            Source = _bitmap,
            Stretch = Stretch.Fill,
        };
        var border = new Border
        {
            BorderBrush = new SolidColorBrush(Color.Parse("#66FFFFFF")),
            BorderThickness = new Thickness(1),
            Child = image,
            Background = Brushes.Black,
        };
        Content = border;

        var menu = new ContextMenu();
        var copy = new MenuItem { Header = "复制" };
        var save = new MenuItem { Header = "保存" };
        var close = new MenuItem { Header = "关闭" };
        copy.Click += async (_, _) => await CopyAsync();
        save.Click += (_, _) => Save();
        close.Click += (_, _) => Close();
        menu.Items.Add(copy);
        menu.Items.Add(save);
        menu.Items.Add(close);
        border.ContextMenu = menu;

        border.PointerPressed += (_, e) =>
        {
            if (e.GetCurrentPoint(this).Properties.IsLeftButtonPressed)
            {
                if (e.ClickCount == 2)
                {
                    Close();
                    return;
                }

                BeginMoveDrag(e);
            }
        };
        KeyDown += (_, e) =>
        {
            if (e.Key == Key.Escape)
            {
                Close();
            }
        };
        Closed += (_, _) =>
        {
            OpenWindows.Remove(this);
            _bitmap.Dispose();
        };
        OpenWindows.Add(this);
    }

    private async Task CopyAsync()
    {
        try
        {
            await _clipboard.CopyImageAsync(this, _png);
        }
        catch (Exception ex)
        {
            ErrorWindow.Show("复制失败", ex.Message);
        }
    }

    private void Save()
    {
        try
        {
            _output.SaveScreenshot(_png);
        }
        catch (Exception ex)
        {
            ErrorWindow.Show("保存失败", ex.Message);
        }
    }

    public static void ShowPinned(byte[] png, PixelRect screenBounds, double screenScale,
        IOutputStore output, IClipboardService clipboard)
    {
        Dispatcher.UIThread.Post(() =>
        {
            var window = new PinnedWindow(png, screenBounds, screenScale, output, clipboard);
            window.Show();
        });
    }
}
