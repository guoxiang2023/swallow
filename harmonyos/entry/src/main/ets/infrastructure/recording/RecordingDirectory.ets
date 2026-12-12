import { common } from '@kit.AbilityKit';

/** Single source of truth for sandbox recording paths. */
export class RecordingDirectory {
  static path(context: common.UIAbilityContext): string {
    return context.filesDir + '/recordings';
  }
}
