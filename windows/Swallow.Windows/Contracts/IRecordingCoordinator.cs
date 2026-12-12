using Avalonia;
using Avalonia.Controls;
using Avalonia.Platform;
using Swallow.Windows.Domain.Recording;

namespace Swallow.Windows.Contracts;

public interface IRecordingCoordinator : IDisposable
{
    bool IsExitRequested { get; }
    bool HasActiveRecording { get; }
    bool TryStartScreenRecording(Screen screen, Rect selection, double scale, RecordingOptions options);
    bool TryStartAudioRecording();
    void BeginExit();
    Task<RecordingStopResult> StopForExitAsync(TimeSpan timeout);
}
