import { RecordingMode, RecordingResult } from '../domain/Recording';
import { RecordingOptions } from '../domain/RecordingOptions';
import { RecordingStateListener } from './IRecordingService';

export interface IRecordingCoordinator {
  setStateListener(listener: RecordingStateListener): void;
  start(mode: RecordingMode, options: RecordingOptions): Promise<void>;
  stop(): Promise<RecordingResult>;
  pause(): Promise<void>;
  resume(): Promise<void>;
  isRecording(): boolean;
  getAudioLevel(): Promise<number>;
  getBackgroundWarning(): string;
  isActive(): boolean;
  beginExit(): void;
  release(): Promise<void>;
}
