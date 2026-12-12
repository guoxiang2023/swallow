using Avalonia.Controls;

namespace Swallow.Windows.Contracts;

public interface IClipboardService
{
    Task CopyTextAsync(TopLevel topLevel, string text);
    Task CopyImageAsync(TopLevel topLevel, byte[] png);
}
