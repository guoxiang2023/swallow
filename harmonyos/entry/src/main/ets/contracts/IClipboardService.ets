import { image } from '@kit.ImageKit';

export interface IClipboardService {
  copyImage(pixelMap: image.PixelMap): Promise<void>;
  copyText(text: string): Promise<void>;
}
