using System.Diagnostics;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.ApplicationLifetimes;
using Avalonia.Media.Imaging;
using Swallow.Windows.Contracts;
using Swallow.Windows.Domain.Annotations;
using Swallow.Windows.Domain.Recording;
using Swallow.Windows.Domain.Settings;
using Swallow.Windows.Features.Capture;
using Swallow.Windows.Features.Common;
using Swallow.Windows.Features.Recording;
using Swallow.Windows.Features.Settings;
using Swallow.Windows.Infrastructure.Capture;
using Swallow.Windows.Infrastructure.Imaging;
using Swallow.Windows.Infrastructure.Ocr;
using Swallow.Windows.Infrastructure.Persistence;
using Swallow.Windows.Infrastructure.Platform;
using Swallow.Windows.Infrastructure.Storage;

namespace Swallow.Windows.Composition;

/// <summary>
/// Composition root for the tray application. All services are created here
/// and passed down through feature contracts; features never construct their
/// own platform dependencies.
/// </summary>
public sealed class TrayApplication : IDisposable
{
    private readonly IClassicDesktopStyleApplicationLifetime _desktop;
    private readonly IGlobalHotKey _hotKey;
    private readonly ISettingsStore _settingsStore;
    private readonly IStartupService _startup;
    private readonly IScreenCaptureService _screenCapture;
    private readonly IAnnotationRenderer _renderer;
    private readonly IOcrService _ocr;
    private readonly IOutputStore _output;
    private readonly IClipboardService _clipboard;
    private readonly IRecordingCoordinator _recording;
    private readonly AppSettings _settings;
    private readonly TrayIcon _trayIcon;
    private Stream? _iconStream;
    private CaptureSession? _session;
    private SettingsWindow? _settingsWindow;
    private bool _exiting;
    private bool _shuttingDown;

    public TrayApplication(IClassicDesktopStyleApplicationLifetime desktop)
    {
        _desktop = desktop;
        _settingsStore = new JsonSettingsStore();
        _startup = new RegistryStartupService();
        _screenCapture = new ScreenCaptureService();
        _renderer = new AnnotationRenderer();
        _ocr = new TesseractOcrService();
        _output = new OutputStore();
        _clipboard = new ClipboardService();
        _recording = new RecordingCoordinator(_output);
        _settings = _settingsStore.Load();
        _trayIcon = new TrayIcon
        {
            ToolTipText = "Swallow 截图",
            Menu = BuildMenu(),
            Icon = LoadIcon(),
        };
        _trayIcon.Clicked += (_, _) => StartCapture();
        _hotKey = new GlobalHotKey(StartCapture);
    }

    private NativeMenu BuildMenu()
    {
        var definition = HotKeyDefinition.FromId(_settings.HotKeyId);
        var menu = new NativeMenu();
        var capture = new NativeMenuItem($"截图    {definition.Display}");
        capture.Click += (_, _) => StartCapture();
        var audio = new NativeMenuItem("仅录音");
        audio.Click += (_, _) => StartAudioRecording();
        var openFolder = new NativeMenuItem("打开截图文件夹");
        openFolder.Click += (_, _) => OpenFolder(_output.ImagesFolder);
        var openVideoFolder = new NativeMenuItem("打开录屏文件夹");
        openVideoFolder.Click += (_, _) => OpenFolder(_output.VideosFolder);
        var settings = new NativeMenuItem("设置...");
        settings.Click += (_, _) => OpenSettings();
        var exit = new NativeMenuItem("退出 Swallow");
        exit.Click += async (_, _) => await ExitAsync();
        menu.Items.Add(capture);
        menu.Items.Add(audio);
        menu.Items.Add(openFolder);
        menu.Items.Add(openVideoFolder);
        menu.Items.Add(settings);
        menu.Items.Add(exit);
        return menu;
    }

    private WindowIcon? LoadIcon()
    {
        _iconStream = typeof(TrayApplication).Assembly
            .GetManifestResourceStream("Swallow.Windows.Assets.swallow.ico");
        return _iconStream is null ? null : new WindowIcon(_iconStream);
    }

    public void Start()
    {
        TrayIcon.SetIcons(Application.Current!, new TrayIcons { _trayIcon });
        var definition = HotKeyDefinition.FromId(_settings.HotKeyId);
        if (!_hotKey.Register(definition))
        {
            ErrorWindow.Show("快捷键不可用",
                $"无法注册 {definition.Display}，可能已被其他应用占用。可从托盘菜单「设置...」切换快捷键。");
        }

        _trayIcon.ToolTipText = $"Swallow 截图 - {definition.Display}";
    }

