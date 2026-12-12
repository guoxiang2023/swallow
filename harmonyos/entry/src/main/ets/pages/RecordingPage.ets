import { promptAction, router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppContainer } from '../composition/AppContainer';
import { IRecordingCoordinator } from '../contracts/IRecordingCoordinator';
import { AudioLevel } from '../domain/AudioLevel';
import { RecordingMode, RecordingResult, RecordingState } from '../domain/Recording';
import { RecordingOptions } from '../domain/RecordingOptions';

@Entry
@Component
struct RecordingPage {
  private coordinator: IRecordingCoordinator | undefined = undefined;
  private mode: RecordingMode = RecordingMode.Screen;
  private timerId: number = -1;
  private levelTimerId: number = -1;
  private levelPolling: boolean = false;
  private finishing: boolean = false;
  private disposed: boolean = false;

  @State starting: boolean = false;
  @State optionsReady: boolean = false;
  @State started: boolean = false;
  @State microphone: boolean = true;
  @State elapsed: number = 0;
  @State status: string = '正在读取设置...';
  @State recording: boolean = false;
  @State paused: boolean = false;
  @State busy: boolean = false;
  @State savedPath: string = '';
  @State pendingSavePath: string = '';
  @State pendingSaveTitle: string = '';
  @State levels: number[] = [];
  @State levelDb: number = -60;
  @State backgroundWarning: string = '';

  aboutToAppear(): void {
    const mode = AppStorage.get<string>('swallow.recordingMode');
    this.mode = mode === 'audio' ? RecordingMode.Audio : RecordingMode.Screen;
    this.coordinator = AppContainer.get().recordingCoordinator;
    this.coordinator.setStateListener((state: RecordingState, message: string) => {
      if (this.disposed) {
        return;
      }
      this.status = message;
      this.recording = state === RecordingState.Recording || state === RecordingState.Paused;
      this.paused = state === RecordingState.Paused;
      if (state === RecordingState.Saved || state === RecordingState.Error || state === RecordingState.Idle) {
        this.stopLevelTimer();
      }
      if (state === RecordingState.Saved && !this.busy) {
        void this.completeRecording();
      }
    });
    void this.prepare();
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.stopTimer();
    this.stopLevelTimer();
    if (this.coordinator === undefined || this.starting) {
      // A pending start is completed by start(); it stops the service once
      // the permission/native startup await returns.
      return;
    }

    void this.detachService();
  }

  onBackPress(): boolean {
    if (this.recording) {
      void this.stop();
      return true;
    }
    return this.busy;
  }

  private leavePage(): void {
    if (this.recording) {
      void this.stop();
      return;
    }
    if (this.busy) {
      return;
    }
    void router.back();
  }

  private async detachService(): Promise<void> {
    if (this.coordinator === undefined) {
      return;
    }

    if (this.coordinator.isActive()) {
      await this.coordinator.stop();
    }
  }

  private async prepare(): Promise<void> {
    try {
      const options = await AppContainer.get().settingsStore.loadRecordingOptions();
      if (this.disposed) {
        return;
      }
      this.microphone = this.mode === RecordingMode.Audio ? true : options.microphone;
      this.status = '设置录制选项';
    } catch (error) {
      if (this.disposed) {
        return;
      }
      const businessError = error as BusinessError;
      this.microphone = true;
      this.status = businessError.message === undefined ? '读取默认设置失败，使用默认值' : businessError.message;
    }
    if (!this.disposed) {
      this.optionsReady = true;
    }
  }

  private async start(): Promise<void> {
    if (this.coordinator === undefined || this.disposed || !this.optionsReady) {
      return;
    }

    this.starting = true;
    this.backgroundWarning = '';
    try {
      const options = new RecordingOptions(this.mode === RecordingMode.Audio ? true : this.microphone, true);
      await this.coordinator.start(this.mode, options);
      if (this.disposed) {
        // The page left while permission/native startup was pending. Do not
        // leave a recording running without its controls.
        await this.coordinator.stop();
        return;
      }
      this.started = true;
      this.backgroundWarning = this.coordinator.getBackgroundWarning();
      if (this.backgroundWarning.length > 0) {
        promptAction.showToast({ message: this.backgroundWarning, duration: 3000 });
      }
      this.startTimer();
      this.startLevelTimer();
    } catch (error) {
      if (!this.disposed) {
        this.started = false;
        const businessError = error as BusinessError;
        this.status = businessError.message === undefined ? '录制启动失败' : businessError.message;
        promptAction.showToast({ message: this.status, duration: 3000 });
      }
    } finally {
      this.starting = false;
    }
  }

