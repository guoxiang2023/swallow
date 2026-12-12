using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;

namespace Swallow.Windows.Features.Recording;

public sealed class AudioRecordingHud : Window
{
    private readonly Action _pauseResume;
    private readonly Action _stop;
    private readonly TextBlock _elapsedText;
    private readonly TextBlock _statusText;
    private readonly Button _pauseButton;
    private readonly Button _stopButton;
    private readonly AudioLevelMeter _meter;
    private bool _complete;

    public AudioRecordingHud(Action pauseResume, Action stop)
    {
        _pauseResume = pauseResume;
        _stop = stop;
        Width = 430;
        Height = 150;
        WindowDecorations = WindowDecorations.None;
        CanResize = false;
        ShowInTaskbar = false;
        Topmost = true;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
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
            Text = "录音中",
            Foreground = new SolidColorBrush(Color.Parse("#AAB1BC")),
            FontSize = 12,
            VerticalAlignment = VerticalAlignment.Center,
        };
        _meter = new AudioLevelMeter
        {
            Height = 42,
            HorizontalAlignment = HorizontalAlignment.Stretch,
        };
        _pauseButton = new Button
        {
            Content = "暂停",
            Padding = new Thickness(14, 5),
            Foreground = Brushes.White,
            Background = new SolidColorBrush(Color.Parse("#33373D")),
            BorderThickness = new Thickness(0),
            CornerRadius = new CornerRadius(5),
        };
        _stopButton = new Button
        {
            Content = "停止",
            Padding = new Thickness(14, 5),
            Foreground = Brushes.White,
            Background = new SolidColorBrush(Color.Parse("#FF3B30")),
            BorderThickness = new Thickness(0),
            CornerRadius = new CornerRadius(5),
        };
        _pauseButton.Click += (_, _) => _pauseResume();
        _stopButton.Click += (_, _) => _stop();

        var top = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            Spacing = 8,
            Children = { dot, _elapsedText, _statusText },
        };
        var actions = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            HorizontalAlignment = HorizontalAlignment.Right,
            Spacing = 6,
            Children = { _pauseButton, _stopButton },
        };
        var panel = new StackPanel
        {
            Margin = new Thickness(16, 12),
            Spacing = 10,
            Children = { top, _meter, actions },
        };
        Content = new Border
        {
            BorderBrush = new SolidColorBrush(Color.Parse("#55FFFFFF")),
            BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(10),
            Child = panel,
        };
        Closed += (_, _) =>
        {
            if (!_complete)
            {
                _stop();
            }
        };
    }

    public void SetLevel(double level) => _meter.AddLevel(level);

    public void SetElapsed(TimeSpan elapsed) =>
        _elapsedText.Text = elapsed.TotalHours >= 1
            ? $"{(int)elapsed.TotalHours:00}:{elapsed.Minutes:00}:{elapsed.Seconds:00}"
            : $"{elapsed.Minutes:00}:{elapsed.Seconds:00}";

    public void SetPaused(bool paused)
    {
        _pauseButton.Content = paused ? "继续" : "暂停";
        _statusText.Text = paused ? "已暂停" : "录音中";
    }

    public void SetStatus(string status) => _statusText.Text = status;

    public void Complete(string path)
    {
        _complete = true;
        _pauseButton.IsEnabled = false;
        _stopButton.IsEnabled = false;
        _statusText.Text = "已保存到 " + path;
    }

    public void Fail(string message)
    {
        _complete = true;
        _pauseButton.IsEnabled = false;
        _stopButton.IsEnabled = false;
        _statusText.Text = "录音失败：" + message;
    }
}
