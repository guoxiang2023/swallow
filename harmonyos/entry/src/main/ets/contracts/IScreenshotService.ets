import { CaptureResult } from '../domain/CaptureResult';

export interface IScreenshotService {
  pick(): Promise<CaptureResult>;
}
