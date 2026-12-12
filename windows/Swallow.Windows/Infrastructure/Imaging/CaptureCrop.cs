using Avalonia;
using Avalonia.Platform;
using SkiaSharp;

namespace Swallow.Windows.Infrastructure.Imaging;

public static class CaptureCrop
{
    public static SKBitmap Crop(SKBitmap source, Rect selection, double scale)
    {
        var left = (int)Math.Floor(selection.X * scale);
        var top = (int)Math.Floor(selection.Y * scale);
        var right = (int)Math.Ceiling(selection.Right * scale);
        var bottom = (int)Math.Ceiling(selection.Bottom * scale);
        left = Math.Clamp(left, 0, source.Width);
        top = Math.Clamp(top, 0, source.Height);
        right = Math.Clamp(right, left + 1, source.Width);
        bottom = Math.Clamp(bottom, top + 1, source.Height);

        var output = new SKBitmap(new SKImageInfo(right - left, bottom - top, SKColorType.Bgra8888, SKAlphaType.Premul));
        using var canvas = new SKCanvas(output);
        canvas.DrawBitmap(source,
            new SKRect(left, top, right, bottom),
            new SKRect(0, 0, output.Width, output.Height));
        return output;
    }

    public static PixelRect ToScreenPixels(PixelRect screen, Rect selection, double scale)
    {
        var left = screen.X + (int)Math.Round(selection.X * scale);
        var top = screen.Y + (int)Math.Round(selection.Y * scale);
        var right = screen.X + (int)Math.Round(selection.Right * scale);
        var bottom = screen.Y + (int)Math.Round(selection.Bottom * scale);
        left = Math.Clamp(left, screen.X, screen.Right - 1);
        top = Math.Clamp(top, screen.Y, screen.Bottom - 1);
        right = Math.Clamp(right, left + 1, screen.Right);
        bottom = Math.Clamp(bottom, top + 1, screen.Bottom);
        return new PixelRect(left, top, right - left, bottom - top);
    }
}
