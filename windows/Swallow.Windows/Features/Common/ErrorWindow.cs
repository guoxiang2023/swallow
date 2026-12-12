using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;

namespace Swallow.Windows.Features.Common;

internal static class ErrorWindow
{
    public static void Show(string title, string message)
    {
        var text = new TextBlock
        {
            Text = message,
            TextWrapping = TextWrapping.Wrap,
            Foreground = Brushes.White,
            Margin = new Thickness(0, 0, 0, 14),
        };
        var close = new Button
        {
            Content = "确定",
            HorizontalAlignment = HorizontalAlignment.Right,
            Padding = new Thickness(18, 6),
        };
        var panel = new StackPanel
        {
            Margin = new Thickness(20),
            Children = { text, close },
        };
        var window = new Window
        {
            Title = title,
            Width = 420,
            Height = 180,
            CanResize = false,
            Topmost = true,
            WindowStartupLocation = WindowStartupLocation.CenterScreen,
            Background = new SolidColorBrush(Color.Parse("#202124")),
            Content = panel,
        };
        close.Click += (_, _) => window.Close();
        window.Show();
    }
}
