import { RecordingMode } from '../domain/Recording';
import { RecordingExportResult } from '../domain/RecordingExportResult';

export interface IRecordingExporter {
  exportRecording(path: string, title: string, mode: RecordingMode): Promise<RecordingExportResult>;
}
