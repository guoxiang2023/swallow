using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Threading;
using SkiaSharp;
using Swallow.Windows.Domain.Annotations;
using Swallow.Windows.Domain.Capture;
using Swallow.Windows.Features.Common;
using Swallow.Windows.Features.Recording;
using Swallow.Windows.Infrastructure.Imaging;

namespace Swallow.Windows.Features.Capture;

public sealed class CaptureOverlayWindow : Window
{
    private readonly CaptureSession _session;
    private readonly CapturedScreen _capture;
    private readonly CaptureOverlayControl _overlay;
    private readonly AnnotationToolbar _toolbar;
    private readonly Border _toast;
    private readonly TextBlock _toastText;
    private readonly DispatcherTimer _toastTimer;
    private bool _ocrBusy;

    public CaptureOverlayWindow(CaptureSession session, CapturedScreen capture)
    {
        _session = session;
        _capture = capture;
        Title = "Swallow 截图";
        WindowDecorations = WindowDecorations.None;
        CanResize = false;
        ShowInTaskbar = false;
        Topmost = true;
        WindowStartupLocation = WindowStartupLocation.Manual;
        Background = Brushes.Black;
        Position = capture.Bounds.Position;
        Width = Math.Max(1, capture.Bounds.Width / Math.Max(0.1, capture.Scale));
        Height = Math.Max(1, capture.Bounds.Height / Math.Max(0.1, capture.Scale));

        _overlay = new CaptureOverlayControl(this)
        {
            HorizontalAlignment = HorizontalAlignment.Stretch,
            VerticalAlignment = VerticalAlignment.Stretch,
        };
        AnnotationToolbar? toolbar = null;
        toolbar = new AnnotationToolbar(
            SetTool,
            () =>
            {
                _overlay.Undo();
                _overlay.Focus();
            },
            () => Finish(CompletionKind.Copy),
            () => Finish(CompletionKind.Save),
            () => _session.Cancel(this),
            () => _ = OcrSelectionAsync(),
            PinSelection,
            LongCapture,
            () => _ = StartRecordingAsync())
        {
            IsVisible = false,
            HorizontalAlignment = HorizontalAlignment.Left,
            VerticalAlignment = VerticalAlignment.Top,
        };
        _toolbar = toolbar;

        _toastText = new TextBlock
        {
            Text = string.Empty,
            Foreground = Brushes.White,
            FontSize = 13,
        };
        _toast = new Border
        {
            Background = new SolidColorBrush(Color.FromArgb(230, 20, 20, 20)),
            BorderBrush = new SolidColorBrush(Color.FromArgb(80, 255, 255, 255)),
            BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(8),
            Padding = new Thickness(14, 8),
            HorizontalAlignment = HorizontalAlignment.Center,
            VerticalAlignment = VerticalAlignment.Top,
            Margin = new Thickness(0, 20, 0, 0),
            IsHitTestVisible = false,
            IsVisible = false,
            Child = _toastText,
        };
        _toastTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1.8) };
        _toastTimer.Tick += (_, _) =>
        {
            _toastTimer.Stop();
            _toast.IsVisible = false;
        };

        var root = new Grid();
        root.Children.Add(new Image
        {
            Source = capture.Preview,
            Stretch = Stretch.Fill,
            IsHitTestVisible = false,
        });
        root.Children.Add(_overlay);
        root.Children.Add(_toolbar);
        root.Children.Add(_toast);
        Content = root;

        Opened += (_, _) =>
        {
            Activate();
            _overlay.Focus();
        };
        KeyDown += OnKeyDown;
        Closed += (_, _) =>
        {
            _session.WindowClosed(this);
            if (!_session.IsClosingAll)
            {
                _session.Cancel(this);
            }
        };
    }

    public CapturedScreen Capture => _capture;

    public void BeginInteraction()
    {
        _session.BeginInteraction(this);
    }

    public void OnSelectionStarted()
    {
        _toolbar.IsVisible = false;
    }

    public void OnSelectionCompleted()
    {
        _toolbar.IsVisible = true;
        UpdateToolbarPosition();
        _overlay.Focus();
    }

    public void CopySelection()
    {
        Finish(CompletionKind.Copy);
    }

    private void SetTool(ToolKind tool)
    {
        // Match macOS: clicking the active tool (or its shortcut) returns to
        // pointer mode so the selection can be moved/resized again.
        var next = _overlay.Tool == tool ? ToolKind.None : tool;
        _overlay.SetTool(next);
        _toolbar.SetTool(next);
        _overlay.Focus();
    }

    public void OnSelectionChanged()
    {
        if (_toolbar.IsVisible)
        {
            UpdateToolbarPosition();
        }
    }

    private async Task StartRecordingAsync()
    {
        if (!_overlay.HasSelection)
        {
            return;
        }

        if (_session.Services.Recording.IsExitRequested)
        {
            ErrorWindow.Show("无法开始录屏", "Swallow 正在退出，录屏文件仍在保存。");
            return;
        }

        if (_session.Services.Recording.HasActiveRecording)
        {
            ErrorWindow.Show("无法开始录屏", "已有录屏或录音正在进行，请先停止并等待保存完成。");
            return;
        }

        var options = await RecordingOptionsWindow.ShowAsync(this);
        if (options is null)
        {
            _overlay.Focus();
            return;
        }

        _session.StartRecording(this, _overlay.Selection, options);
    }

    private void LongCapture()
    {
        if (!_overlay.HasSelection)
        {
            return;
        }

        SKBitmap? initial = null;
        try
        {
            var selection = _overlay.Selection;
            initial = CaptureCrop.Crop(_capture.Image, selection, _capture.Scale);
            var region = CaptureCrop.ToScreenPixels(_capture.Bounds, selection, _capture.Scale);
            _session.LongCapture(this, initial, region);
            initial = null;
        }
        catch (Exception ex)
        {
            ErrorWindow.Show("长截图失败", ex.Message);
        }
        finally
        {
            initial?.Dispose();
        }
    }

    private void PinSelection()
    {
        if (!_overlay.HasSelection)
        {
            return;
        }

        try
        {
            var png = _session.Services.Renderer.Render(
                _capture.Image, _overlay.Selection, _overlay.Document, _capture.Scale);
            _session.Pin(this, png);
        }
        catch (Exception ex)
        {
            ErrorWindow.Show("贴图失败", ex.Message);
        }
    }

    private async Task OcrSelectionAsync()
    {
        if (_ocrBusy || !_overlay.HasSelection)
        {
            return;
        }

        _ocrBusy = true;
        try
        {
            var png = _session.Services.Renderer.Render(
                _capture.Image, _overlay.Selection, new AnnotationDocument(), _capture.Scale);
            var text = await _session.Services.Ocr.RecognizeAsync(png);
            if (string.IsNullOrWhiteSpace(text))
            {
                ShowToast("未识别到文字");
                return;
            }

            await _session.Services.Clipboard.CopyTextAsync(this, text);
            ShowToast($"已复制文字 · {text.Length} 字");
        }
        catch (Exception ex)
        {
            ShowToast("OCR 失败：" + ex.Message);
        }
        finally
        {
            _ocrBusy = false;
        }
    }

    private void ShowToast(string text)
    {
        _toastText.Text = text;
        _toast.IsVisible = true;
        _toastTimer.Stop();
        _toastTimer.Start();
    }

    public async Task BeginTextInputAsync(Point origin)
    {
        var text = await TextInputWindow.ShowAsync(this);
        if (!string.IsNullOrWhiteSpace(text))
        {
            _overlay.AddText(origin, text);
        }

        _overlay.Focus();
    }

    private void Finish(CompletionKind kind)
    {
        if (!_overlay.HasSelection)
        {
            return;
        }

        _ = _session.CompleteAsync(this, _overlay.Selection, _overlay.Document, kind);
    }

    private void OnKeyDown(object? sender, KeyEventArgs e)
    {
        if (e.Key == Key.Escape)
        {
            _session.Cancel(this);
            e.Handled = true;
            return;
        }

        if (e.Key == Key.Enter)
        {
            Finish(CompletionKind.Copy);
            e.Handled = true;
            return;
        }

        if (e.KeyModifiers.HasFlag(KeyModifiers.Control))
        {
            switch (e.Key)
            {
                case Key.Z:
                    _overlay.Undo();
                    e.Handled = true;
                    break;
                case Key.C:
                    Finish(CompletionKind.Copy);
                    e.Handled = true;
                    break;
                case Key.S:
                    Finish(CompletionKind.Save);
                    e.Handled = true;
                    break;
            }

            return;
        }

        if (e.KeyModifiers != KeyModifiers.None)
        {
            return;
        }

        var tool = e.Key switch
        {
            Key.R => ToolKind.Rectangle,
            Key.O => ToolKind.Ellipse,
            Key.A => ToolKind.Arrow,
            Key.P => ToolKind.Pen,
            Key.M => ToolKind.Mosaic,
            Key.T => ToolKind.Text,
            _ => ToolKind.None,
        };
        if (tool != ToolKind.None)
        {
            SetTool(tool);
            e.Handled = true;
        }
    }

    private void UpdateToolbarPosition()
    {
        _toolbar.Measure(Size.Infinity);
        var size = _toolbar.DesiredSize;
        if (size.Width <= 0 || size.Height <= 0)
        {
            return;
        }

        var selection = _overlay.Selection;
        var width = ClientSize.Width;
        var height = ClientSize.Height;
        if (width <= 0 || height <= 0)
        {
            width = Bounds.Width;
            height = Bounds.Height;
        }

        var x = selection.Center.X - size.Width / 2;
        var y = selection.Bottom + 10;
        if (y + size.Height > height - 8)
        {
            y = selection.Top - size.Height - 10;
        }

        x = Math.Clamp(x, 8, Math.Max(8, width - size.Width - 8));
        y = Math.Clamp(y, 8, Math.Max(8, height - size.Height - 8));
        _toolbar.Margin = new Thickness(x, y, 0, 0);
    }
}
