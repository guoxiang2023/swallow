export enum RecordingMode {
  Screen,
  Audio
}

export enum RecordingState {
  Idle,
  Preparing,
  Recording,
  Paused,
  Stopping,
  Saved,
  Error
}

export class RecordingResult {
  path: string;
  galleryUri: string;

  constructor(path: string, galleryUri: string = '') {
    this.path = path;
    this.galleryUri = galleryUri;
  }
}