  private async stop(): Promise<void> {
    if (this.coordinator === undefined || this.busy || this.finishing) {
      return;
    }

    this.busy = true;
    this.stopTimer();
    this.stopLevelTimer();
    try {
      const result = await this.coordinator.stop();
      await this.saveResult(result);
    } catch (error) {
      const businessError = error as BusinessError;
      this.status = businessError.message === undefined ? '保存失败' : businessError.message;
    } finally {
      this.busy = false;
    }
  }

  private async completeRecording(): Promise<void> {
    if (this.busy || this.finishing || this.coordinator === undefined) {
      return;
    }

    this.finishing = true;
    this.busy = true;
    this.stopTimer();
    this.stopLevelTimer();
    try {
      const result = await this.coordinator.stop();
      await this.saveResult(result);
    } catch (error) {
      const businessError = error as BusinessError;
      this.status = businessError.message === undefined ? '保存失败' : businessError.message;
    } finally {
      this.finishing = false;
      this.busy = false;
    }
  }

  private async saveResult(result: RecordingResult): Promise<void> {
    this.recording = false;
    if (result.path.length === 0) {
      // An inactive stop can race a retry-save button. Never discard a
      // previously recorded file when there is no new result.
      this.status = this.pendingSavePath.length > 0
        ? '没有新的录制文件，待保存文件仍保留'
        : '没有生成录制文件';
      return;
    }

    const title = (this.mode === RecordingMode.Screen ? 'Swallow_screen_' : 'Swallow_audio_') +
      this.timestamp();
    try {
      const exported = await AppContainer.get().recordingExporter.exportRecording(result.path, title, this.mode);
      this.savedPath = exported.uri;
      this.pendingSavePath = '';
      this.pendingSaveTitle = '';
      this.status = exported.cleanupFailed
        ? '已保存，但沙箱文件清理失败'
        : (this.mode === RecordingMode.Screen ? '已保存到图库' : '录音已保存');
      promptAction.showToast({ message: this.status, duration: 2000 });
    } catch (error) {
      const businessError = error as BusinessError;
      this.savedPath = result.path;
      this.pendingSavePath = result.path;
      this.pendingSaveTitle = title;
      this.status = '已录制，保存未完成，可重试: ' +
        (businessError.message === undefined ? result.path : businessError.message);
    }
  }

  private async retrySave(): Promise<void> {
    if (this.pendingSavePath.length === 0 || this.busy) {
      return;
    }

    this.busy = true;
    try {
      const exported = await AppContainer.get().recordingExporter.exportRecording(
        this.pendingSavePath, this.pendingSaveTitle, this.mode);
      this.savedPath = exported.uri;
      this.pendingSavePath = '';
      this.pendingSaveTitle = '';
      this.status = exported.cleanupFailed
        ? '已保存，但沙箱文件清理失败'
        : (this.mode === RecordingMode.Screen ? '已保存到图库' : '录音已保存');
      promptAction.showToast({ message: this.status, duration: 2000 });
    } catch (error) {
      const businessError = error as BusinessError;
      this.status = '保存仍未完成: ' +
        (businessError.message === undefined ? this.pendingSavePath : businessError.message);
    } finally {
      this.busy = false;
    }
  }

  private resetForNewRecording(): void {
    if (this.busy || this.finishing || this.starting) {
      return;
    }
    if (this.coordinator !== undefined && this.coordinator.isActive()) {
      this.status = '正在结束后台录制，请稍候';
      return;
    }

    this.started = false;
    this.recording = false;
    this.paused = false;
    this.elapsed = 0;
    this.savedPath = '';
    this.pendingSavePath = '';
    this.pendingSaveTitle = '';
    this.backgroundWarning = '';
    this.levels = [];
    this.levelDb = -60;
    this.status = '设置录制选项';
    this.stopTimer();
    this.stopLevelTimer();
  }

  private async togglePause(): Promise<void> {
    if (this.coordinator === undefined) {
      return;
    }

    try {
      if (this.paused) {
        await this.coordinator.resume();
      } else {
        await this.coordinator.pause();
      }
    } catch (error) {
      const businessError = error as BusinessError;
      this.status = businessError.message === undefined ? '操作失败' : businessError.message;
    }
  }

  private startTimer(): void {
    this.stopTimer();
    this.elapsed = 0;
    this.timerId = setInterval(() => {
      if (this.recording) {
        this.elapsed++;
      }
    }, 1000);
  }

  private stopTimer(): void {
    if (this.timerId !== -1) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
  }

