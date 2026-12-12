using System.Diagnostics;
using Avalonia.Threading;
using Swallow.Windows.Contracts;
using Swallow.Windows.Features.Common;
using Swallow.Windows.Infrastructure.Recording;

namespace Swallow.Windows.Features.Recording;

public sealed class AudioRecordingSession : IDisposable
{
    private readonly AudioRecorderEngine _engine;
    private readonly AudioRecordingHud _hud;
    private readonly Action _onClosed;
    private readonly TaskCompletionSource<bool> _completion =
        new(TaskCreationOptions.RunContinuationsAsynchronously);
    private readonly DispatcherTimer _uiTimer;
    private readonly Stopwatch _stopwatch = new();
    private DispatcherTimer? _closeTimer;
    private bool _paused;
    private bool _stopping;
    private volatile bool _terminal;
    private volatile bool _failed;
    private bool _closed;

    private AudioRecordingSession(AudioRecorderEngine engine, AudioRecordingHud hud, Action onClosed)
    {
        _engine = engine;
        _hud = hud;
        _onClosed = onClosed;
        _uiTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(80) };
        _uiTimer.Tick += (_, _) =>
        {
            _hud.SetElapsed(_stopwatch.Elapsed);
            _hud.SetLevel(_engine.CurrentLevel);
        };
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

    public static AudioRecordingSession Create(IOutputStore outputStore, Action? onClosed = null)
    {
        var path = outputStore.CreateRecordingPath(".m4a");
        var engine = new AudioRecorderEngine(path);
        AudioRecordingSession? session = null;
        var hud = new AudioRecordingHud(
            () => session?.PauseOrResume(),
            () => session?.Stop());
        session = new AudioRecordingSession(engine, hud, onClosed ?? (() => { }));
        return session;
    }

    public bool IsTerminal => _terminal;
    public bool HasFailed => _failed;

    public void Begin()
    {
        try
        {
            _hud.Show();
            _hud.SetStatus("录音中");
            _stopwatch.Start();
            _uiTimer.Start();
            _engine.Start();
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

        _paused = !_paused;
        _engine.SetPaused(_paused);
        if (_paused)
        {
            _stopwatch.Stop();
        }
        else
        {
            _stopwatch.Start();
        }

        _hud.SetPaused(_paused);
    }

    private void Stop()
    {
        if (_terminal || _stopping)
        {
            return;
        }

        _stopping = true;
        _uiTimer.Stop();
        _stopwatch.Stop();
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

    private void Engine_OnCompleted(object? sender, string path)
    {
        _completion.TrySetResult(true);
        Dispatcher.UIThread.Post(() => FinishSuccess(path));
    }

    private void Engine_OnFailed(object? sender, string message)
    {
        _failed = true;
        _completion.TrySetResult(false);
        Dispatcher.UIThread.Post(() => Fail(message));
    }

    private void FinishSuccess(string path)
    {
        if (_terminal)
        {
            return;
        }

        _terminal = true;
        _stopping = false;
        _uiTimer.Stop();
        _hud.Complete(path);
        ScheduleClose();
    }

    private void ScheduleClose()
    {
        _closeTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(3) };
        _closeTimer.Tick += (_, _) =>
        {
            _closeTimer?.Stop();
            CloseHud();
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

        // Release WaveIn and finalize the writer before the coordinator drops
        // this session. Preserve any PCM that was already captured.
        var preserved = _engine.AbortAndPreserve();
        _hud.Fail(message);
        CloseHud();
        var detail = preserved is null ? message : $"{message}\n已保留录音: {preserved}";
        Dispatcher.UIThread.Post(() => ErrorWindow.Show("录音失败", detail));
    }

    private void CloseHud()
    {
        if (_closed)
        {
            return;
        }

        _closed = true;
        _hud.Close();
        _onClosed();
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

    public void Dispose()
    {
        _uiTimer.Stop();
        _closeTimer?.Stop();
        if (!_terminal)
        {
            _terminal = true;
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
        CloseHud();
    }
}
