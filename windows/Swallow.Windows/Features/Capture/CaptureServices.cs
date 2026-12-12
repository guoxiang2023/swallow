using Swallow.Windows.Contracts;

namespace Swallow.Windows.Features.Capture;

/// <summary>
/// Capture feature dependencies. Keeping them in one immutable bag makes the
/// workflow testable and keeps Avalonia windows free of static service lookup.
/// </summary>
public sealed record CaptureServices(
    IScreenCaptureService ScreenCapture,
    IAnnotationRenderer Renderer,
    IOcrService Ocr,
    IOutputStore Output,
    IClipboardService Clipboard,
    IRecordingCoordinator Recording);
