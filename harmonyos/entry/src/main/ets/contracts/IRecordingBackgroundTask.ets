/**
 * Keeps the process alive while a screen/audio recording is active.
 * Implementations are best-effort: a rejected start must not block the
 * foreground recorder.
 */
export interface IRecordingBackgroundTask {
  start(): Promise<void>;
  stop(): Promise<void>;
}
