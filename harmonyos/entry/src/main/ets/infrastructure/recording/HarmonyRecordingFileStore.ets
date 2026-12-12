import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { IRecordingFileStore } from '../../contracts/IRecordingFileStore';
import { RecordingFile } from '../../domain/RecordingFile';
import { RecordingMode } from '../../domain/Recording';
import { RecordingDirectory } from './RecordingDirectory';

/**
 * Lists and deletes recordings left in the app sandbox by failed or canceled
 * gallery/document exports. Files are sorted newest first by timestamped name.
 */
export class HarmonyRecordingFileStore implements IRecordingFileStore {
  private context: common.UIAbilityContext;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  async list(): Promise<RecordingFile[]> {
    const directory = RecordingDirectory.path(this.context);
    if (!fileIo.accessSync(directory)) {
      return [];
    }

    const names = await fileIo.listFile(directory);
    const files: RecordingFile[] = [];
    for (let index = 0; index < names.length; index++) {
      const name = names[index];
      const lower = name.toLowerCase();
      let mode: RecordingMode;
      if (lower.endsWith('.mp4')) {
        mode = RecordingMode.Screen;
      } else if (lower.endsWith('.m4a')) {
        mode = RecordingMode.Audio;
      } else {
        continue;
      }

      const path = directory + '/' + name;
      let size = 0;
      try {
        const stat = await fileIo.stat(path);
        size = stat.size;
      } catch (error) {
        // A file can disappear between listFile and stat; skip stale entries.
        continue;
      }
      files.push(new RecordingFile(path, name, mode, size));
    }

    files.sort((left: RecordingFile, right: RecordingFile) => {
      return left.name < right.name ? 1 : (left.name > right.name ? -1 : 0);
    });
    return files;
  }

  async delete(path: string): Promise<void> {
    await fileIo.unlink(path);
  }
}
