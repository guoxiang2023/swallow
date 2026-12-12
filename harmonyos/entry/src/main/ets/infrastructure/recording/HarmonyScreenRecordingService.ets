import { common } from '@kit.AbilityKit';
import { media } from '@kit.MediaKit';
import { fileIo } from '@kit.CoreFileKit';
import { display } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { IRecordingService, RecordingStateListener } from '../../contracts/IRecordingService';
import { IPermissionService } from '../../contracts/IPermissionService';
import { RecordingOptions } from '../../domain/RecordingOptions';
import { RecordingDirectory } from './RecordingDirectory';
import { RecordingResult, RecordingState } from '../../domain/Recording';

/**
 * AVScreenCaptureRecorder adapter. HarmonyOS requires a system privacy
 * confirmation and, when the microphone is enabled, microphone permission.
 * The recording capsule is provided by the system.
 */
export class HarmonyScreenRecordingService implements IRecordingService {
  private context: common.UIAbilityContext;
  private permission: IPermissionService;
  private recorder: media.AVScreenCaptureRecorder | undefined = undefined;
  private file: fileIo.File | undefined = undefined;
  private path: string = '';
  private state: RecordingState = RecordingState.Idle;
  private listener: RecordingStateListener | undefined = undefined;
  private finishing: boolean = false;

  constructor(context: common.UIAbilityContext, permission: IPermissionService) {
    this.context = context;
    this.permission = permission;
  }

  setStateListener(listener: RecordingStateListener): void {
    this.listener = listener;
  }

  isRecording(): boolean {
    return this.state === RecordingState.Recording || this.state === RecordingState.Paused;
  }

  async getAudioLevel(): Promise<number> {
    return 0;
  }

  async start(options: RecordingOptions): Promise<void> {
    if (this.recorder !== undefined) {
      throw new Error('已有录屏正在进行');
    }

    this.setState(RecordingState.Preparing, '正在准备录屏...');
    if (options.microphone) {
      const granted = await this.permission.requestMicrophone();
      if (!granted) {
        this.setState(RecordingState.Error, '麦克风权限未授予');
        throw new Error('麦克风权限未授予，无法录制麦克风声音');
      }
    }

    try {
      this.recorder = await media.createAVScreenCaptureRecorder();
      this.path = this.createPath();
      this.file = await fileIo.open(this.path,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      const displayInfo = display.getDefaultDisplaySync();
      const width = Math.max(64, Math.floor(displayInfo.width / 64) * 64);
      const height = Math.max(64, displayInfo.height);

      const config: media.AVScreenCaptureRecordConfig = {
        frameWidth: width,
        frameHeight: height,
        fd: this.file.fd,
        videoBitrate: 10000000,
        audioSampleRate: 48000,
        audioChannelCount: 2,
        audioBitrate: 96000,
        preset: media.AVScreenCaptureRecordPreset.SCREEN_RECORD_PRESET_H264_AAC_MP4
      };

      this.recorder.on('stateChange', (stateCode: media.AVScreenCaptureStateCode) => {
        this.handleStateChange(stateCode);
      });
      this.recorder.on('error', (error: BusinessError) => {
        this.fail(error.message);
      });

      await this.recorder.init(config);
      await this.recorder.setMicEnabled(options.microphone);
      await this.recorder.startRecording();
      this.setState(RecordingState.Recording, '录制中');
    } catch (error) {
      const businessError = error as BusinessError;
      await this.fail(businessError.message === undefined ? '录屏启动失败' : businessError.message);
      throw error;
    }
  }

  async stop(): Promise<RecordingResult> {
    if (this.recorder === undefined) {
      return new RecordingResult(this.path);
    }

    this.setState(RecordingState.Stopping, '正在保存...');
    try {
      await this.recorder.stopRecording();
    } catch (error) {
      // The system may already have stopped after the user tapped its capsule.
    }

    await this.releaseRecorder();
    this.setState(RecordingState.Saved, '录屏已保存');
    return new RecordingResult(this.path);
  }

  async pause(): Promise<void> {
    // pauseRecording/resumeRecording require API 26.0.0; this project targets API 13.
    this.setState(this.state, '当前 API 版本不支持录屏暂停');
  }

  async resume(): Promise<void> {
    // pauseRecording/resumeRecording require API 26.0.0; this project targets API 13.
  }

  async release(): Promise<void> {
    await this.releaseRecorder();
    this.setState(RecordingState.Idle, '');
  }

  private handleStateChange(stateCode: media.AVScreenCaptureStateCode): void {
    if (stateCode === media.AVScreenCaptureStateCode.SCREENCAPTURE_STATE_STARTED) {
      this.setState(RecordingState.Recording, '录制中');
      return;
    }

    if (stateCode === media.AVScreenCaptureStateCode.SCREENCAPTURE_STATE_CANCELED) {
      this.fail('用户未允许录屏');
      return;
    }

    if (stateCode === media.AVScreenCaptureStateCode.SCREENCAPTURE_STATE_STOPPED_BY_USER) {
      void this.finishFromSystem();
    }
  }

  private async finishFromSystem(): Promise<void> {
    if (this.finishing) {
      return;
    }

    this.finishing = true;
    try {
      await this.releaseRecorder();
      this.setState(RecordingState.Saved, '录屏已保存');
    } finally {
      this.finishing = false;
    }
  }

  private async fail(message: string): Promise<void> {
    if (this.state === RecordingState.Error) {
      return;
    }

    await this.releaseRecorder();
    this.setState(RecordingState.Error, message);
  }

  private async releaseRecorder(): Promise<void> {
    if (this.recorder !== undefined) {
      try {
        await this.recorder.release();
      } catch (error) {
        // Release is best effort; the file is closed below.
      }
      this.recorder = undefined;
    }

    if (this.file !== undefined) {
      try {
        fileIo.closeSync(this.file);
      } catch (error) {
        // Already closed by a system stop.
      }
      this.file = undefined;
    }
  }

  private setState(state: RecordingState, message: string): void {
    this.state = state;
    if (this.listener !== undefined) {
      this.listener(state, message);
    }
  }

  private createPath(): string {
    const directory = RecordingDirectory.path(this.context);
    if (!fileIo.accessSync(directory)) {
      fileIo.mkdirSync(directory);
    }

    return directory + '/Swallow_screen_' + this.timestamp() + '.mp4';
  }

  private timestamp(): string {
    const now = new Date();
    const pad = (value: number): string => value.toString().padStart(2, '0');
    return now.getFullYear().toString() + pad(now.getMonth() + 1) + pad(now.getDate()) +
      '_' + pad(now.getHours()) + pad(now.getMinutes()) + pad(now.getSeconds());
  }
}
