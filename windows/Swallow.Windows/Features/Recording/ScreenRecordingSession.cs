using System.Diagnostics;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Platform;
using Avalonia.Threading;
using Swallow.Windows.Contracts;
using Swallow.Windows.Domain.Recording;
using Swallow.Windows.Features.Common;
using Swallow.Windows.Infrastructure.Recording;

namespace Swallow.Windows.Features.Recording;

public sealed class ScreenRecordingSession : IDisposable
{
    private readonly ScreenRecorderEngine _engine;
    private readonly RecordingHud _hud;
    private readonly string _path;
    private readonly Action _onClosed;
    private readonly DispatcherTimer _uiTimer;
    private readonly Stopwatch _stopwatch = new();
    private readonly TaskCompletionSource<bool> _completion =
        new(TaskCreationOptions.RunContinuationsAsynchronously);
    private DispatcherTimer? _closeTimer;
    private bool _paused;
    private bool _stopping;
    private bool _terminal;
    private volatile bool _failed;
    private bool _closedNotified;

    private ScreenRecordingSession(
        ScreenRecorderEngine engine,
        RecordingHud hud,
        string path,
        Action onClosed)
    {
        _engine = engine;
        _hud = hud;
        _path = path;
        _onClosed = onClosed;
        _uiTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(250) };
        _uiTimer.Tick += (_, _) => _hud.SetElapsed(_stopwatch.Elapsed);
        _engine.Completed += Engine_OnCompleted;
        _engine.Failed += Engine_OnFailed;
        _hud.Closed += (_, _) =>
        {
            if (!_terminal)
            {
                Stop();
            }
        };
    }

    public static ScreenRecordingSession Create(IOutputStore outputStore, Screen screen,
        Rect selection, double scale, RecordingOptions options, Action? onClosed = null)
    {
        var path = outputStore.CreateRecordingPath(".mp4");
        var engine = new ScreenRecorderEngine(screen, selection, scale, options);
        ScreenRecordingSession? session = null;
        var hud = new RecordingHud(
            () => session?.PauseOrResume(),
            () => session?.Stop());
        session = new ScreenRecordingSession(engine, hud, path, onClosed ?? (() => { }));
        return session;
    }

    public bool IsTerminal => _terminal;
    public bool HasFailed => _failed;

    public void Begin(PixelRect region, PixelRect screenBounds, double scale)
    {
        _hud.ShowAt(region, screenBounds, scale);
        _hud.SetStatus("正在启动...");
        _stopwatch.Start();
        _uiTimer.Start();
        try
        {
            _engine.Start(_path);
            _hud.SetStatus("录制中");
        }
        catch (Exception ex)
        {
            Fail(ex.Message);
        }
    }

    private void PauseOrResume()
    {
        if (_terminal || _stopping)
        {
            return;
        }

        try
        {
            if (_paused)
            {
                _engine.Resume();
                _paused = false;
                _stopwatch.Start();
                _hud.SetPaused(false);
            }
            else
            {
                _engine.Pause();
                _paused = true;
                _stopwatch.Stop();
                _hud.SetPaused(true);
            }
        }
        catch (Exception ex)
        {
            _hud.SetStatus("操作失败：" + ex.Message);
        }
    }

    private void Stop()
    {
        if (_terminal || _stopping)
        {
            return;
        }

        _stopping = true;
        _stopwatch.Stop();
        _uiTimer.Stop();
        _hud.SetStatus("正在保存...");
        try
        {
            _engine.Stop();
        }
        catch (Exception ex)
        {
            Fail(ex.Message);
        }
    }

    private void Engine_OnCompleted(object? sender, EventArgs e)
    {
        _completion.TrySetResult(true);
        Dispatcher.UIThread.Post(FinishSuccess);
    }

    private void Engine_OnFailed(object? sender, string message)
    {
        _failed = true;
        _completion.TrySetResult(false);
        Dispatcher.UIThread.Post(() => Fail(message));
    }

    private void FinishSuccess()
    {
        if (_terminal)
        {
            return;
        }

        _terminal = true;
        _stopping = false;
        _uiTimer.Stop();
        _hud.Complete();
        _closeTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(3) };
        _closeTimer.Tick += (_, _) =>
        {
            _closeTimer?.Stop();
            _hud.Close();
            NotifyClosed();
        };
        _closeTimer.Start();
    }

    private void Fail(string message)
    {
        if (_terminal)
        {
            return;
        }

        _terminal = true;
        _stopping = true;
        _failed = true;
        _completion.TrySetResult(false);
        _uiTimer.Stop();
        _hud.Fail(message);
        _hud.Close();
        NotifyClosed();
        Dispatcher.UIThread.Post(() => ErrorWindow.Show("录屏失败", message));
    }

    public async Task<bool> StopAndWaitAsync(TimeSpan timeout)
    {
        if (_completion.Task.IsCompleted)
        {
            return _completion.Task.Result;
        }

        Stop();
        var completed = await Task.WhenAny(_completion.Task, Task.Delay(timeout)).ConfigureAwait(true);
        if (!ReferenceEquals(completed, _completion.Task))
        {
            return false;
        }

        return await _completion.Task.ConfigureAwait(true);
    }

    public void StopAndWait(TimeSpan timeout)
    {
        if (_terminal || _completion.Task.IsCompleted)
        {
            return;
        }

        Stop();
        _completion.Task.Wait(timeout);
    }

    private void NotifyClosed()
    {
        if (_closedNotified)
        {
            return;
        }

        _closedNotified = true;
        _onClosed();
    }

    public void Dispose()
    {
        if (_terminal)
        {
            return;
        }

        _terminal = true;
        _uiTimer.Stop();
        _closeTimer?.Stop();
        if (!_completion.Task.IsCompleted)
        {
            try
            {
                _engine.Stop();
            }
            catch
            {
                // Best effort while shutting down.
            }
        }

        _engine.Dispose();
        _hud.Close();
        NotifyClosed();
    }
}
