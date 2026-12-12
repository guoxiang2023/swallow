import { RecordingFile } from '../domain/RecordingFile';

export interface IRecordingFileStore {
  list(): Promise<RecordingFile[]>;
  delete(path: string): Promise<void>;
}
