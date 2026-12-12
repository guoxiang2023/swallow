import { RecordingOptions } from '../domain/RecordingOptions';
import { RecordingResult, RecordingState } from '../domain/Recording';

export type RecordingStateListener = (state: RecordingState, message: string) => void;

export interface IRecordingService {
  start(options: RecordingOptions): Promise<void>;
  stop(): Promise<RecordingResult>;
  pause(): Promise<void>;
  resume(): Promise<void>;
  isRecording(): boolean;
  getAudioLevel(): Promise<number>;
  setStateListener(listener: RecordingStateListener): void;
  release(): Promise<void>;
}
