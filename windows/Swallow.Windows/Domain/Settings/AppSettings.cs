namespace Swallow.Windows.Domain.Settings;

public sealed class AppSettings
{
    public string HotKeyId { get; set; } = HotKeyDefinition.Default.Id;
    public bool StartAtLogin { get; set; }
}
