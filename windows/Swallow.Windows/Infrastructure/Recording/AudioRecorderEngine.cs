using NAudio.MediaFoundation;
using NAudio.Wave;

namespace Swallow.Windows.Infrastructure.Recording;

/// <summary>
/// Captures microphone PCM, then finalizes it to AAC (M4A) with a WAV
/// fallback. No UI or dispatcher dependency: completion is reported after the
/// output file is fully written.
/// </summary>
public sealed class AudioRecorderEngine : IDisposable
{
    private readonly string _outputPath;
    private readonly object _writeGate = new();
    private WaveInEvent? _waveIn;
    private WaveFileWriter? _writer;
    private string? _wavPath;
    private int _levelBits;
    private bool _paused;
    private bool _stopping;
    private bool _finished;
    private bool _disposed;

    public AudioRecorderEngine(string outputPath)
    {
        _outputPath = outputPath;
    }

    public event EventHandler<string>? Completed;
    public event EventHandler<string>? Failed;

    public double CurrentLevel => BitConverter.Int32BitsToSingle(Volatile.Read(ref _levelBits));

    public void Start()
    {
        if (_disposed)
        {
            throw new ObjectDisposedException(nameof(AudioRecorderEngine));
        }

        _wavPath = Path.Combine(Path.GetTempPath(), $"swallow-audio-{Guid.NewGuid():N}.wav");
        _waveIn = new WaveInEvent
        {
            WaveFormat = new WaveFormat(48000, 16, 1),
            BufferMilliseconds = 80,
            NumberOfBuffers = 3,
        };
        _waveIn.DataAvailable += WaveIn_DataAvailable;
        _waveIn.RecordingStopped += WaveIn_RecordingStopped;
        _writer = new WaveFileWriter(_wavPath, _waveIn.WaveFormat);
        _waveIn.StartRecording();
    }

    public void SetPaused(bool paused) => _paused = paused;

    /// <summary>
    /// Releases the device and writer immediately after a failure. Any PCM
    /// already captured is copied to a recoverable WAV next to the target;
    /// the temporary WAV is only deleted after that copy succeeds.
    /// </summary>
    public string? AbortAndPreserve()
    {
        if (_disposed)
        {
            return null;
        }

        _finished = true;
        _stopping = true;
        ReleaseCaptureResources(stopDevice: true);
        return PreserveCapturedWav();
    }

    public void Stop()
    {
        if (_finished || _stopping)
        {
            return;
        }

        _stopping = true;
        _waveIn?.StopRecording();
    }

    private void WaveIn_DataAvailable(object? sender, WaveInEventArgs e)
    {
        if (_paused || _stopping || _writer is null)
        {
            return;
        }

        var peak = PeakAbsolute(e.Buffer, e.BytesRecorded);
        var normalized = peak / 32768.0;
        var db = 20 * Math.Log10(Math.Max(normalized, 0.000001));
        var level = Math.Clamp((db + 60) / 60, 0, 1);
        Volatile.Write(ref _levelBits, BitConverter.SingleToInt32Bits((float)level));

        try
        {
            lock (_writeGate)
            {
                _writer?.Write(e.Buffer, 0, e.BytesRecorded);
            }
        }
        catch
        {
            // A device removal must not crash the audio callback thread.
        }
    }

    internal static int PeakAbsolute(byte[] buffer, int bytesRecorded)
    {
        var peak = 0;
        for (var index = 0; index + 1 < bytesRecorded; index += 2)
        {
            var sample = (short)(buffer[index] | buffer[index + 1] << 8);
            // Cast to int before Abs: short.MinValue (-32768) is valid PCM16.
            var magnitude = Math.Abs((int)sample);
            if (magnitude > peak)
            {
                peak = magnitude;
            }
        }

        return peak;
    }

    private void WaveIn_RecordingStopped(object? sender, StoppedEventArgs e)
    {
        if (_finished)
        {
            return;
        }

        if (e.Exception is not null)
        {
            Failed?.Invoke(this, e.Exception.Message);
            return;
        }

        // Do not marshal this to the UI thread: shutdown can be waiting for
        // finalization while the UI dispatcher is busy.
        ThreadPool.QueueUserWorkItem(_ => FinalizeFile());
    }

    private void FinalizeFile()
    {
        if (_finished)
        {
            return;
        }

        _finished = true;
        try
        {
            ReleaseCaptureResources(stopDevice: false);
            if (string.IsNullOrWhiteSpace(_wavPath) || !File.Exists(_wavPath))
            {
                throw new InvalidOperationException("录音文件为空。");
            }

            try
            {
                MediaFoundationApi.Startup();
                using var reader = new WaveFileReader(_wavPath);
                MediaFoundationEncoder.EncodeToAac(reader, _outputPath, 128000);
                TryDelete(_wavPath);
                Completed?.Invoke(this, _outputPath);
            }
            catch
            {
                var fallback = Path.ChangeExtension(_outputPath, ".wav");
                try
                {
                    File.Copy(_wavPath, fallback, overwrite: true);
                    Completed?.Invoke(this, fallback);
                }
                catch (Exception ex)
                {
                    Failed?.Invoke(this, ex.Message);
                }
            }
        }
        catch (Exception ex)
        {
            Failed?.Invoke(this, ex.Message);
        }
    }

    // Writer and device are released independently: a WAV header flush can
    // fail after a device removal, and that must not leave WaveIn alive.
    private void ReleaseCaptureResources(bool stopDevice)
    {
        _stopping = true;
        if (stopDevice)
        {
            try
            {
                _waveIn?.StopRecording();
            }
            catch
            {
                // The device may already be gone.
            }
        }

        try
        {
            _waveIn?.Dispose();
        }
        catch
        {
            // Dispose is best effort; the writer still needs releasing.
        }

        _waveIn = null;
        lock (_writeGate)
        {
            try
            {
                _writer?.Dispose();
            }
            catch
            {
                // The WAV header may already have been finalized.
            }

            _writer = null;
        }
    }

    private string? PreserveCapturedWav()
    {
        if (string.IsNullOrWhiteSpace(_wavPath) || !File.Exists(_wavPath))
        {
            return null;
        }

        try
        {
            if (new FileInfo(_wavPath).Length <= 44)
            {
                TryDelete(_wavPath);
                return null;
            }

            var preserved = UniquePath(Path.ChangeExtension(_outputPath, ".wav"));
            File.Copy(_wavPath, preserved, overwrite: false);
            TryDelete(_wavPath);
            return preserved;
        }
        catch
        {
            // Leave the temporary WAV in place rather than losing audio.
            return _wavPath;
        }
    }

    private static string UniquePath(string path)
    {
        if (!File.Exists(path))
        {
            return path;
        }

        var directory = Path.GetDirectoryName(path) ?? string.Empty;
        var name = Path.GetFileNameWithoutExtension(path);
        var extension = Path.GetExtension(path);
        for (var index = 2; ; index++)
        {
            var candidate = Path.Combine(directory, $"{name}_{index}{extension}");
            if (!File.Exists(candidate))
            {
                return candidate;
            }
        }
    }

    private static void TryDelete(string path)
    {
        try
        {
            File.Delete(path);
        }
        catch
        {
            // Temporary WAV can be cleaned up by Windows later.
        }
    }

    public void Dispose()
    {
        if (_disposed)
        {
            return;
        }

        _disposed = true;
        _stopping = true;
        _finished = true;
        ReleaseCaptureResources(stopDevice: true);
        if (!string.IsNullOrWhiteSpace(_wavPath))
        {
            TryDelete(_wavPath);
        }
    }
}
