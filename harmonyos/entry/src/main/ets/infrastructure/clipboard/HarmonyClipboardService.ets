import { pasteboard } from '@kit.BasicServicesKit';
import { image } from '@kit.ImageKit';
import { IClipboardService } from '../../contracts/IClipboardService';

export class HarmonyClipboardService implements IClipboardService {
  async copyImage(pixelMap: image.PixelMap): Promise<void> {
    const data = pasteboard.createData(pasteboard.MIMETYPE_PIXELMAP, pixelMap);
    await pasteboard.getSystemPasteboard().setData(data);
  }

  async copyText(text: string): Promise<void> {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
    await pasteboard.getSystemPasteboard().setData(data);
  }
}
