import { image } from '@kit.ImageKit';
import { AnnotationRect } from './Geometry';

/**
 * A single screenshot. The PixelMap is owned by this object and must be
 * released when the editor finishes or the capture is discarded.
 */
export class CaptureResult {
  pixelMap: image.PixelMap;
  width: number;
  height: number;
  pickRect: AnnotationRect;

  constructor(pixelMap: image.PixelMap, width: number, height: number, pickRect: AnnotationRect) {
    this.pixelMap = pixelMap;
    this.width = width;
    this.height = height;
    this.pickRect = pickRect;
  }

  release(): void {
    this.pixelMap.release();
  }
}
