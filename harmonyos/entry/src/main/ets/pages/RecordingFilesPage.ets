import { promptAction, router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppContainer } from '../composition/AppContainer';
import { RecordingFile } from '../domain/RecordingFile';
import { RecordingMode } from '../domain/Recording';

@Entry
@Component
struct RecordingFilesPage {
  @State files: RecordingFile[] = [];
  @State loading: boolean = true;
  @State busyPath: string = '';
  @State message: string = '';
  private disposed: boolean = false;

  aboutToAppear(): void {
    void this.load();
  }

  aboutToDisappear(): void {
    this.disposed = true;
  }

  private async load(): Promise<void> {
    this.loading = true;
    try {
      const files = await AppContainer.get().recordingFileStore.list();
      if (!this.disposed) {
        this.files = files;
      }
    } catch (error) {
      const businessError = error as BusinessError;
      if (!this.disposed) {
        this.message = businessError.message === undefined ? '读取录制文件失败' : businessError.message;
      }
    } finally {
      if (!this.disposed) {
        this.loading = false;
      }
    }
  }

  private async save(file: RecordingFile): Promise<void> {
    if (this.busyPath.length > 0) {
      return;
    }

    this.busyPath = file.path;
    this.message = '';
    try {
      const exported = await AppContainer.get().recordingExporter.exportRecording(
        file.path, file.title, file.mode);
      this.message = exported.cleanupFailed
        ? '已保存，但清理沙箱文件失败'
        : '已保存: ' + file.name;
      await this.load();
    } catch (error) {
      const businessError = error as BusinessError;
      this.message = businessError.message === undefined ? '保存失败' : businessError.message;
    } finally {
      this.busyPath = '';
    }
  }

  private async remove(file: RecordingFile): Promise<void> {
    if (this.busyPath.length > 0) {
      return;
    }

    this.busyPath = file.path;
    this.message = '';
    try {
      await AppContainer.get().recordingFileStore.delete(file.path);
      this.message = '已删除: ' + file.name;
      await this.load();
    } catch (error) {
      const businessError = error as BusinessError;
      this.message = businessError.message === undefined ? '删除失败' : businessError.message;
    } finally {
      this.busyPath = '';
    }
  }

  private confirmDelete(file: RecordingFile): void {
    AlertDialog.show({
      title: '删除录制文件',
      message: file.name,
      primaryButton: {
        value: '取消',
        action: () => {}
      },
      secondaryButton: {
        value: '删除',
        fontColor: '#FF3B30',
        action: () => { void this.remove(file); }
      }
    });
  }

  private formatSize(size: number): string {
    if (size < 1024) {
      return size.toString() + ' B';
    }
    if (size < 1024 * 1024) {
      return (size / 1024).toFixed(1) + ' KB';
    }
    return (size / 1024 / 1024).toFixed(1) + ' MB';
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
        Text('录制文件')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor('#E8EAED')
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 10, bottom: 8 })

      Text('保存失败或取消导出后，录屏/录音会保留在这里，可重新保存或删除。')
        .fontSize(12)
        .fontColor('#8E98A3')
        .padding({ left: 18, right: 18, bottom: 8 })
        .alignSelf(ItemAlign.Start)

      if (this.message.length > 0) {
        Text(this.message)
          .fontSize(12)
          .fontColor(this.message.startsWith('已') ? '#8FD18B' : '#FF8A80')
          .padding({ left: 18, right: 18, bottom: 8 })
          .alignSelf(ItemAlign.Start)
      }

      if (this.loading) {
        Column() {
          Text('正在读取...')
            .fontSize(13)
            .fontColor('#AAB1BC')
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else if (this.files.length === 0) {
        Column({ space: 8 }) {
          Text('没有待处理的录制文件')
            .fontSize(15)
            .fontColor('#E8EAED')
          Text('正常保存完成后，沙箱文件会被清理。')
            .fontSize(12)
            .fontColor('#8E98A3')
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll() {
          Column({ space: 10 }) {
            ForEach(this.files, (file: RecordingFile) => {
              Column({ space: 8 }) {
                Text(file.name)
                  .fontSize(13)
                  .fontColor('#E8EAED')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .alignSelf(ItemAlign.Start)
                Text((file.mode === RecordingMode.Screen ? '录屏' : '录音') + ' · ' + this.formatSize(file.size))
                  .fontSize(11)
                  .fontColor('#8E98A3')
                  .alignSelf(ItemAlign.Start)
                Row({ space: 8 }) {
                  Button(this.busyPath === file.path ? '处理中...' : '保存')
                    .height(32)
                    .fontSize(12)
                    .backgroundColor('#FF3B30')
                    .fontColor(Color.White)
                    .enabled(this.busyPath.length === 0)
                    .onClick(() => { void this.save(file); })
                  Button('删除')
                    .height(32)
                    .fontSize(12)
                    .backgroundColor('#2A2E35')
                    .fontColor('#FF8A80')
                    .enabled(this.busyPath.length === 0)
                    .onClick(() => this.confirmDelete(file))
                }
                .width('100%')
              }
              .width('100%')
              .padding(14)
              .alignItems(HorizontalAlign.Start)
              .backgroundColor('#202329')
              .borderRadius(10)
            }, (file: RecordingFile) => file.path)
          }
          .padding({ left: 18, right: 18, bottom: 24 })
        }
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#181A1E')
  }
}
