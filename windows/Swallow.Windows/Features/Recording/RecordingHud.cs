using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Platform;
using Swallow.Windows.Infrastructure.Platform;

namespace Swallow.Windows.Features.Recording;

public sealed class RecordingHud : Window
{
    private readonly Action _pauseResume;
    private readonly Action _stop;
    private readonly TextBlock _elapsedText;
    private readonly TextBlock _statusText;
    private readonly Button _pauseButton;
    private readonly Button _stopButton;
    private bool _complete;

    public RecordingHud(Action pauseResume, Action stop)
    {
        _pauseResume = pauseResume;
        _stop = stop;
        Width = 410;
        Height = 76;
        WindowDecorations = WindowDecorations.None;
        CanResize = false;
        ShowInTaskbar = false;
        ShowActivated = false;
        Topmost = true;
        WindowStartupLocation = WindowStartupLocation.Manual;
        Background = new SolidColorBrush(Color.Parse("#E61E1E1E"));

        var dot = new Border
        {
            Width = 9,
            Height = 9,
            CornerRadius = new CornerRadius(5),
            Background = new SolidColorBrush(Color.Parse("#FF3B30")),
            VerticalAlignment = VerticalAlignment.Center,
        };
        _elapsedText = new TextBlock
        {
            Text = "00:00",
            Foreground = Brushes.White,
            FontSize = 15,
            FontFamily = new FontFamily("Consolas"),
            VerticalAlignment = VerticalAlignment.Center,
        };
        _statusText = new TextBlock
        {
            Text = "录制中",
            Foreground = new SolidColorBrush(Color.Parse("#AAB1BC")),
            FontSize = 12,
            VerticalAlignment = VerticalAlignment.Center,
            TextTrimming = TextTrimming.CharacterEllipsis,
        };
        _pauseButton = new Button
        {
            Content = "暂停",
            Padding = new Thickness(12, 5),
            Foreground = Brushes.White,
            Background = new SolidColorBrush(Color.Parse("#33373D")),
            BorderThickness = new Thickness(0),
            CornerRadius = new CornerRadius(5),
        };
        _stopButton = new Button
        {
            Content = "停止",
            Padding = new Thickness(12, 5),
            Foreground = Brushes.White,
            Background = new SolidColorBrush(Color.Parse("#FF3B30")),
            BorderThickness = new Thickness(0),
            CornerRadius = new CornerRadius(5),
        };
        _pauseButton.Click += (_, _) => _pauseResume();
        _stopButton.Click += (_, _) => _stop();

        var info = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            Spacing = 8,
            VerticalAlignment = VerticalAlignment.Center,
            Children = { dot, _elapsedText, _statusText },
        };
        var buttons = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            Spacing = 5,
            VerticalAlignment = VerticalAlignment.Center,
            Children = { _pauseButton, _stopButton },
        };
        var root = new Grid
        {
            Margin = new Thickness(14, 10, 10, 10),
            ColumnDefinitions = new ColumnDefinitions("*,Auto"),
        };
        Grid.SetColumn(info, 0);
        Grid.SetColumn(buttons, 1);
        root.Children.Add(info);
        root.Children.Add(buttons);
        Content = new Border
        {
            BorderBrush = new SolidColorBrush(Color.Parse("#55FFFFFF")),
            BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(9),
            Child = root,
        };

        Closed += (_, _) =>
        {
            if (!_complete)
            {
                _stop();
            }
        };
    }

    public void SetElapsed(TimeSpan elapsed)
    {
        _elapsedText.Text = elapsed.TotalHours >= 1
            ? $"{(int)elapsed.TotalHours:00}:{elapsed.Minutes:00}:{elapsed.Seconds:00}"
            : $"{elapsed.Minutes:00}:{elapsed.Seconds:00}";
    }

    public void SetPaused(bool paused)
    {
        _pauseButton.Content = paused ? "继续" : "暂停";
        _statusText.Text = paused ? "已暂停" : "录制中";
    }

    public void SetStatus(string status)
    {
        _statusText.Text = status;
    }

    public void Complete()
    {
        _complete = true;
        _pauseButton.IsEnabled = false;
        _stopButton.IsEnabled = false;
        _statusText.Text = "已保存";
    }

    public void Fail(string message)
    {
        _complete = true;
        _pauseButton.IsEnabled = false;
        _stopButton.IsEnabled = false;
        _statusText.Text = "录制失败";
    }

    public void ShowAt(PixelRect captureRegion, PixelRect screenBounds, double scale)
    {
        var width = (int)Math.Round(Width * scale);
        var height = (int)Math.Round(Height * scale);
        var x = captureRegion.X + (captureRegion.Width - width) / 2;
        var y = captureRegion.Bottom + (int)Math.Round(10 * scale);
        if (y + height > screenBounds.Bottom - 8)
        {
            y = captureRegion.Y - height - (int)Math.Round(10 * scale);
        }

        x = Math.Clamp(x, screenBounds.X + 8, Math.Max(screenBounds.X + 8, screenBounds.Right - width - 8));
        y = Math.Clamp(y, screenBounds.Y + 8, Math.Max(screenBounds.Y + 8, screenBounds.Bottom - height - 8));
        Position = new PixelPoint(x, y);
        Show();
        try
        {
            var handle = TryGetPlatformHandle();
            if (handle is not null)
            {
                Win32.TryExcludeFromCapture(handle.Handle);
            }
        }
        catch
        {
            // Position still keeps the bar outside the normal capture rectangle.
        }
    }
}
