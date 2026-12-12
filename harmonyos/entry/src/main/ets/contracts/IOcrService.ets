import { image } from '@kit.ImageKit';

export interface IOcrService {
  initialize(): Promise<void>;
  recognize(pixelMap: image.PixelMap): Promise<string>;
  release(): Promise<void>;
}
