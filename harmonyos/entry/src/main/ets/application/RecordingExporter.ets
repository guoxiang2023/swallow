import { IImageStore } from '../contracts/IImageStore';
import { IRecordingExporter } from '../contracts/IRecordingExporter';
import { IRecordingFileStore } from '../contracts/IRecordingFileStore';
import { RecordingExportResult } from '../domain/RecordingExportResult';
import { RecordingMode } from '../domain/Recording';

/**
 * Single export path for live, retry, and recovery flows.
 *
 * The destination copy must succeed before the sandbox source is removed.
 * Canceling or failing an export leaves the source untouched.
 */
export class RecordingExporter implements IRecordingExporter {
  private imageStore: IImageStore;
  private fileStore: IRecordingFileStore;

  constructor(imageStore: IImageStore, fileStore: IRecordingFileStore) {
    this.imageStore = imageStore;
    this.fileStore = fileStore;
  }

  async exportRecording(path: string, title: string, mode: RecordingMode): Promise<RecordingExportResult> {
    const uri = mode === RecordingMode.Screen
      ? await this.imageStore.saveVideo(path, title)
      : await this.imageStore.saveAudio(path, title);

    let cleanupFailed = false;
    try {
      await this.fileStore.delete(path);
    } catch (error) {
      cleanupFailed = true;
    }
    return new RecordingExportResult(uri, cleanupFailed);
  }
}
