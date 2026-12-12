using Avalonia.Controls;
using Avalonia.Media.Imaging;
using Avalonia.Input.Platform;
using Swallow.Windows.Contracts;

namespace Swallow.Windows.Infrastructure.Platform;

public sealed class ClipboardService : IClipboardService
{
    public async Task CopyTextAsync(TopLevel topLevel, string text)
    {
        var clipboard = topLevel.Clipboard ?? throw new InvalidOperationException("系统剪贴板不可用。");
        await clipboard.SetTextAsync(text);
        await clipboard.FlushAsync();
    }

    public async Task CopyImageAsync(TopLevel topLevel, byte[] png)
    {
        var clipboard = topLevel.Clipboard ?? throw new InvalidOperationException("系统剪贴板不可用。");
        using var stream = new MemoryStream(png, writable: false);
        using var bitmap = new Bitmap(stream);
        await clipboard.SetBitmapAsync(bitmap);
        // Avalonia's Windows clipboard can expose the bitmap lazily. Flush while
        // the Bitmap is still alive so the OS materializes it for other apps.
        await clipboard.FlushAsync();
    }
}
