import { textRecognition } from '@kit.CoreVisionKit';
import { image } from '@kit.ImageKit';
import { IOcrService } from '../../contracts/IOcrService';

/**
 * Core Vision Kit wrapper. The model is initialized lazily and released by
 * the application container when the ability is destroyed.
 */
export class HarmonyOcrService implements IOcrService {
  private initialized: boolean = false;

  async initialize(): Promise<void> {
    if (this.initialized) {
      return;
    }

    await textRecognition.init();
    this.initialized = true;
  }

  async recognize(pixelMap: image.PixelMap): Promise<string> {
    await this.initialize();
    const visionInfo: textRecognition.VisionInfo = {
      pixelMap: pixelMap
    };
    const configuration: textRecognition.TextRecognitionConfiguration = {
      isDirectionDetectionSupported: false
    };
    const result = await textRecognition.recognizeText(visionInfo, configuration);
    return result.value.trim();
  }

  async release(): Promise<void> {
    if (!this.initialized) {
      return;
    }

    this.initialized = false;
    await textRecognition.release();
  }
}
