namespace Swallow.Windows.Domain.Recording;

public enum RecordingStopStatus
{
    None,
    Completed,
    TimedOut,
    Failed,
}

public sealed record RecordingStopResult(RecordingStopStatus Screen, RecordingStopStatus Audio)
{
    public bool Success =>
        Screen is RecordingStopStatus.None or RecordingStopStatus.Completed &&
        Audio is RecordingStopStatus.None or RecordingStopStatus.Completed;
}
