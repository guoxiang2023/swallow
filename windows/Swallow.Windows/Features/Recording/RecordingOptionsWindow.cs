using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Swallow.Windows.Domain.Recording;

namespace Swallow.Windows.Features.Recording;

public static class RecordingOptionsWindow
{
    public static async Task<RecordingOptions?> ShowAsync(Window owner)
    {
        var system = new CheckBox
        {
            Content = "录制系统声音",
            IsChecked = true,
            Foreground = Brushes.White,
        };
        var microphone = new CheckBox
        {
            Content = "录制麦克风",
            IsChecked = true,
            Foreground = Brushes.White,
        };
        var cancel = new Button { Content = "取消", Padding = new Thickness(18, 6) };
        var start = new Button
        {
            Content = "开始录制",
            Padding = new Thickness(18, 6),
            Background = new SolidColorBrush(Color.Parse("#FF3B30")),
            Foreground = Brushes.White,
        };
        var buttons = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            HorizontalAlignment = HorizontalAlignment.Right,
            Spacing = 8,
            Children = { cancel, start },
        };
        var panel = new StackPanel
        {
            Margin = new Thickness(22),
            Spacing = 12,
            Children =
            {
                new TextBlock
                {
                    Text = "录屏声音",
                    FontSize = 16,
                    Foreground = Brushes.White,
                },
                new TextBlock
                {
                    Text = "系统声音需要可用的音频输出设备；麦克风首次使用由 Windows 隐私设置控制。",
                    TextWrapping = TextWrapping.Wrap,
                    FontSize = 12,
                    Foreground = new SolidColorBrush(Color.Parse("#AAB1BC")),
                },
                system,
                microphone,
                buttons,
            },
        };
        var window = new Window
        {
            Title = "Swallow 录屏",
            Width = 430,
            Height = 250,
            CanResize = false,
            Topmost = true,
            WindowStartupLocation = WindowStartupLocation.CenterOwner,
            Background = new SolidColorBrush(Color.Parse("#202124")),
            Content = panel,
        };

        cancel.Click += (_, _) => window.Close(null);
        start.Click += (_, _) => window.Close(new RecordingOptions(
            system.IsChecked == true,
            microphone.IsChecked == true));
        return await window.ShowDialog<RecordingOptions?>(owner);
    }
}