    private void StartCapture()
    {
        if (!OperatingSystem.IsWindows() || _session is not null || _exiting || _shuttingDown ||
            _recording.IsExitRequested || _recording.HasActiveRecording)
        {
            return;
        }

        var services = new CaptureServices(
            _screenCapture, _renderer, _ocr, _output, _clipboard, _recording);
        try
        {
            _session = new CaptureSession(services, () => _session = null);
            _session.Start();
        }
        catch (Exception ex)
        {
            _session?.Dispose();
            _session = null;
            ErrorWindow.Show("截图失败", ex.Message);
        }
    }

    private void StartAudioRecording()
    {
        if (!OperatingSystem.IsWindows() || _exiting || _shuttingDown ||
            _recording.IsExitRequested || _recording.HasActiveRecording)
        {
            return;
        }

        try
        {
            if (!_recording.TryStartAudioRecording())
            {
                ErrorWindow.Show("无法开始录音", "已有录屏或录音正在进行。");
            }
        }
        catch (Exception ex)
        {
            ErrorWindow.Show("录音失败", ex.Message);
        }
    }

    private void OpenSettings()
    {
        if (_settingsWindow is not null)
        {
            _settingsWindow.Activate();
            return;
        }

        _settingsWindow = new SettingsWindow(_settings, _startup, ApplySettings);
        _settingsWindow.Closed += (_, _) => _settingsWindow = null;
        _settingsWindow.Show();
        _settingsWindow.Activate();
    }

    private bool ApplySettings(SettingsResult result)
    {
        var definition = HotKeyDefinition.FromId(result.HotKeyId);
        if (!_hotKey.Register(definition))
        {
            ErrorWindow.Show("快捷键不可用",
                $"无法注册 {definition.Display}，可能已被其他应用占用。请选择其他快捷键。");
            return false;
        }

        if (!_startup.SetEnabled(result.StartAtLogin))
        {
            ErrorWindow.Show("开机启动设置失败", "无法写入当前用户的启动项。");
            return false;
        }

        _settings.HotKeyId = definition.Id;
        _settings.StartAtLogin = result.StartAtLogin;
        _settingsStore.Save(_settings);
        _trayIcon.Menu = BuildMenu();
        _trayIcon.ToolTipText = $"Swallow 截图 - {definition.Display}";
        return true;
    }

    private static void OpenFolder(string folder)
    {
        try
        {
            Directory.CreateDirectory(folder);
            Process.Start(new ProcessStartInfo("explorer.exe", $"\"{folder}\"")
            {
                UseShellExecute = true,
            });
        }
        catch (Exception ex)
        {
            ErrorWindow.Show("无法打开文件夹", ex.Message);
        }
    }

    private async Task ExitAsync()
    {
        if (_exiting)
        {
            return;
        }

        _exiting = true;
        try
        {
            // Close an already-open selection/options dialog before awaiting
            // recordings: it must not start a new MP4 after the stop pass.
            _recording.BeginExit();
            _session?.Dispose();
            _session = null;

            var result = await _recording.StopForExitAsync(TimeSpan.FromSeconds(15));
            if (result.Screen == RecordingStopStatus.TimedOut)
            {
                ErrorWindow.Show("录屏仍在保存", "录制文件尚未完成写入，请稍后再试退出。");
                return;
            }

            if (result.Audio == RecordingStopStatus.TimedOut)
            {
                ErrorWindow.Show("录音仍在保存", "录音文件尚未完成写入，请稍后再试退出。");
                return;
            }

            if (result.Screen == RecordingStopStatus.Failed)
            {
                ErrorWindow.Show("录屏保存失败", "录屏文件未能完成写入，请检查录屏文件夹。");
                return;
            }

            if (result.Audio == RecordingStopStatus.Failed)
            {
                ErrorWindow.Show("录音保存失败", "录音文件未能完成编码，请检查录屏文件夹。");
                return;
            }

            _recording.Dispose();
            _hotKey.Dispose();
            _trayIcon.Dispose();
            _iconStream?.Dispose();
            _shuttingDown = true;
            _desktop.Shutdown();
        }
        finally
        {
            if (!_shuttingDown)
            {
                _exiting = false;
            }
        }
    }

    public void Dispose()
    {
        _exiting = true;
        _recording.Dispose();
        _hotKey.Dispose();
        _trayIcon.Dispose();
        _iconStream?.Dispose();
        _session?.Dispose();
        _session = null;
        _settingsWindow?.Close();
        _settingsWindow = null;
    }
}
