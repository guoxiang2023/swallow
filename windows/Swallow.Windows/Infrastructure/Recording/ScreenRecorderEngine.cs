using Avalonia;
using Avalonia.Controls;
using Avalonia.Platform;
using ScreenRecorderLib;
using Swallow.Windows.Domain.Recording;
using Swallow.Windows.Infrastructure.Platform;

namespace Swallow.Windows.Infrastructure.Recording;

/// <summary>
/// Encapsulates ScreenRecorderLib so the recording workflow never depends on
/// its display/source/encoder object model.
/// </summary>
public sealed class ScreenRecorderEngine : IDisposable
{
    private readonly Recorder _recorder;
    private bool _disposed;

    public ScreenRecorderEngine(Screen screen, Rect selection, double scale, RecordingOptions options)
    {
        var displays = Recorder.GetDisplays();
        var display = FindDisplay(displays, screen)
            ?? throw new InvalidOperationException("找不到当前显示器对应的录屏源。");

        var sourceX = (int)Math.Round(selection.X * scale);
        var sourceY = (int)Math.Round(selection.Y * scale);
        var width = Math.Max(2, (int)Math.Round(selection.Width * scale) & ~1);
        var height = Math.Max(2, (int)Math.Round(selection.Height * scale) & ~1);

        var source = new DisplayRecordingSource(display)
        {
            SourceRect = new ScreenRect(sourceX, sourceY, width, height),
            OutputSize = new ScreenSize(width, height),
        };

        var audio = new AudioOptions
        {
            IsAudioEnabled = options.SystemAudio || options.Microphone,
        };
        if (options.SystemAudio)
        {
            audio.AudioSources.Add(LoopbackAudioSource.Default);
        }

        if (options.Microphone)
        {
            audio.AudioSources.Add(CaptureAudioSource.Default);
        }

        var recorderOptions = new RecorderOptions
        {
            SourceOptions = new SourceOptions
            {
                RecordingSources = new List<RecordingSourceBase> { source },
            },
            OutputOptions = new OutputOptions
            {
                RecorderMode = RecorderMode.Video,
                OutputFrameSize = new ScreenSize(width, height),
                Stretch = StretchMode.Uniform,
            },
            AudioOptions = audio,
            VideoEncoderOptions = new VideoEncoderOptions
            {
                Framerate = 30,
                Bitrate = 8_000_000,
                IsFixedFramerate = true,
                Encoder = new H264VideoEncoder
                {
                    BitrateMode = H264BitrateControlMode.CBR,
                    EncoderProfile = H264Profile.Main,
                },
            },
            MouseOptions = new MouseOptions
            {
                IsMousePointerEnabled = true,
                IsMouseClicksDetected = false,
            },
        };

        _recorder = Recorder.CreateRecorder(recorderOptions);
        _recorder.OnRecordingComplete += Recorder_OnRecordingComplete;
        _recorder.OnRecordingFailed += Recorder_OnRecordingFailed;
    }

    public event EventHandler? Completed;
    public event EventHandler<string>? Failed;

    public void Start(string path) => _recorder.Record(path);

    public void Pause() => _recorder.Pause();

    public void Resume() => _recorder.Resume();

    public void Stop() => _recorder.Stop();

    public void Dispose()
    {
        if (_disposed)
        {
            return;
        }

        _disposed = true;
        _recorder.OnRecordingComplete -= Recorder_OnRecordingComplete;
        _recorder.OnRecordingFailed -= Recorder_OnRecordingFailed;
    }

    private void Recorder_OnRecordingComplete(object? sender, RecordingCompleteEventArgs e) =>
        Completed?.Invoke(this, EventArgs.Empty);

    private void Recorder_OnRecordingFailed(object? sender, RecordingFailedEventArgs e) =>
        Failed?.Invoke(this, e.Error);

    private static RecordableDisplay? FindDisplay(IReadOnlyList<RecordableDisplay> displays, Screen screen)
    {
        // FriendlyName is not unique (many monitors are all "Generic PnP Monitor").
        // Resolve the selected monitor to its \\.\DISPLAYn device name by the
        // monitor rectangle, then match that device name exactly.
        var deviceName = Win32.GetDisplayDeviceName(screen.Bounds);
        if (!string.IsNullOrWhiteSpace(deviceName))
        {
            var byDevice = displays.FirstOrDefault(display =>
                string.Equals(display.DeviceName, deviceName, StringComparison.OrdinalIgnoreCase));
            if (byDevice is not null)
            {
                return byDevice;
            }
        }

        var byAvaloniaName = displays.FirstOrDefault(display =>
            string.Equals(display.DeviceName, screen.DisplayName, StringComparison.OrdinalIgnoreCase));
        if (byAvaloniaName is not null)
        {
            return byAvaloniaName;
        }

        return displays.Count == 1 ? displays[0] : null;
    }
}
