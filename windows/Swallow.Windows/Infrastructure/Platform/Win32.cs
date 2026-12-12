using System.Runtime.InteropServices;
using Avalonia;

namespace Swallow.Windows.Infrastructure.Platform;

internal static class Win32
{
    private static readonly IntPtr DpiAwarenessPerMonitorV2 = new(-4);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool SetProcessDpiAwarenessContext(IntPtr value);

    [DllImport("shcore.dll")]
    private static extern int SetProcessDpiAwareness(int value);

    [DllImport("user32.dll")]
    private static extern bool SetProcessDPIAware();

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool SetWindowDisplayAffinity(IntPtr hwnd, uint affinity);

    [DllImport("user32.dll")]
    private static extern bool EnumDisplayMonitors(IntPtr hdc, IntPtr clip, MonitorEnumProc callback, IntPtr data);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern bool GetMonitorInfo(IntPtr monitor, ref MonitorInfoEx info);

    private delegate bool MonitorEnumProc(IntPtr monitor, IntPtr hdc, ref NativeRect rect, IntPtr data);

    [StructLayout(LayoutKind.Sequential)]
    private struct NativeRect
    {
        public int Left;
        public int Top;
        public int Right;
        public int Bottom;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct MonitorInfoEx
    {
        public int cbSize;
        public NativeRect rcMonitor;
        public NativeRect rcWork;
        public uint dwFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string szDevice;
    }

    public static string? GetDisplayDeviceName(PixelRect bounds)
    {
        if (!OperatingSystem.IsWindows())
        {
            return null;
        }

        string? result = null;
        var callback = new MonitorEnumProc((IntPtr monitor, IntPtr hdc, ref NativeRect rect, IntPtr data) =>
        {
            var info = new MonitorInfoEx { cbSize = Marshal.SizeOf<MonitorInfoEx>() };
            if (GetMonitorInfo(monitor, ref info) &&
                info.rcMonitor.Left == bounds.X &&
                info.rcMonitor.Top == bounds.Y &&
                info.rcMonitor.Right == bounds.Right &&
                info.rcMonitor.Bottom == bounds.Bottom)
            {
                result = info.szDevice;
                return false;
            }

            return true;
        });

        try
        {
            EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, callback, IntPtr.Zero);
        }
        catch
        {
            return null;
        }

        return result;
    }

    public static bool TryExcludeFromCapture(IntPtr hwnd)
    {
        if (!OperatingSystem.IsWindows() || hwnd == IntPtr.Zero)
        {
            return false;
        }

        try
        {
            return SetWindowDisplayAffinity(hwnd, 0x11); // WDA_EXCLUDEFROMCAPTURE
        }
        catch
        {
            return false;
        }
    }

    public static void TryEnableDpiAwareness()
    {
        if (!OperatingSystem.IsWindows())
        {
            return;
        }

        try
        {
            if (SetProcessDpiAwarenessContext(DpiAwarenessPerMonitorV2))
            {
                return;
            }
        }
        catch
        {
            // Older Windows builds do not export the per-monitor API.
        }

        try
        {
            if (SetProcessDpiAwareness(2) == 0)
            {
                return;
            }
        }
        catch
        {
            // shcore.dll is unavailable before Windows 8.1.
        }

        try
        {
            SetProcessDPIAware();
        }
        catch
        {
            // Best effort only.
        }
    }
}
