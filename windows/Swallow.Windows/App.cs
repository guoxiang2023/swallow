using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.ApplicationLifetimes;
using Avalonia.Themes.Fluent;
using Swallow.Windows.Composition;

namespace Swallow.Windows;

public sealed class App : Application
{
    private TrayApplication? _tray;

    public override void Initialize()
    {
        Styles.Add(new FluentTheme());
    }

    public override void OnFrameworkInitializationCompleted()
    {
        if (ApplicationLifetime is IClassicDesktopStyleApplicationLifetime desktop)
        {
            desktop.ShutdownMode = ShutdownMode.OnExplicitShutdown;
            _tray = new TrayApplication(desktop);
            _tray.Start();
        }

        base.OnFrameworkInitializationCompleted();
    }
}
