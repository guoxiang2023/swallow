import { image } from '@kit.ImageKit';

export interface IImageStore {
  saveImage(pixelMap: image.PixelMap, title: string): Promise<string>;
  saveVideo(path: string, title: string): Promise<string>;
  saveAudio(path: string, title: string): Promise<string>;
}
