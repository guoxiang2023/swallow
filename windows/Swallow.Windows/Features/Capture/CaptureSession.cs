using System.Runtime.Versioning;
using Avalonia;
using Avalonia.Controls;
using SkiaSharp;
using Swallow.Windows.Domain.Annotations;
using Swallow.Windows.Domain.Capture;
using Swallow.Windows.Domain.Recording;
using Swallow.Windows.Features.Common;
using Swallow.Windows.Infrastructure.Imaging;

namespace Swallow.Windows.Features.Capture;

[SupportedOSPlatform("windows")]
public sealed class CaptureSession : IDisposable
{
    private readonly CaptureServices _services;
    private readonly Action _onClosed;
    private readonly List<CapturedScreen> _captures = new();
    private readonly List<CaptureOverlayWindow> _windows = new();
    private CaptureOverlayWindow? _active;
    private bool _completing;
    private bool _completed;
    private bool _closed;

    public CaptureSession(CaptureServices services, Action onClosed)
    {
        _services = services;
        _onClosed = onClosed;
    }

    public CaptureServices Services => _services;

    public bool IsClosingAll { get; private set; }

    public void Start()
    {
        try
        {
            _captures.AddRange(_services.ScreenCapture.CaptureAll());
            foreach (var capture in _captures)
            {
                var window = new CaptureOverlayWindow(this, capture);
                _windows.Add(window);
                window.Show();
            }

            // Give the primary overlay initial keyboard focus, but leave
            // _active unset so the first pointer press closes all other
            // frozen-screen overlays as documented.
            var initial = _windows.FirstOrDefault(window => window.Capture.Screen.IsPrimary)
                ?? _windows.FirstOrDefault();
            initial?.Activate();
        }
        catch
        {
            CloseAll();
            throw;
        }
    }

    public void BeginInteraction(CaptureOverlayWindow window)
    {
        if (_completing || _completed)
        {
            return;
        }

        if (ReferenceEquals(_active, window))
        {
            return;
        }

        _active = window;
        IsClosingAll = true;
        foreach (var other in _windows.Where(item => !ReferenceEquals(item, window)).ToArray())
        {
            other.Close();
        }

        IsClosingAll = false;
        window.Activate();
    }

    public void Cancel(CaptureOverlayWindow window)
    {
        if (_completed)
        {
            return;
        }

        _completed = true;
        CloseAll();
    }

    public void WindowClosed(CaptureOverlayWindow window) => _windows.Remove(window);

    public void StartRecording(CaptureOverlayWindow window, Rect selection, RecordingOptions options)
    {
        if (_completed)
        {
            return;
        }

        if (_services.Recording.IsExitRequested)
        {
            ErrorWindow.Show("无法开始录屏", "Swallow 正在退出，录屏文件仍在保存。");
            return;
        }

        if (_services.Recording.HasActiveRecording)
        {
            ErrorWindow.Show("无法开始录屏", "已有录屏或录音正在进行，请先停止并等待保存完成。");
            return;
        }

        _completed = true;
        var screen = window.Capture.Screen;
        var scale = window.Capture.Scale;
        CloseAll();
        try
        {
            if (!_services.Recording.TryStartScreenRecording(screen, selection, scale, options))
            {
                ErrorWindow.Show("无法开始录屏", "已有录屏正在进行或正在保存，请先停止并等待保存完成。");
            }
        }
        catch (Exception ex)
        {
            ErrorWindow.Show("录屏启动失败", ex.Message);
        }
    }

    public void LongCapture(CaptureOverlayWindow window, SKBitmap initial, PixelRect region)
    {
        if (_completed)
        {
            initial.Dispose();
            return;
        }

        _completed = true;
        var screenBounds = window.Capture.Bounds;
        var scale = window.Capture.Scale;
        CloseAll();
        ScrollCaptureSession.Start(
            _services.ScreenCapture,
            _services.Output,
            _services.Clipboard,
            initial,
            region,
            screenBounds,
            scale);
    }

    public void Pin(CaptureOverlayWindow window, byte[] png)
    {
        if (_completed)
        {
            return;
        }

        _completed = true;
        var bounds = window.Capture.Bounds;
        var scale = window.Capture.Scale;
        CloseAll();
        PinnedWindow.ShowPinned(png, bounds, scale, _services.Output, _services.Clipboard);
    }

    public async Task CompleteAsync(CaptureOverlayWindow window, Rect selection,
        AnnotationDocument document, CompletionKind kind)
    {
        if (_completed)
        {
            return;
        }

        _completed = true;
        _completing = true;
        try
        {
            var png = _services.Renderer.Render(window.Capture.Image, selection, document, window.Capture.Scale);
            if (kind == CompletionKind.Copy)
            {
                await _services.Clipboard.CopyImageAsync(window, png);
            }

            CloseAll();
            if (kind == CompletionKind.Save)
            {
                _services.Output.SaveScreenshot(png);
            }
        }
        catch (Exception ex)
        {
            CloseAll();
            ErrorWindow.Show("保存截图失败", ex.Message);
        }
        finally
        {
            _completing = false;
        }
    }

    public void Dispose()
    {
        if (_closed)
        {
            return;
        }

        _completed = true;
        CloseAll();
    }

    private void CloseAll()
    {
        if (_closed)
        {
            return;
        }

        _closed = true;
        IsClosingAll = true;
        foreach (var window in _windows.ToArray())
        {
            window.Close();
        }

        _windows.Clear();
        IsClosingAll = false;
        foreach (var capture in _captures)
        {
            capture.Dispose();
        }

        _captures.Clear();
        _onClosed();
    }
}
