using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.Versioning;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Platform;
using SkiaSharp;
using Swallow.Windows.Contracts;
using Swallow.Windows.Domain.Capture;
using DrawingBitmap = System.Drawing.Bitmap;
using DrawingGraphics = System.Drawing.Graphics;
using DrawingPixelFormat = System.Drawing.Imaging.PixelFormat;
using DrawingSize = System.Drawing.Size;

namespace Swallow.Windows.Infrastructure.Capture;

[SupportedOSPlatform("windows")]
public sealed class ScreenCaptureService : IScreenCaptureService
{
    public IReadOnlyList<CapturedScreen> CaptureAll()
    {
        if (!OperatingSystem.IsWindows())
        {
            throw new PlatformNotSupportedException("屏幕采集仅支持 Windows。");
        }

        var screens = GetScreens();
        var captures = new List<CapturedScreen>(screens.Count);
        try
        {
            foreach (var screen in screens.OrderByDescending(item => item.IsPrimary))
            {
                captures.Add(Capture(screen));
            }
        }
        catch
        {
            foreach (var capture in captures)
            {
                capture.Dispose();
            }

            throw;
        }

        return captures;
    }

    public SKBitmap CaptureRegion(PixelRect bounds)
    {
        if (bounds.Width <= 0 || bounds.Height <= 0)
        {
            throw new InvalidOperationException("截图区域无效。");
        }

        using var bitmap = new DrawingBitmap(bounds.Width, bounds.Height, DrawingPixelFormat.Format32bppRgb);
        using (var graphics = DrawingGraphics.FromImage(bitmap))
        {
            graphics.CopyFromScreen(bounds.X, bounds.Y, 0, 0, new DrawingSize(bounds.Width, bounds.Height),
                CopyPixelOperation.SourceCopy);
        }

        using var stream = new MemoryStream();
        bitmap.Save(stream, ImageFormat.Png);
        return SKBitmap.Decode(stream.ToArray()) ?? throw new InvalidOperationException("无法解码屏幕区域。");
    }

    private static IReadOnlyList<Screen> GetScreens()
    {
        // Avalonia exposes the screen list on a TopLevel. A hidden probe window avoids
        // needing a visible main window in this tray-only application.
        var probe = new Window
        {
            Width = 1,
            Height = 1,
            Opacity = 0,
            ShowInTaskbar = false,
            WindowStartupLocation = WindowStartupLocation.Manual,
            Position = new PixelPoint(0, 0),
            WindowDecorations = WindowDecorations.None,
        };

        try
        {
            probe.Show();
            var screens = probe.Screens.All.ToList();
            if (screens.Count == 0)
            {
                throw new InvalidOperationException("没有检测到显示器。");
            }

            return screens;
        }
        finally
        {
            probe.Close();
        }
    }

    private static CapturedScreen Capture(Screen screen)
    {
        var bounds = screen.Bounds;
        if (bounds.Width <= 0 || bounds.Height <= 0)
        {
            throw new InvalidOperationException($"显示器 {screen.DisplayName} 的尺寸无效。");
        }

        using var bitmap = new DrawingBitmap(bounds.Width, bounds.Height, DrawingPixelFormat.Format32bppRgb);
        using (var graphics = DrawingGraphics.FromImage(bitmap))
        {
            graphics.CopyFromScreen(bounds.X, bounds.Y, 0, 0, new DrawingSize(bounds.Width, bounds.Height),
                CopyPixelOperation.SourceCopy);
        }

        using var stream = new MemoryStream();
        bitmap.Save(stream, ImageFormat.Png);
        return CapturedScreen.FromPng(screen, stream.ToArray());
    }
}
