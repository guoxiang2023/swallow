import { RecordingMode } from './Recording';

export class RecordingFile {
  path: string;
  name: string;
  mode: RecordingMode;
  size: number;

  constructor(path: string, name: string, mode: RecordingMode, size: number) {
    this.path = path;
    this.name = name;
    this.mode = mode;
    this.size = size;
  }

  get title(): string {
    const dot = this.name.lastIndexOf('.');
    return dot > 0 ? this.name.substring(0, dot) : this.name;
  }
}
