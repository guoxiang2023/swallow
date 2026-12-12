namespace Swallow.Windows.Domain.Settings;

public sealed record HotKeyDefinition(string Id, uint Modifiers, uint VirtualKey, string Display)
{
    private const uint ModAlt = 0x0001;
    private const uint ModControl = 0x0002;
    private const uint ModShift = 0x0004;

    public static readonly HotKeyDefinition CtrlAltA = new(
        "ctrl-alt-a", ModControl | ModAlt, 0x41, "Ctrl+Alt+A");

    public static readonly HotKeyDefinition CtrlShiftA = new(
        "ctrl-shift-a", ModControl | ModShift, 0x41, "Ctrl+Shift+A");

    public static readonly HotKeyDefinition AltShiftA = new(
        "alt-shift-a", ModAlt | ModShift, 0x41, "Alt+Shift+A");

    public static readonly IReadOnlyList<HotKeyDefinition> All = new[]
    {
        CtrlAltA,
        CtrlShiftA,
        AltShiftA,
    };

    public static HotKeyDefinition Default => CtrlAltA;

    public static HotKeyDefinition FromId(string? id) =>
        All.FirstOrDefault(item => string.Equals(item.Id, id, StringComparison.OrdinalIgnoreCase)) ?? Default;
}
