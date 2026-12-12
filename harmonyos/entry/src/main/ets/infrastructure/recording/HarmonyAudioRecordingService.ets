import { common } from '@kit.AbilityKit';
import { media } from '@kit.MediaKit';
import { fileIo } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { IRecordingService, RecordingStateListener } from '../../contracts/IRecordingService';
import { IPermissionService } from '../../contracts/IPermissionService';
import { RecordingOptions } from '../../domain/RecordingOptions';
import { RecordingDirectory } from './RecordingDirectory';
import { RecordingResult, RecordingState } from '../../domain/Recording';

export class HarmonyAudioRecordingService implements IRecordingService {
  private context: common.UIAbilityContext;
  private permission: IPermissionService;
  private recorder: media.AVRecorder | undefined = undefined;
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
    if (this.recorder === undefined) {
      return 0;
    }

    const state = this.recorder.state;
    if (state !== 'started' && state !== 'paused') {
      return 0;
    }

    try {
      return await this.recorder.getAudioCapturerMaxAmplitude();
    } catch (error) {
      return 0;
    }
  }

  async start(options: RecordingOptions): Promise<void> {
    if (!options.microphone) {
      throw new Error('单独录音必须使用麦克风');
    }

    this.setState(RecordingState.Preparing, '正在申请麦克风权限...');
    const granted = await this.permission.requestMicrophone();
    if (!granted) {
      this.setState(RecordingState.Error, '麦克风权限未授予');
      throw new Error('麦克风权限未授予');
    }

    try {
      this.recorder = await media.createAVRecorder();
      this.path = this.createPath();
      this.file = await fileIo.open(this.path,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);

      this.recorder.on('stateChange', (state: media.AVRecorderState) => {
        if (state === 'paused') {
          this.setState(RecordingState.Paused, '已暂停');
        } else if (state === 'started') {
          this.setState(RecordingState.Recording, '录音中');
        }
      });
      this.recorder.on('error', (error: BusinessError) => {
        void this.fail(error.message);
      });

      const config: media.AVRecorderConfig = {
        audioSourceType: media.AudioSourceType.AUDIO_SOURCE_TYPE_MIC,
        profile: {
          audioBitrate: 112000,
          audioChannels: 2,
          audioCodec: media.CodecMimeType.AUDIO_AAC,
          audioSampleRate: 48000,
          fileFormat: media.ContainerFormatType.CFT_MPEG_4A
        } as media.AVRecorderProfile,
        url: 'fd://' + this.file.fd.toString()
      };

      await this.recorder.prepare(config);
      await this.recorder.start();
      this.setState(RecordingState.Recording, '录音中');
    } catch (error) {
      const businessError = error as BusinessError;
      await this.fail(businessError.message === undefined ? '录音启动失败' : businessError.message);
      throw error;
    }
  }

  async stop(): Promise<RecordingResult> {
    if (this.recorder === undefined) {
      return new RecordingResult(this.path);
    }

    this.setState(RecordingState.Stopping, '正在保存...');
    try {
      const state = this.recorder.state;
      if (state === 'started' || state === 'paused') {
        await this.recorder.stop();
      }
    } catch (error) {
      // The state machine may already have stopped the recorder.
    }

    await this.releaseRecorder();
    this.setState(RecordingState.Saved, '录音已保存');
    return new RecordingResult(this.path);
  }

  async pause(): Promise<void> {
    if (this.recorder?.state === 'started') {
      await this.recorder.pause();
    }
  }

  async resume(): Promise<void> {
    if (this.recorder?.state === 'paused') {
      await this.recorder.resume();
    }
  }

  async release(): Promise<void> {
    await this.releaseRecorder();
    this.setState(RecordingState.Idle, '');
  }

  private async fail(message: string): Promise<void> {
    await this.releaseRecorder();
    this.setState(RecordingState.Error, message);
  }

  private async releaseRecorder(): Promise<void> {
    if (this.recorder !== undefined) {
      try {
        await this.recorder.release();
      } catch (error) {
        // Best effort after a state-machine failure.
      }
      this.recorder = undefined;
    }

    if (this.file !== undefined) {
      try {
        fileIo.closeSync(this.file);
      } catch (error) {
        // Already closed.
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

    return directory + '/Swallow_audio_' + this.timestamp() + '.m4a';
  }

  private timestamp(): string {
    const now = new Date();
    const pad = (value: number): string => value.toString().padStart(2, '0');
    return now.getFullYear().toString() + pad(now.getMonth() + 1) + pad(now.getDate()) +
      '_' + pad(now.getHours()) + pad(now.getMinutes()) + pad(now.getSeconds());
  }
}