  private startLevelTimer(): void {
    if (this.mode !== RecordingMode.Audio) {
      return;
    }

    this.stopLevelTimer();
    this.levelTimerId = setInterval(() => {
      void this.pollAudioLevel();
    }, 120);
  }

  private stopLevelTimer(): void {
    if (this.levelTimerId !== -1) {
      clearInterval(this.levelTimerId);
      this.levelTimerId = -1;
    }
  }

  private async pollAudioLevel(): Promise<void> {
    if (this.coordinator === undefined || this.levelPolling || !this.recording) {
      return;
    }

    this.levelPolling = true;
    try {
      const amplitude = await this.coordinator.getAudioLevel();
      if (this.disposed) {
        return;
      }
      const db = AudioLevel.toDecibels(amplitude);
      this.levelDb = db;
      const next = this.levels.slice();
      next.push(AudioLevel.toMeter(db));
      while (next.length > 48) {
        next.shift();
      }
      this.levels = next;
    } catch (error) {
      // A failed sample is not a recording failure; the next poll retries.
    } finally {
      this.levelPolling = false;
    }
  }

  private formatElapsed(): string {
    const minutes = Math.floor(this.elapsed / 60);
    const seconds = this.elapsed % 60;
    const pad = (value: number): string => value.toString().padStart(2, '0');
    return pad(minutes) + ':' + pad(seconds);
  }

  private timestamp(): string {
    const now = new Date();
    const pad = (value: number): string => value.toString().padStart(2, '0');
    return now.getFullYear().toString() + pad(now.getMonth() + 1) + pad(now.getDate()) +
      '_' + pad(now.getHours()) + pad(now.getMinutes()) + pad(now.getSeconds());
  }

