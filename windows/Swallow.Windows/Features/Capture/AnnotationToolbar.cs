using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Swallow.Windows.Domain.Annotations;

namespace Swallow.Windows.Features.Capture;

public sealed class AnnotationToolbar : Border
{
    private static readonly IBrush ButtonForeground = new SolidColorBrush(Color.Parse("#E8EAED"));
    private static readonly IBrush SelectedBackground = new SolidColorBrush(Color.Parse("#66FF3B30"));
    private static readonly IBrush ToolbarBackground = new SolidColorBrush(Color.Parse("#E61E1E1E"));
    private readonly Dictionary<ToolKind, Button> _toolButtons = new();

    public AnnotationToolbar(
        Action<ToolKind> onTool,
        Action onUndo,
        Action onCopy,
        Action onSave,
        Action onClose,
        Action onOcr,
        Action onPin,
        Action onLong,
        Action onRecord)
    {
        Background = ToolbarBackground;
        BorderBrush = new SolidColorBrush(Color.Parse("#55FFFFFF"));
        BorderThickness = new Thickness(1);
        CornerRadius = new CornerRadius(10);
        Padding = new Thickness(5);
        BoxShadow = new BoxShadows(new BoxShadow
        {
            Blur = 18,
            OffsetY = 4,
            Color = Color.FromArgb(120, 0, 0, 0),
        });

        var panel = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            Spacing = 2,
        };

        AddTool(panel, "矩形", ToolKind.Rectangle, onTool);
        AddTool(panel, "椭圆", ToolKind.Ellipse, onTool);
        AddTool(panel, "箭头", ToolKind.Arrow, onTool);
        AddTool(panel, "画笔", ToolKind.Pen, onTool);
        AddTool(panel, "马赛克", ToolKind.Mosaic, onTool);
        AddTool(panel, "文字", ToolKind.Text, onTool);
        panel.Children.Add(Separator());
        AddAction(panel, "OCR", onOcr);
        AddAction(panel, "贴图", onPin);
        AddAction(panel, "长截图", onLong);
        AddAction(panel, "录屏", onRecord, "#FFFF6B6B");
        panel.Children.Add(Separator());
        AddAction(panel, "撤销", onUndo);
        panel.Children.Add(Separator());
        AddAction(panel, "复制", onCopy, "#CCFF3B30");
        AddAction(panel, "保存", onSave);
        AddAction(panel, "×", onClose, "#FFFF6B6B");
        Child = panel;
    }

    public void SetTool(ToolKind tool)
    {
        foreach (var pair in _toolButtons)
        {
            pair.Value.Background = pair.Key == tool ? SelectedBackground : Brushes.Transparent;
        }
    }

    private void AddTool(Panel panel, string text, ToolKind tool, Action<ToolKind> onTool)
    {
        var button = CreateButton(text);
        button.Click += (_, _) => onTool(tool);
        _toolButtons[tool] = button;
        panel.Children.Add(button);
    }

    private void AddAction(Panel panel, string text, Action action, string? foreground = null)
    {
        var button = CreateButton(text, foreground);
        button.Click += (_, _) => action();
        panel.Children.Add(button);
    }

    private static Button CreateButton(string text, string? foreground = null) => new()
    {
        Content = text,
        Foreground = foreground is null
            ? ButtonForeground
            : new SolidColorBrush(Color.Parse(foreground)),
        Background = Brushes.Transparent,
        BorderThickness = new Thickness(0),
        Padding = new Thickness(8, 5),
        FontSize = 13,
        CornerRadius = new CornerRadius(5),
        HorizontalContentAlignment = HorizontalAlignment.Center,
        VerticalContentAlignment = VerticalAlignment.Center,
    };

    private static Border Separator() => new()
    {
        Width = 1,
        Height = 20,
        Margin = new Thickness(4, 3),
        Background = new SolidColorBrush(Color.Parse("#44FFFFFF")),
    };
}
