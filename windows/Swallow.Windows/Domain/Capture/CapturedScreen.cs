using Avalonia;
using Avalonia.Media.Imaging;
using Avalonia.Platform;
using SkiaSharp;

namespace Swallow.Windows.Domain.Capture;

public sealed class CapturedScreen : IDisposable
{
    public CapturedScreen(Screen screen, SKBitmap image, Bitmap preview)
    {
        Screen = screen;
        Image = image;
        Preview = preview;
    }

    public Screen Screen { get; }
    public SKBitmap Image { get; }
    public Bitmap Preview { get; }
    public PixelRect Bounds => Screen.Bounds;
    public double Scale => Screen.Scaling;
    public string DisplayName => Screen.DisplayName ?? "显示器";
    public int PixelWidth => Image.Width;
    public int PixelHeight => Image.Height;

    public static CapturedScreen FromPng(Screen screen, byte[] png)
    {
        var image = SKBitmap.Decode(png) ?? throw new InvalidOperationException("无法解码屏幕图像。");
        using var stream = new MemoryStream(png, writable: false);
        var preview = new Bitmap(stream);
        return new CapturedScreen(screen, image, preview);
    }

    public void Dispose()
    {
        Image.Dispose();
        Preview.Dispose();
    }
}
