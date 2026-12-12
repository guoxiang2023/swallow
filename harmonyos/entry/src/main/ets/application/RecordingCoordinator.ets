import { IRecordingBackgroundTask } from '../contracts/IRecordingBackgroundTask';
import { IRecordingCoordinator } from '../contracts/IRecordingCoordinator';
import { IRecordingService, RecordingStateListener } from '../contracts/IRecordingService';
import { RecordingMode, RecordingResult, RecordingState } from '../domain/Recording';
import { RecordingOptions } from '../domain/RecordingOptions';

/**
 * Single owner for screen and audio recording. This prevents two AV
 * recorders from running at once and gives pages/app teardown one place to
 * wait for a recording to stop.
 */
export class RecordingCoordinator implements IRecordingCoordinator {
  private readonly screenService: IRecordingService;
  private readonly audioService: IRecordingService;
  private readonly backgroundTask: IRecordingBackgroundTask;
  private activeService: IRecordingService | undefined = undefined;
  // Adapters await microphone permission before creating native recorders.
  // Keep the start promise so stop/release cannot race past a pending start.
  private startPromise: Promise<void> | undefined = undefined;
  private listener: RecordingStateListener | undefined = undefined;
  private backgroundWarning: string = '';
  private startupError: string = '';
  private errorCleanup: Promise<void> | undefined = undefined;
  private exiting: boolean = false;
  private stopPromise: Promise<RecordingResult> | undefined = undefined;
  private backgroundStopPromise: Promise<void> | undefined = undefined;

  constructor(screenService: IRecordingService, audioService: IRecordingService,
    backgroundTask: IRecordingBackgroundTask) {
    this.screenService = screenService;
    this.audioService = audioService;
    this.backgroundTask = backgroundTask;
    this.screenService.setStateListener((state: RecordingState, message: string) => {
      this.handleState(state, message);
    });
    this.audioService.setStateListener((state: RecordingState, message: string) => {
      this.handleState(state, message);
    });
  }

  setStateListener(listener: RecordingStateListener): void {
    this.listener = listener;
  }

  async start(mode: RecordingMode, options: RecordingOptions): Promise<void> {
    if (this.exiting) {
      throw new Error('应用正在退出，不能开始录制');
    }
    if (this.errorCleanup !== undefined) {
      await this.errorCleanup;
    }
    // release() can run while this retry waits for terminal cleanup.
    if (this.exiting) {
      throw new Error('应用正在退出，不能开始录制');
    }
    if (this.activeService !== undefined) {
      throw new Error('已有录屏或录音正在进行');
    }

    const service = mode === RecordingMode.Screen ? this.screenService : this.audioService;
    this.activeService = service;
    this.backgroundWarning = '';
    this.startupError = '';
    const startPromise = this.startActive(service, options);
    this.startPromise = startPromise;
    try {
      await startPromise;
      this.throwIfStartupFailed();
    } catch (error) {
      // Cancel a late continuous-task grant before releasing the reservation.
      await this.endBackground();
      if (this.activeService === service) {
        this.clearActive();
      }
      throw error;
    } finally {
      if (this.startPromise === startPromise) {
        this.startPromise = undefined;
      }
    }
  }

  async stop(): Promise<RecordingResult> {
    if (this.stopPromise !== undefined) {
      return await this.stopPromise;
    }

    const service = this.activeService;
    if (service === undefined) {
      return new RecordingResult('');
    }

    this.stopPromise = this.stopActive(service);
    try {
      return await this.stopPromise;
    } finally {
      this.stopPromise = undefined;
    }
  }

