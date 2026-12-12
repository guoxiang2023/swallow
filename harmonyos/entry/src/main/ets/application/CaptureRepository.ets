import { CaptureResult } from '../domain/CaptureResult';

/**
 * Hand-off between the screenshot picker and the editor page. PixelMaps are
 * not serializable route params, so the page reads the current capture here.
 */
export class CaptureRepository {
  private static current: CaptureResult | undefined = undefined;

  static set(capture: CaptureResult): void {
    if (CaptureRepository.current !== undefined && CaptureRepository.current !== capture) {
      CaptureRepository.current.release();
    }
    CaptureRepository.current = capture;
  }

  static take(): CaptureResult | undefined {
    const capture = CaptureRepository.current;
    CaptureRepository.current = undefined;
    return capture;
  }

  static clear(): void {
    if (CaptureRepository.current !== undefined) {
      CaptureRepository.current.release();
      CaptureRepository.current = undefined;
    }
  }
}
