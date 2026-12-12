using Avalonia;
using Avalonia.Controls;
using Avalonia.Input.Platform;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Swallow.Windows.Contracts;
using Swallow.Windows.Features.Common;

namespace Swallow.Windows.Features.Capture;

public sealed class ScrollPreviewWindow : Window
{
    private readonly byte[] _png;
    private readonly Bitmap _bitmap;
    private readonly IOutputStore _output;
    private readonly IClipboardService _clipboard;

    public ScrollPreviewWindow(byte[] png, IOutputStore output, IClipboardService clipboard)
    {
        _png = png;
        _output = output;
        _clipboard = clipboard;
        using var stream = new MemoryStream(png, writable: false);
        _bitmap = new Bitmap(stream);

        Title = "Swallow 长截图";
        Width = 900;
        Height = 720;
        MinWidth = 520;
        MinHeight = 320;
        Topmost = true;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        Background = new SolidColorBrush(Color.Parse("#181A1E"));

        var imageWidth = 840d;
        var imageHeight = _bitmap.PixelSize.Height * (imageWidth / _bitmap.PixelSize.Width);
        var image = new Image
        {
            Source = _bitmap,
            Width = imageWidth,
            Height = imageHeight,
            Stretch = Stretch.Fill,
            HorizontalAlignment = HorizontalAlignment.Center,
        };
        var scroll = new ScrollViewer
        {
            Content = image,
            HorizontalScrollBarVisibility = Avalonia.Controls.Primitives.ScrollBarVisibility.Disabled,
            VerticalScrollBarVisibility = Avalonia.Controls.Primitives.ScrollBarVisibility.Auto,
            Padding = new Thickness(10),
        };
        var copy = new Button { Content = "复制", Padding = new Thickness(18, 6) };
        var save = new Button
        {
            Content = "保存",
            Padding = new Thickness(18, 6),
            Background = new SolidColorBrush(Color.Parse("#2E9E5B")),
            Foreground = Brushes.White,
        };
        var close = new Button { Content = "关闭", Padding = new Thickness(18, 6) };
        var buttons = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            HorizontalAlignment = HorizontalAlignment.Right,
            Spacing = 8,
            Margin = new Thickness(12),
            Children = { copy, save, close },
        };
        var root = new Grid
        {
            RowDefinitions = new RowDefinitions("*,Auto"),
            Children = { scroll, buttons },
        };
        Grid.SetRow(scroll, 0);
        Grid.SetRow(buttons, 1);
        Content = root;

        copy.Click += async (_, _) =>
        {
            try
            {
                await _clipboard.CopyImageAsync(this, _png);
            }
            catch (Exception ex)
            {
                ErrorWindow.Show("复制失败", ex.Message);
            }
        };
        save.Click += (_, _) =>
        {
            try
            {
                _output.SaveScreenshot(_png);
            }
            catch (Exception ex)
            {
                ErrorWindow.Show("保存失败", ex.Message);
            }
        };
        close.Click += (_, _) => Close();
        KeyDown += (_, e) =>
        {
            if (e.Key == Avalonia.Input.Key.Escape)
            {
                Close();
            }
        };
        Closed += (_, _) => _bitmap.Dispose();
    }
}
