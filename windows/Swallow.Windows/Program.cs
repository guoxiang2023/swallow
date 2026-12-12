using Avalonia;
using Swallow.Windows.Infrastructure.Platform;

namespace Swallow.Windows;

internal static class Program
{
    [STAThread]
    public static void Main(string[] args)
    {
        if (SelfTest.TryRun(args))
        {
            return;
        }

        Win32.TryEnableDpiAwareness();
        BuildAvaloniaApp().StartWithClassicDesktopLifetime(args);
    }

    public static AppBuilder BuildAvaloniaApp() =>
        AppBuilder.Configure<App>()
            .UsePlatformDetect()
            .LogToTrace();
}
