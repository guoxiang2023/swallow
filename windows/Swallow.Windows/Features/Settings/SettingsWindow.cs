using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Swallow.Windows.Contracts;
using Swallow.Windows.Domain.Settings;

namespace Swallow.Windows.Features.Settings;

public sealed record SettingsResult(string HotKeyId, bool StartAtLogin);

public sealed class SettingsWindow : Window
{
    private readonly List<(HotKeyDefinition Definition, RadioButton Button)> _hotKeys = new();

    private readonly IStartupService _startup;

    public SettingsWindow(AppSettings current, IStartupService startup, Func<SettingsResult, bool> save)
    {
        _startup = startup;
        Title = "Swallow 设置";
        Width = 430;
        Height = 330;
        CanResize = false;
        Topmost = true;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        Background = new SolidColorBrush(Color.Parse("#202124"));

        var hotKeyPanel = new StackPanel { Spacing = 6 };
        foreach (var definition in HotKeyDefinition.All)
        {
            var radio = new RadioButton
            {
                Content = definition.Display,
                GroupName = "global-hotkey",
                IsChecked = definition.Id == current.HotKeyId,
                Foreground = Brushes.White,
            };
            _hotKeys.Add((definition, radio));
            hotKeyPanel.Children.Add(radio);
        }

        var startupCheckBox = new CheckBox
        {
            Content = "开机时启动 Swallow",
            IsChecked = _startup.IsEnabled(),
            Foreground = Brushes.White,
        };
        var cancel = new Button { Content = "取消", Padding = new Thickness(18, 6) };
        var ok = new Button
        {
            Content = "保存",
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
            Margin = new Thickness(22),
            Spacing = 12,
            Children =
            {
                new TextBlock
                {
                    Text = "全局快捷键",
                    FontSize = 15,
                    Foreground = Brushes.White,
                },
                new TextBlock
                {
                    Text = "快捷键在 Windows 全局生效；如果与微信等应用冲突，可切换预设。",
                    FontSize = 12,
                    TextWrapping = TextWrapping.Wrap,
                    Foreground = new SolidColorBrush(Color.Parse("#AAB1BC")),
                },
                hotKeyPanel,
                startupCheckBox,
                buttons,
            },
        };
        Content = panel;

        cancel.Click += (_, _) => Close();
        ok.Click += (_, _) =>
        {
            var selected = _hotKeys.FirstOrDefault(pair => pair.Button.IsChecked == true).Definition
                ?? HotKeyDefinition.Default;
            if (save(new SettingsResult(selected.Id, startupCheckBox.IsChecked == true)))
            {
                Close();
            }
        };
    }
}
