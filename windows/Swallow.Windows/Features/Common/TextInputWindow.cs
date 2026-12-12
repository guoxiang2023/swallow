using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;

namespace Swallow.Windows.Features.Common;

public static class TextInputWindow
{
    public static async Task<string?> ShowAsync(Window owner)
    {
        var textBox = new TextBox
        {
            PlaceholderText = "输入文字",
            AcceptsReturn = false,
            MinHeight = 38,
            FontSize = 15,
        };
        var cancel = new Button { Content = "取消", Padding = new Thickness(18, 6) };
        var ok = new Button
        {
            Content = "确定",
            Padding = new Thickness(18, 6),
            Background = new SolidColorBrush(Color.Parse("#FF3B30")),
            Foreground = Brushes.White,
        };

        var buttons = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            HorizontalAlignment = HorizontalAlignment.Right,
            Spacing = 8,
            Children = { cancel, ok },
        };
        var panel = new StackPanel
        {
            Margin = new Thickness(18),
            Spacing = 12,
            Children =
            {
                new TextBlock
                {
                    Text = "在截图内添加文字",
                    Foreground = new SolidColorBrush(Color.Parse("#E8EAED")),
                    FontSize = 14,
                },
                textBox,
                buttons,
            },
        };
        var window = new Window
        {
            Title = "输入文字",
            Width = 420,
            Height = 190,
            CanResize = false,
            Topmost = true,
            WindowStartupLocation = WindowStartupLocation.CenterOwner,
            Background = new SolidColorBrush(Color.Parse("#202124")),
            Content = panel,
        };

        cancel.Click += (_, _) => window.Close(null);
        ok.Click += (_, _) => window.Close(textBox.Text);
        textBox.KeyDown += (_, e) =>
        {
            if (e.Key == Avalonia.Input.Key.Enter)
            {
                window.Close(textBox.Text);
                e.Handled = true;
            }
        };

        return await window.ShowDialog<string?>(owner);
    }
}
