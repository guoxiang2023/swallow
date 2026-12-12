using Avalonia;
using Avalonia.Platform;
using SkiaSharp;
using Swallow.Windows.Domain.Capture;

namespace Swallow.Windows.Contracts;

public interface IScreenCaptureService
{
    IReadOnlyList<CapturedScreen> CaptureAll();
    SKBitmap CaptureRegion(PixelRect bounds);
}
