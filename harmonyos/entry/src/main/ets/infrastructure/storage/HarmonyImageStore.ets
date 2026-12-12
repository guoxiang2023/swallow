import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { IImageStore } from '../../contracts/IImageStore';

/**
 * Writes generated images/videos into the app sandbox first, then asks the
 * system save dialog for a media-library destination. No gallery write
 * permission is required for this flow.
 */
export class HarmonyImageStore implements IImageStore {
  private context: common.UIAbilityContext;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  async saveImage(pixelMap: image.PixelMap, title: string): Promise<string> {
    const directory = this.context.filesDir + '/captures';
    this.ensureDirectory(directory);
    const filePath = directory + '/' + title + '.png';
    const packer = image.createImagePacker();
    try {
      const data = await packer.packing(pixelMap, { format: 'image/png', quality: 100 });
      const file = await fileIo.open(filePath,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      try {
        await fileIo.write(file.fd, data);
      } finally {
        fileIo.closeSync(file);
      }

      return await this.saveToGallery(filePath, title, 'png', photoAccessHelper.PhotoType.IMAGE);
    } finally {
      await packer.release();
    }
  }

  async saveVideo(path: string, title: string): Promise<string> {
    return await this.saveToGallery(path, title, 'mp4', photoAccessHelper.PhotoType.VIDEO);
  }

  async saveAudio(path: string, title: string): Promise<string> {
    const options = new picker.AudioSaveOptions();
    options.newFileNames = [title + '.m4a'];
    const audioPicker = new picker.AudioViewPicker(this.context);
    const destinationUris = await audioPicker.save(options);
    if (destinationUris.length === 0) {
      throw new Error('已取消保存录音');
    }

    const source = await fileIo.open(path, fileIo.OpenMode.READ_ONLY);
    const destination = await fileIo.open(destinationUris[0], fileIo.OpenMode.WRITE_ONLY);
    try {
      await fileIo.copyFile(source.fd, destination.fd);
    } finally {
      fileIo.closeSync(source);
      fileIo.closeSync(destination);
    }

    return destinationUris[0];
  }

  private async saveToGallery(sourcePath: string, title: string, extension: string,
    photoType: photoAccessHelper.PhotoType): Promise<string> {
    const helper = photoAccessHelper.getPhotoAccessHelper(this.context);
    const configs: photoAccessHelper.PhotoCreationConfig[] = [
      {
        title: title,
        fileNameExtension: extension,
        photoType: photoType,
        subtype: photoAccessHelper.PhotoSubtype.DEFAULT
      }
    ];
    const destinationUris = await helper.showAssetsCreationDialog([sourcePath], configs);
    if (destinationUris.length === 0) {
      throw new Error('已取消保存到图库');
    }

    const source = await fileIo.open(sourcePath, fileIo.OpenMode.READ_ONLY);
    const destination = await fileIo.open(destinationUris[0], fileIo.OpenMode.WRITE_ONLY);
    try {
      await fileIo.copyFile(source.fd, destination.fd);
    } finally {
      fileIo.closeSync(source);
      fileIo.closeSync(destination);
    }

    return destinationUris[0];
  }

  private ensureDirectory(path: string): void {
    if (!fileIo.accessSync(path)) {
      fileIo.mkdirSync(path);
    }
  }
}
