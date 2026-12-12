import { promptAction, router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppContainer } from '../composition/AppContainer';
import { CaptureRepository } from '../application/CaptureRepository';

@Entry
@Component
struct Index {
  @State busy: boolean = false;
  @State message: string = '';

  private async takeScreenshot(): Promise<void> {
    if (this.busy) {
      return;
    }

    this.busy = true;
    this.message = '';
    try {
      const capture = await AppContainer.get().screenshotService.pick();
      CaptureRepository.set(capture);
      await router.pushUrl({ url: 'pages/EditorPage' });
    } catch (error) {
      const businessError = error as BusinessError;
      if (businessError.code === 801) {
        this.message = '当前设备不支持第三方区域截图，请在 PC/2in1 设备上使用。';
      } else {
        this.message = businessError.message === undefined ? '截图失败' : businessError.message;
      }
      promptAction.showToast({ message: this.message, duration: 3000 });
    } finally {
      this.busy = false;
    }
  }

  private openRecording(mode: string): void {
    AppStorage.setOrCreate('swallow.recordingMode', mode);
    void router.pushUrl({ url: 'pages/RecordingPage' });
  }

  build() {
    Column() {
      Row() {
        Column({ space: 4 }) {
          Text('Swallow')
            .fontSize(30)
            .fontWeight(FontWeight.Bold)
            .fontColor('#F2F4F7')
          Text('轻量截图、标注、OCR 与录制')
            .fontSize(13)
            .fontColor('#9AA3AE')
        }
        .alignItems(HorizontalAlign.Start)
        Blank()
        Button('录制文件')
          .height(32)
          .fontSize(13)
          .backgroundColor('#24272D')
          .fontColor('#E8EAED')
          .margin({ right: 8 })
          .onClick(() => {
            void router.pushUrl({ url: 'pages/RecordingFilesPage' });
          })
        Button('设置')
          .height(32)
          .fontSize(13)
          .backgroundColor('#24272D')
          .fontColor('#E8EAED')
          .onClick(() => {
            void router.pushUrl({ url: 'pages/SettingsPage' });
          })
      }
      .width('100%')
      .padding({ left: 24, right: 24, top: 26, bottom: 18 })

      Column({ space: 14 }) {
        Button(this.busy ? '正在等待系统截图...' : '截图')
          .width('100%')
          .height(58)
          .fontSize(19)
          .fontWeight(FontWeight.Medium)
          .backgroundColor('#FF3B30')
          .fontColor(Color.White)
          .enabled(!this.busy)
          .onClick(() => { void this.takeScreenshot(); })

        Row({ space: 12 }) {
          Button('录屏')
            .layoutWeight(1)
            .height(48)
            .fontSize(16)
            .backgroundColor('#24272D')
            .fontColor('#E8EAED')
            .onClick(() => this.openRecording('screen'))
          Button('录音')
            .layoutWeight(1)
            .height(48)
            .fontSize(16)
            .backgroundColor('#24272D')
            .fontColor('#E8EAED')
            .onClick(() => this.openRecording('audio'))
        }
        .width('100%')
      }
      .width('100%')
      .padding({ left: 24, right: 24 })
      .margin({ top: 8 })

      Column({ space: 12 }) {
        Text('工作方式')
          .fontSize(14)
          .fontColor('#AAB1BC')
          .alignSelf(ItemAlign.Start)
        Text('截图调用 HarmonyOS 系统区域选择器，选中后进入标注编辑。')
          .fontSize(13)
          .fontColor('#C8CDD4')
          .lineHeight(20)
        Text('录屏使用系统 AVScreenCapture，录制系统声音与麦克风需要麦克风授权，系统会展示隐私提示。')
          .fontSize(13)
          .fontColor('#C8CDD4')
          .lineHeight(20)
        Text('保存图片/视频时会打开系统图库保存确认弹窗，不申请相册写入权限。')
          .fontSize(13)
          .fontColor('#C8CDD4')
          .lineHeight(20)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(18)
      .margin({ left: 24, right: 24, top: 24 })
      .backgroundColor('#202329')
      .borderRadius(12)

      Blank()

      if (this.message.length > 0) {
        Text(this.message)
          .fontSize(12)
          .fontColor('#FF8A80')
          .padding({ left: 24, right: 24, bottom: 12 })
          .width('100%')
      }

      Text('HarmonyOS PC · 64 位 · 截图/标注/OCR/录屏/录音')
        .fontSize(11)
        .fontColor('#6F7883')
        .padding({ bottom: 18 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#15171B')
  }
}
