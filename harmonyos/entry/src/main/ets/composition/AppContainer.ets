import { common } from '@kit.AbilityKit';
import { IClipboardService } from '../contracts/IClipboardService';
import { IImageStore } from '../contracts/IImageStore';
import { IOcrService } from '../contracts/IOcrService';
import { IRecordingCoordinator } from '../contracts/IRecordingCoordinator';
import { IRecordingExporter } from '../contracts/IRecordingExporter';
import { IRecordingFileStore } from '../contracts/IRecordingFileStore';
import { ISettingsStore } from '../contracts/ISettingsStore';
import { IScreenshotService } from '../contracts/IScreenshotService';
import { HarmonyClipboardService } from '../infrastructure/clipboard/HarmonyClipboardService';
import { HarmonyScreenshotService } from '../infrastructure/capture/HarmonyScreenshotService';
import { HarmonyOcrService } from '../infrastructure/ocr/HarmonyOcrService';
import { HarmonyPermissionService } from '../infrastructure/PermissionService';
import { RecordingCoordinator } from '../application/RecordingCoordinator';
import { HarmonyContinuousTaskService } from '../infrastructure/background/HarmonyContinuousTaskService';
import { HarmonyAudioRecordingService } from '../infrastructure/recording/HarmonyAudioRecordingService';
import { HarmonyScreenRecordingService } from '../infrastructure/recording/HarmonyScreenRecordingService';
import { HarmonyImageStore } from '../infrastructure/storage/HarmonyImageStore';
import { HarmonySettingsStore } from '../infrastructure/settings/HarmonySettingsStore';
import { HarmonyRecordingFileStore } from '../infrastructure/recording/HarmonyRecordingFileStore';
import { RecordingExporter } from '../application/RecordingExporter';

/**
 * Composition root. UI features receive contracts from here and never
 * construct platform services directly.
 */
export class AppContainer {
  private static instance: AppContainer | undefined = undefined;

  readonly screenshotService: IScreenshotService;
  readonly ocrService: IOcrService;
  readonly imageStore: IImageStore;
  readonly clipboardService: IClipboardService;
  readonly recordingCoordinator: IRecordingCoordinator;
  readonly settingsStore: ISettingsStore;
  readonly recordingFileStore: IRecordingFileStore;
  readonly recordingExporter: IRecordingExporter;

  private constructor(context: common.UIAbilityContext) {
    this.screenshotService = new HarmonyScreenshotService();
    this.ocrService = new HarmonyOcrService();
    this.imageStore = new HarmonyImageStore(context);
    this.clipboardService = new HarmonyClipboardService();
    this.settingsStore = new HarmonySettingsStore(context);
    this.recordingFileStore = new HarmonyRecordingFileStore(context);
    this.recordingExporter = new RecordingExporter(this.imageStore, this.recordingFileStore);

    const permission = new HarmonyPermissionService(context);
    this.recordingCoordinator = new RecordingCoordinator(
      new HarmonyScreenRecordingService(context, permission),
      new HarmonyAudioRecordingService(context, permission),
      new HarmonyContinuousTaskService(context)
    );
  }

  static initialize(context: common.UIAbilityContext): AppContainer {
    if (AppContainer.instance === undefined) {
      AppContainer.instance = new AppContainer(context);
    }
    return AppContainer.instance;
  }

  static get(): AppContainer {
    if (AppContainer.instance === undefined) {
      throw new Error('AppContainer 尚未初始化');
    }
    return AppContainer.instance;
  }

  async dispose(): Promise<void> {
    try {
      await this.ocrService.release();
    } finally {
      await this.recordingCoordinator.release();
      AppContainer.instance = undefined;
    }
  }
}
