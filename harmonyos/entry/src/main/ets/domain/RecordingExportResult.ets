export class RecordingExportResult {
  uri: string;
  cleanupFailed: boolean;

  constructor(uri: string, cleanupFailed: boolean = false) {
    this.uri = uri;
    this.cleanupFailed = cleanupFailed;
  }
}
