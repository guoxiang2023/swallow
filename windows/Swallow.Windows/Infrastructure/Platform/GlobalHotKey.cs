using System.Runtime.InteropServices;
using Avalonia.Threading;
using Swallow.Windows.Contracts;
using Swallow.Windows.Domain.Settings;

namespace Swallow.Windows.Infrastructure.Platform;

/// <summary>
/// Registers a global hotkey in a message-only window.
/// </summary>
public sealed class GlobalHotKey : IGlobalHotKey
{
    private const int WmHotKey = 0x0312;
    private const int HotKeyId = 0x5357;
    private const uint ModNoRepeat = 0x4000;
    private static readonly IntPtr HwndMessage = new(-3);

    private readonly Action _callback;
    private readonly WndProc _wndProc;
    private IntPtr _hwnd;
    private string? _className;
    private IntPtr _hInstance;
    private bool _registered;

    public GlobalHotKey(Action callback)
    {
        _callback = callback;
        _wndProc = WindowProc;
    }

    public HotKeyDefinition? Current { get; private set; }

    public bool Register(HotKeyDefinition definition)
    {
        if (!OperatingSystem.IsWindows())
        {
            return false;
        }

        try
        {
            if (!EnsureWindow())
            {
                return false;
            }

            var old = Current;
            if (_registered)
            {
                UnregisterHotKey(_hwnd, HotKeyId);
                _registered = false;
            }

            if (RegisterHotKey(_hwnd, HotKeyId, definition.Modifiers | ModNoRepeat, definition.VirtualKey))
            {
                Current = definition;
                _registered = true;
                return true;
            }

            // Keep the previous shortcut working if the new one is occupied.
            Current = null;
            if (old is not null &&
                RegisterHotKey(_hwnd, HotKeyId, old.Modifiers | ModNoRepeat, old.VirtualKey))
            {
                Current = old;
                _registered = true;
            }

            return false;
        }
        catch
        {
            return false;
        }
    }

    private bool EnsureWindow()
    {
        if (_hwnd != IntPtr.Zero)
        {
            return true;
        }

        _hInstance = GetModuleHandle(null);
        _className = "SwallowHotKey_" + Environment.ProcessId;
        var wc = new WndClassEx
        {
            cbSize = (uint)Marshal.SizeOf<WndClassEx>(),
            lpfnWndProc = Marshal.GetFunctionPointerForDelegate(_wndProc),
            hInstance = _hInstance,
            lpszClassName = _className,
        };

        var atom = RegisterClassEx(ref wc);
        if (atom == 0 && Marshal.GetLastWin32Error() != 1410) // ERROR_CLASS_ALREADY_EXISTS
        {
            return false;
        }

        _hwnd = CreateWindowEx(0, _className, "", 0, 0, 0, 0, 0,
            HwndMessage, IntPtr.Zero, _hInstance, IntPtr.Zero);
        return _hwnd != IntPtr.Zero;
    }

    private IntPtr WindowProc(IntPtr hwnd, uint message, IntPtr wParam, IntPtr lParam)
    {
        if (message == WmHotKey && wParam.ToInt32() == HotKeyId)
        {
            Dispatcher.UIThread.Post(_callback);
            return IntPtr.Zero;
        }

        return DefWindowProc(hwnd, message, wParam, lParam);
    }

    public void Dispose()
    {
        if (_registered && _hwnd != IntPtr.Zero)
        {
            UnregisterHotKey(_hwnd, HotKeyId);
            _registered = false;
            Current = null;
        }

        if (_hwnd != IntPtr.Zero)
        {
            DestroyWindow(_hwnd);
            _hwnd = IntPtr.Zero;
        }

        if (!string.IsNullOrWhiteSpace(_className) && _hInstance != IntPtr.Zero)
        {
            UnregisterClass(_className, _hInstance);
            _className = null;
        }
    }

    private delegate IntPtr WndProc(IntPtr hwnd, uint message, IntPtr wParam, IntPtr lParam);

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct WndClassEx
    {
        public uint cbSize;
        public uint style;
        public IntPtr lpfnWndProc;
        public int cbClsExtra;
        public int cbWndExtra;
        public IntPtr hInstance;
        public IntPtr hIcon;
        public IntPtr hCursor;
        public IntPtr hbrBackground;
        public string? lpszMenuName;
        public string lpszClassName;
        public IntPtr hIconSm;
    }

    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    private static extern ushort RegisterClassEx(ref WndClassEx lpwcx);

    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    private static extern IntPtr CreateWindowEx(
        uint exStyle, string className, string windowName, uint style,
        int x, int y, int width, int height,
        IntPtr parent, IntPtr menu, IntPtr instance, IntPtr param);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool RegisterHotKey(IntPtr hwnd, int id, uint modifiers, uint vk);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool UnregisterHotKey(IntPtr hwnd, int id);

    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    private static extern bool UnregisterClass(string className, IntPtr instance);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool DestroyWindow(IntPtr hwnd);

    [DllImport("user32.dll")]
    private static extern IntPtr DefWindowProc(IntPtr hwnd, uint message, IntPtr wParam, IntPtr lParam);

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr GetModuleHandle(string? moduleName);
}
