using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Platform;
using Avalonia.Threading;
using Swallow.Windows.Infrastructure.Platform;

namespace Swallow.Windows.Features.Capture;

public sealed class ScrollCaptureHud : Window
{
    private readonly Action _finish;
    private readonly Action _cancel;
    private readonly TextBlock _statusText;

    public ScrollCaptureHud(Action finish, Action cancel)
    {
        _finish = finish;
        _cancel = cancel;
        Width = 390;
        Height = 68;
        WindowDecorations = WindowDecorations.None;
        CanResize = false;
        ShowInTaskbar = false;
        ShowActivated = false;
        Topmost = true;
        WindowStartupLocation = WindowStartupLocation.Manual;
        Background = new SolidColorBrush(Color.Parse("#E61E1E1E"));

        _statusText = new TextBlock
        {
            Text = "滚动页面以拼接长图",
            Foreground = Brushes.White,
            FontSize = 13,
            VerticalAlignment = VerticalAlignment.Center,
            TextTrimming = TextTrimming.CharacterEllipsis,
        };
        var finishButton = new Button
        {
            Content = "完成",
            Padding = new Thickness(15, 5),
            Background = new SolidColorBrush(Color.Parse("#2E9E5B")),
            Foreground = Brushes.White,
            CornerRadius = new CornerRadius(5),
        };
        var cancelButton = new Button
        {
            Content = "取消",
            Padding = new Thickness(15, 5),
            Foreground = Brushes.White,
            Background = Brushes.Transparent,
            BorderThickness = new Thickness(0),
            CornerRadius = new CornerRadius(5),
        };
        finishButton.Click += (_, _) => _finish();
        cancelButton.Click += (_, _) => _cancel();

        var buttons = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            Spacing = 4,
            VerticalAlignment = VerticalAlignment.Center,
            Children = { cancelButton, finishButton },
        };
        var root = new Grid
        {
            Margin = new Thickness(14, 8, 10, 8),
            ColumnDefinitions = new ColumnDefinitions("*,Auto"),
        };
        Grid.SetColumn(_statusText, 0);
        Grid.SetColumn(buttons, 1);
        root.Children.Add(_statusText);
        root.Children.Add(buttons);

        Content = new Border
        {
            BorderBrush = new SolidColorBrush(Color.Parse("#55FFFFFF")),
            BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(9),
            Child = root,
        };

        KeyDown += (_, e) =>
        {
            if (e.Key == Avalonia.Input.Key.Escape)
            {
                _cancel();
            }
            else if (e.Key == Avalonia.Input.Key.Enter)
            {
                _finish();
            }
        };
        Closed += (_, _) => _cancel();
    }

    public void SetStatus(string text)
    {
        Dispatcher.UIThread.Post(() => _statusText.Text = text);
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
            // The HUD is still positioned outside the capture area on normal layouts.
        }
    }
}
