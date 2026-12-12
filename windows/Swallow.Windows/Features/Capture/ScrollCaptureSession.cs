using Avalonia;
using Avalonia.Platform;
using Avalonia.Threading;
using SkiaSharp;
using Swallow.Windows.Contracts;
using Swallow.Windows.Infrastructure.Imaging;
using Swallow.Windows.Features.Common;

namespace Swallow.Windows.Features.Capture;

public sealed class ScrollCaptureSession : IDisposable
{
    private readonly IScreenCaptureService _screenCapture;
    private readonly IOutputStore _output;
    private readonly IClipboardService _clipboard;
    private readonly SKBitmap _initial;
    private readonly PixelRect _captureRegion;
    private readonly PixelRect _screenBounds;
    private readonly double _scale;
    private readonly ScrollStitcher _stitcher;
    private readonly ScrollCaptureHud _hud;
    private readonly DispatcherTimer _timer;
    private bool _busy;
    private bool _finished;

    private ScrollCaptureSession(IScreenCaptureService screenCapture, IOutputStore output,
        IClipboardService clipboard, SKBitmap initial, PixelRect captureRegion, PixelRect screenBounds, double scale)
    {
        _screenCapture = screenCapture;
        _output = output;
        _clipboard = clipboard;
        _initial = initial;
        _captureRegion = captureRegion;
        _screenBounds = screenBounds;
        _scale = scale;
        _stitcher = new ScrollStitcher(initial);
        _hud = new ScrollCaptureHud(Finish, Cancel);
        _timer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(180) };
        _timer.Tick += (_, _) => CaptureTick();
    }

    public static void Start(IScreenCaptureService screenCapture, IOutputStore output,
        IClipboardService clipboard, SKBitmap initial, PixelRect captureRegion, PixelRect screenBounds, double scale)
    {
        var session = new ScrollCaptureSession(
            screenCapture, output, clipboard, initial, captureRegion, screenBounds, scale);
        session.Begin();
    }

    private void Begin()
    {
        _hud.ShowAt(_captureRegion, _screenBounds, _scale);
        _hud.SetStatus($"滚动页面以拼接 · {_stitcher.Height} px");
        _timer.Start();
    }

    private void CaptureTick()
    {
        if (_finished || _busy)
        {
            return;
        }

        _busy = true;
        try
        {
            var frame = _screenCapture.CaptureRegion(_captureRegion);
            var appended = _stitcher.Append(frame);
            frame.Dispose();
            if (appended > 0)
            {
                _hud.SetStatus($"已拼接 {_stitcher.Height} px");
            }

            if (_stitcher.Height >= ScrollStitcher.MaximumHeight)
            {
                Finish();
            }
        }
        catch (Exception ex)
        {
            _hud.SetStatus("截图失败：" + ex.Message);
        }
        finally
        {
            _busy = false;
        }
    }

    private void Finish()
    {
        if (_finished)
        {
            return;
        }

        _finished = true;
        _timer.Stop();
        try
        {
            _hud.Close();
            var png = _stitcher.EncodePng();
            var preview = new ScrollPreviewWindow(png, _output, _clipboard);
            preview.Show();
            preview.Activate();
        }
        catch (Exception ex)
        {
            ErrorWindow.Show("长截图失败", ex.Message);
        }
        finally
        {
            Dispose();
        }
    }

    private void Cancel()
    {
        if (_finished)
        {
            return;
        }

        _finished = true;
        _timer.Stop();
        _hud.Close();
        Dispose();
    }

    public void Dispose()
    {
        _timer.Stop();
        _hud.Close();
        _stitcher.Dispose();
        _initial.Dispose();
    }
}
