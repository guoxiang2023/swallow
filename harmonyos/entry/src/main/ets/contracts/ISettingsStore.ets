import { RecordingOptions } from '../domain/RecordingOptions';

export interface ISettingsStore {
  loadRecordingOptions(): Promise<RecordingOptions>;
  saveRecordingOptions(options: RecordingOptions): Promise<void>;
}