  @Builder
  setupPanel() {
    Column({ space: 16 }) {
      Text(this.mode === RecordingMode.Screen ? '准备录制屏幕' : '准备录音')
        .fontSize(22)
        .fontWeight(FontWeight.Medium)
        .fontColor('#F2F4F7')

      if (!this.optionsReady) {
        Text('正在读取默认设置...')
          .fontSize(13)
          .fontColor('#9AA3AE')
      } else if (this.mode === RecordingMode.Audio) {
        Row({ space: 12 }) {
          Column({ space: 3 }) {
            Text('麦克风')
              .fontSize(13)
              .fontColor('#E8EAED')
              .alignSelf(ItemAlign.Start)
            Text('单独录音固定使用麦克风')
              .fontSize(11)
              .fontColor('#8E98A3')
              .alignSelf(ItemAlign.Start)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Toggle({ type: ToggleType.Switch, isOn: true })
            .enabled(false)
            .selectedColor('#666A70')
        }
        .width('100%')
      } else {
        Row({ space: 12 }) {
          Column({ space: 3 }) {
            Text('麦克风')
              .fontSize(13)
              .fontColor('#E8EAED')
              .alignSelf(ItemAlign.Start)
            Text(this.microphone ? '录入麦克风声音' : '不录入麦克风声音')
              .fontSize(11)
              .fontColor('#8E98A3')
              .alignSelf(ItemAlign.Start)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Toggle({ type: ToggleType.Switch, isOn: this.microphone })
            .enabled(!this.starting)
            .selectedColor('#FF3B30')
            .onChange((value: boolean) => { this.microphone = value; })
        }
        .width('100%')

        Row({ space: 12 }) {
          Column({ space: 3 }) {
            Text('系统声音')
              .fontSize(13)
              .fontColor('#E8EAED')
              .alignSelf(ItemAlign.Start)
            Text('系统固定采集，当前 API 不支持单独关闭')
              .fontSize(11)
              .fontColor('#8E98A3')
              .alignSelf(ItemAlign.Start)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Toggle({ type: ToggleType.Switch, isOn: true })
            .enabled(false)
            .selectedColor('#666A70')
        }
        .width('100%')
      }

      Button(this.starting ? '正在准备...' : (this.mode === RecordingMode.Screen ? '开始录屏' : '开始录音'))
        .width('100%')
        .height(50)
        .fontSize(17)
        .backgroundColor('#FF3B30')
        .fontColor(Color.White)
        .enabled(this.optionsReady && !this.starting)
        .onClick(() => { void this.start(); })

      if (this.status.length > 0) {
        Text(this.status)
          .fontSize(12)
          .fontColor(this.status === '设置录制选项' ? '#8E98A3' : '#FF8A80')
          .textAlign(TextAlign.Center)
      }

      Text('可在设置页修改默认值')
        .fontSize(11)
        .fontColor('#7F8994')
    }
    .width('100%')
    .padding({ left: 28, right: 28 })
  }

  build() {
    Column() {
      Row({ space: 10 }) {
        Button('←')
          .width(36)
          .height(32)
          .fontSize(18)
          .backgroundColor(Color.Transparent)
          .fontColor('#E8EAED')
          .onClick(() => this.leavePage())
        Text(this.mode === RecordingMode.Screen ? '屏幕录制' : '麦克风录音')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor('#E8EAED')
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 10, bottom: 8 })

      Column({ space: 18 }) {
        if (!this.started) {
          this.setupPanel()
        } else {
        Text(this.formatElapsed())
          .fontSize(48)
          .fontWeight(FontWeight.Light)
          .fontColor('#F2F4F7')
          .fontFamily('monospace')
        Text(this.status)
          .fontSize(14)
          .fontColor('#AAB1BC')
          .textAlign(TextAlign.Center)

        if (this.backgroundWarning.length > 0) {
          Text(this.backgroundWarning)
            .fontSize(12)
            .fontColor('#F5A623')
            .textAlign(TextAlign.Center)
            .padding({ left: 28, right: 28 })
        }

        if (this.mode === RecordingMode.Screen) {
          Text('系统录屏胶囊可随时结束录制；录制期间屏幕内容会由系统采集。')
            .fontSize(12)
            .fontColor('#8E98A3')
            .textAlign(TextAlign.Center)
            .padding({ left: 28, right: 28 })
        } else {
          Text(this.backgroundWarning.length > 0
            ? '后台录制不可用，请保持应用在前台；离开应用可能被系统挂起。'
            : '录音使用系统麦克风；返回应用后仍会继续录制，直到点击停止。')
            .fontSize(12)
            .fontColor('#8E98A3')
            .textAlign(TextAlign.Center)
            .padding({ left: 28, right: 28 })
        }

        if (this.mode === RecordingMode.Audio) {
          Column({ space: 6 }) {
            Row() {
              Text('输入电平')
                .fontSize(12)
                .fontColor('#AAB1BC')
              Blank()
              Text(this.levelDb.toFixed(0) + ' dB')
                .fontSize(12)
                .fontColor('#C8CDD4')
                .fontFamily('monospace')
            }
            .width('100%')

            Row({ space: 2 }) {
              ForEach(this.levels, (level: number, index: number) => {
                Column()
                  .width(4)
                  .height(Math.max(2, Math.round(level * 44)))
                  .backgroundColor(level > 0.86 ? '#FF3B30' : '#FF6B5A')
                  .borderRadius(2)
              }, (level: number, index: number) => index.toString() + ':' + level.toFixed(3))
            }
            .width('100%')
            .height(44)
            .alignItems(VerticalAlign.Bottom)
            .backgroundColor('#111317')
            .borderRadius(6)
          }
          .width('100%')
          .padding({ left: 18, right: 18 })
        }

        if (this.recording && !this.starting) {
          Row({ space: 12 }) {
            if (this.mode === RecordingMode.Audio) {
              Button(this.paused ? '继续' : '暂停')
                .layoutWeight(1)
                .height(48)
                .backgroundColor('#33373D')
                .fontColor('#E8EAED')
                .onClick(() => { void this.togglePause(); })
            }
            Button('停止并保存')
              .layoutWeight(1)
              .height(48)
              .backgroundColor('#FF3B30')
              .fontColor(Color.White)
              .onClick(() => { void this.stop(); })
          }
          .width('100%')
        }

        if (this.savedPath.length > 0) {
          Text('保存位置: ' + this.savedPath)
            .fontSize(11)
            .fontColor('#7F8994')
            .textAlign(TextAlign.Center)
            .padding({ left: 18, right: 18 })
        }

        if (this.pendingSavePath.length > 0) {
          Button(this.busy ? '正在保存...' : '重新保存')
            .height(40)
            .backgroundColor('#33373D')
            .fontColor('#E8EAED')
            .enabled(!this.busy)
            .onClick(() => { void this.retrySave(); })
        }

        if (!this.recording && !this.busy && !this.starting) {
          Button('重新录制')
            .height(40)
            .backgroundColor('#24272D')
            .fontColor('#E8EAED')
            .onClick(() => this.resetForNewRecording())
        }

        Button('返回首页')
          .height(40)
          .backgroundColor('#24272D')
          .fontColor('#E8EAED')
          .onClick(() => this.leavePage())
        }
      }
      .layoutWeight(1)
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({ left: 24, right: 24 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#181A1E')
  }
}
