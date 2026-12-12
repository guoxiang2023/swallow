import { screenshot } from '@kit.ArkUI';
import { IScreenshotService } from '../../contracts/IScreenshotService';
import { CaptureResult } from '../../domain/CaptureResult';
import { AnnotationRect } from '../../domain/Geometry';

/**
 * HarmonyOS public screenshot picker. It is available without a screenshot
 * permission on PC/2in1 (API 12+) and returns the selected region as a
 * PixelMap. The picker itself is the platform's region-selection UI.
 */
export class HarmonyScreenshotService implements IScreenshotService {
  async pick(): Promise<CaptureResult> {
    const pickInfo: screenshot.PickInfo = await screenshot.pick();
    try {
      const info = await pickInfo.pixelMap.getImageInfo();
      const rect = new AnnotationRect(
        pickInfo.pickRect.left,
        pickInfo.pickRect.top,
        pickInfo.pickRect.width,
        pickInfo.pickRect.height
      );
      return new CaptureResult(pickInfo.pixelMap, info.size.width, info.size.height, rect);
    } catch (error) {
      pickInfo.pixelMap.release();
      const businessError = error as Error;
      throw new Error(businessError.message === undefined ? '无法读取截图' : businessError.message);
    }
  }
}
