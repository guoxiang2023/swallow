using Avalonia;
using Avalonia.Controls;
using Avalonia.Platform;
using Swallow.Windows.Contracts;
using Swallow.Windows.Domain.Recording;
using Swallow.Windows.Infrastructure.Imaging;

namespace Swallow.Windows.Features.Recording;

/// <summary>
/// Single owner of screen/audio recordings. It enforces the one-active-
/// recording rule and gates new work while the tray is shutting down.
/// </summary>
public sealed class RecordingCoordinator : IRecordingCoordinator
{
    private readonly IOutputStore _outputStore;
    private ScreenRecordingSession? _screen;
    private AudioRecordingSession? _audio;
    private bool _exitRequested;
    private bool _disposed;

    public RecordingCoordinator(IOutputStore outputStore)
    {
        _outputStore = outputStore;
    }

    public bool IsExitRequested => _exitRequested;

    public bool HasActiveRecording => _screen is not null || _audio is not null;

    public bool TryStartScreenRecording(Screen screen, Rect selection, double scale, RecordingOptions options)
    {
        if (_disposed || _exitRequested || _screen is not null || _audio is not null)
        {
            return false;
        }

        ScreenRecordingSession? session = null;
        session = ScreenRecordingSession.Create(
            _outputStore,
            screen,
            selection,
            scale,
            options,
            () =>
            {
                if (ReferenceEquals(_screen, session))
                {
                    _screen = null;
                }
            });
        _screen = session;
        try
        {
            var region = CaptureCrop.ToScreenPixels(screen.Bounds, selection, scale);
            session.Begin(region, screen.Bounds, scale);
            return true;
        }
        catch
        {
            _screen = null;
            session.Dispose();
            throw;
        }
    }

    public bool TryStartAudioRecording()
    {
        if (_disposed || _exitRequested || _screen is not null || _audio is not null)
        {
            return false;
        }

        AudioRecordingSession? session = null;
        session = AudioRecordingSession.Create(
            _outputStore,
            () =>
            {
                if (ReferenceEquals(_audio, session))
                {
                    _audio = null;
                }
            });
        _audio = session;
        try
        {
            session.Begin();
            return true;
        }
        catch
        {
            _audio = null;
            session.Dispose();
            throw;
        }
    }

    public void BeginExit()
    {
        _exitRequested = true;
    }

    public async Task<RecordingStopResult> StopForExitAsync(TimeSpan timeout)
    {
        var screen = _screen;
        var audio = _audio;
        var screenStatus = RecordingStopStatus.None;
        if (screen is not null)
        {
            var saved = await screen.StopAndWaitAsync(timeout).ConfigureAwait(true);
            screenStatus = saved
                ? RecordingStopStatus.Completed
                : screen.HasFailed || screen.IsTerminal
                    ? RecordingStopStatus.Failed
                    : RecordingStopStatus.TimedOut;
        }

        var audioStatus = RecordingStopStatus.None;
        if (audio is not null)
        {
            var saved = await audio.StopAndWaitAsync(timeout).ConfigureAwait(true);
            audioStatus = saved
                ? RecordingStopStatus.Completed
                : audio.HasFailed || audio.IsTerminal
                    ? RecordingStopStatus.Failed
                    : RecordingStopStatus.TimedOut;
        }

        return new RecordingStopResult(screenStatus, audioStatus);
    }

    public void Dispose()
    {
        if (_disposed)
        {
            return;
        }

        _disposed = true;
        _exitRequested = true;
        var screen = _screen;
        var audio = _audio;
        _screen = null;
        _audio = null;
        screen?.StopAndWait(TimeSpan.FromSeconds(15));
        screen?.Dispose();
        audio?.StopAndWait(TimeSpan.FromSeconds(15));
        audio?.Dispose();
    }
}