  private async startActive(service: IRecordingService, options: RecordingOptions): Promise<void> {
    // Huawei's background-recording guide starts foreground capture first,
    // then applies for the AUDIO_RECORDING continuous task. Keep both inside
    // the start promise so teardown cannot pass a pending task request.
    await service.start(options);
    this.throwIfStartupFailed();
    this.requireActiveCapture(service);

    const stopping = this.backgroundStopPromise;
    if (stopping !== undefined) {
      await stopping;
    }
    this.throwIfStartupFailed();
    this.requireActiveCapture(service);
    try {
      await this.backgroundTask.start();
    } catch (error) {
      // Recording already started; keep it foreground-only and surface the
      // limitation to RecordingPage instead of silently promising background.
      this.backgroundWarning = '后台长时任务申请失败，请保持应用在前台';
    }
    this.throwIfStartupFailed();
    this.requireActiveCapture(service);
  }

  private requireActiveCapture(service: IRecordingService): void {
    if (!service.isRecording()) {
      throw new Error('录制已结束');
    }
  }

  private throwIfStartupFailed(): void {
    if (this.startupError.length > 0) {
      throw new Error(this.startupError);
    }
  }

  private async stopActive(service: IRecordingService): Promise<RecordingResult> {
    await this.waitForStart();
    try {
      if (this.activeService !== service) {
        return new RecordingResult('');
      }
      return await service.stop();
    } finally {
      await this.endBackground();
      if (this.activeService === service) {
        this.clearActive();
      }
    }
  }

  private async endBackground(): Promise<void> {
    if (this.backgroundStopPromise !== undefined) {
      return await this.backgroundStopPromise;
    }

    this.backgroundStopPromise = this.backgroundTask.stop()
      .then(() => {})
      .catch(() => {})
      .then(() => { this.backgroundStopPromise = undefined; });
    return await this.backgroundStopPromise;
  }

  private async waitForStart(): Promise<void> {
    const pending = this.startPromise;
    if (pending === undefined) {
      return;
    }

    try {
      await pending;
    } catch (error) {
      // start() already reports the failure; teardown only needs it settled.
    }
  }

  async pause(): Promise<void> {
    await this.activeService?.pause();
  }

  async resume(): Promise<void> {
    await this.activeService?.resume();
  }

  isRecording(): boolean {
    return this.activeService !== undefined && this.activeService.isRecording();
  }

  getBackgroundWarning(): string {
    return this.backgroundWarning;
  }

  async getAudioLevel(): Promise<number> {
    const service = this.activeService;
    if (service === undefined || !service.isRecording()) {
      return 0;
    }
    return await service.getAudioLevel();
  }

  isActive(): boolean {
    return this.activeService !== undefined;
  }

  beginExit(): void {
    this.exiting = true;
  }

  async release(): Promise<void> {
    this.exiting = true;
    await this.waitForStart();
    try {
      await this.stop();
    } catch (error) {
      // Release the recorders below even if the state machine refuses stop.
    }
    this.clearActive();
    try {
      await this.screenService.release();
    } finally {
      try {
        await this.audioService.release();
      } finally {
        await this.endBackground();
      }
    }
  }

  private handleState(state: RecordingState, message: string): void {
    if (this.listener !== undefined) {
      this.listener(state, message);
    }
    // Saved must keep the adapter/path alive until RecordingPage consumes it
    // through stop(); clearing here would return an empty result.
    if (state === RecordingState.Error || state === RecordingState.Idle) {
      if (this.startPromise !== undefined) {
        // The native recorder failed while the continuous-task request is
        // still pending. Keep the session reserved; start() will cancel a
        // late grant and only then clear the owner.
        this.startupError = message.length > 0 ? message : '录制已结束';
        return;
      }

      const service = this.activeService;
      if (service !== undefined) {
        this.cleanupAfterTerminalState(service);
      }
    }
  }

  private cleanupAfterTerminalState(service: IRecordingService): void {
    if (this.errorCleanup !== undefined) {
      return;
    }

    const cleanup = this.endBackground().then(() => {
      if (this.activeService === service) {
        this.clearActive();
      }
    });
    this.errorCleanup = cleanup;
    cleanup.then(() => {
      if (this.errorCleanup === cleanup) {
        this.errorCleanup = undefined;
      }
    });
  }

  private clearActive(): void {
    this.activeService = undefined;
  }
}
