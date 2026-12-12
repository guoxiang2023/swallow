import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppContainer } from '../composition/AppContainer';
import { RecordingOptions } from '../domain/RecordingOptions';

@Entry
@Component
struct SettingsPage {
  @State microphone: boolean = true;
  @State loaded: boolean = false;
  @State saving: boolean = false;
  @State status: string = '';
  private disposed: boolean = false;

  aboutToAppear(): void {
    void this.load();
  }

  aboutToDisappear(): void {
    this.disposed = true;
  }

  private async load(): Promise<void> {
    try {
      const options = await AppContainer.get().settingsStore.loadRecordingOptions();
      if (!this.disposed) {
        this.microphone = options.microphone;
        this.loaded = true;
      }
    } catch (error) {
      if (!this.disposed) {
        const businessError = error as BusinessError;
        this.status = businessError.message === undefined ? '读取设置失败' : businessError.message;
        this.loaded = true;
      }
    }
  }

  private async saveMicrophone(value: boolean): Promise<void> {
    this.microphone = value;
    this.saving = true;
    try {
      await AppContainer.get().settingsStore.saveRecordingOptions(new RecordingOptions(value, true));
      if (!this.disposed) {
        this.status = '已保存';
      }
    } catch (error) {
      if (!this.disposed) {
        const businessError = error as BusinessError;
        this.status = businessError.message === undefined ? '保存设置失败' : businessError.message;
      }
    } finally {
      this.saving = false;
    }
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
          .onClick(() => { void router.back(); })
        Text('设置与限制')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor('#E8EAED')
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 10, bottom: 8 })

      Scroll() {
        Column({ space: 14 }) {
          this.recordingDefaults()
          this.section('截图',
            '使用 @ohos.screenshot 的 pick() 系统区域选择器，不需要屏幕录制权限。当前官方接口仅支持 PC/2in1 主屏。')
          this.section('标注与 OCR',
            '标注使用 ArkUI Canvas；OCR 使用 Core Vision Kit，识别结果写入系统剪贴板。')
          this.section('录屏与录音',
            '录屏使用 AVScreenCaptureRecorder，录音使用 AVRecorder。麦克风可选，关闭时不申请麦克风权限；系统声音由系统录屏固定采集。录屏开始时会显示系统隐私提示。API 13 下录屏不支持暂停。录音页面会显示实时分贝电平。')
          this.section('保存',
            '生成图片/视频先写入应用沙箱，再通过系统图库保存确认弹窗写入图库，不申请 WRITE_IMAGEVIDEO。')
          this.section('平台限制',
            '当前 API 13 baseline 未接入全局快捷键；inputConsumer 应用快捷键从 API 14 起可用。录屏暂停从 API 26.0.0 起提供。后台录制依赖长时任务通知；系统托盘、跨应用贴图和完整长截图仍需验证对应权限。')
          this.section('数据位置',
            '临时截图/录屏位于应用沙箱 filesDir；保存后以系统图库返回的 URI 为准。')
        }
        .padding({ left: 18, right: 18, top: 8, bottom: 24 })
      }
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#181A1E')
  }

  @Builder
  recordingDefaults() {
    Column({ space: 12 }) {
      Text('录制默认值')
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor('#F2F4F7')
        .alignSelf(ItemAlign.Start)

      Row({ space: 12 }) {
        Column({ space: 3 }) {
          Text('麦克风')
            .fontSize(13)
            .fontColor('#E8EAED')
            .alignSelf(ItemAlign.Start)
          Text(this.microphone ? '录屏时录入麦克风' : '录屏时关闭麦克风')
            .fontSize(11)
            .fontColor('#8E98A3')
            .alignSelf(ItemAlign.Start)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Toggle({ type: ToggleType.Switch, isOn: this.microphone })
          .enabled(this.loaded && !this.saving)
          .selectedColor('#FF3B30')
          .onChange((value: boolean) => { void this.saveMicrophone(value); })
      }
      .width('100%')

      Row({ space: 12 }) {
        Column({ space: 3 }) {
          Text('系统声音')
            .fontSize(13)
            .fontColor('#E8EAED')
            .alignSelf(ItemAlign.Start)
          Text('系统录屏固定采集，当前 API 不支持单独关闭')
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

      Text('单独录音始终使用麦克风；录屏可关闭麦克风，仅保留系统声音。')
        .fontSize(11)
        .fontColor('#7F8994')
        .alignSelf(ItemAlign.Start)
        .lineHeight(17)

      if (this.status.length > 0) {
        Text(this.status)
          .fontSize(11)
          .fontColor(this.status === '已保存' ? '#8FD18B' : '#FF8A80')
          .alignSelf(ItemAlign.Start)
      }

      Row({ space: 8 }) {
        Button('恢复默认')
          .height(32)
          .fontSize(12)
          .backgroundColor('#2A2E35')
          .fontColor('#C8CDD4')
          .enabled(this.loaded && !this.saving && !this.microphone)
          .onClick(() => { void this.saveMicrophone(true); })
        Button('管理录制文件')
          .height(32)
          .fontSize(12)
          .backgroundColor('#2A2E35')
          .fontColor('#C8CDD4')
          .onClick(() => { void router.pushUrl({ url: 'pages/RecordingFilesPage' }); })
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(16)
    .backgroundColor('#202329')
    .borderRadius(10)
  }

  @Builder
  section(title: string, body: string) {
    Column({ space: 6 }) {
      Text(title)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor('#F2F4F7')
        .alignSelf(ItemAlign.Start)
      Text(body)
        .fontSize(13)
        .fontColor('#B8C0C9')
        .lineHeight(20)
        .alignSelf(ItemAlign.Start)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(16)
    .backgroundColor('#202329')
    .borderRadius(10)
  }
}
