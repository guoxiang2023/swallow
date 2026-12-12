import { LengthMetricsUnit, promptAction, router } from '@kit.ArkUI';
import { KeyCode } from '@kit.InputKit';
import { image } from '@kit.ImageKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppContainer } from '../composition/AppContainer';
import { CaptureRepository } from '../application/CaptureRepository';
import { EditorDismissal } from '../application/EditorDismissal';
import { CaptureResult } from '../domain/CaptureResult';
import { Annotation, AnnotationDocument, ToolKind } from '../domain/Annotation';
import { Point } from '../domain/Geometry';
import { AnnotationRenderer } from '../infrastructure/rendering/AnnotationRenderer';

@Entry
@Component
struct EditorPage {
  private capture: CaptureResult | undefined = CaptureRepository.take();
  private document: AnnotationDocument = new AnnotationDocument();
  private draft: Annotation | undefined = undefined;
  private pendingTextPoint: Point = new Point();
  private canvasContext: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private fitScale: number = 1;
  private fitOffsetX: number = 0;
  private fitOffsetY: number = 0;
  private dismissal: EditorDismissal = new EditorDismissal(() => this.releaseCapture());

  @State tool: ToolKind = ToolKind.Rectangle;
  @State canvasWidth: number = 0;
  @State canvasHeight: number = 0;
  @State busy: boolean = false;
  @State status: string = '';
  @State hasAnnotation: boolean = false;
  @State textDialogOpen: boolean = false;

  private textDialog: CustomDialogController = new CustomDialogController({
    builder: TextInputDialog({
      confirm: (text: string) => this.commitText(text),
      cancel: () => {
        this.textDialogOpen = false;
      }
    }),
    autoCancel: false
  });

  aboutToDisappear(): void {
    this.dismissal.dismiss();
    CaptureRepository.clear();
  }

  build() {
    Column() {
      this.header()
      if (this.capture === undefined) {
        Column() {
          Text('没有可编辑的截图').fontColor('#AAB1BC').fontSize(16)
          Button('返回').margin({ top: 16 }).onClick(() => this.close())
        }.layoutWeight(1).justifyContent(FlexAlign.Center)
      } else {
        Stack() {
          Canvas(this.canvasContext)
            .width('100%')
            .height('100%')
            .onReady(() => this.redraw())
            .onAreaChange((_old: Area, area: Area) => {
              this.canvasWidth = Number(area.width);
              this.canvasHeight = Number(area.height);
              this.redraw();
            })
            .gesture(
              GestureGroup(GestureMode.Exclusive,
                TapGesture({ count: 1 })
                  .onAction((event: GestureEvent) => this.handleTap(event)),
                PanGesture({ fingers: 1, distance: 2 })
                  .onActionStart((event: GestureEvent) => this.beginStroke(event))
                  .onActionUpdate((event: GestureEvent) => this.updateStroke(event))
                  .onActionEnd((event: GestureEvent) => this.endStroke(event))
              )
            )
        }
        .width('100%')
        .layoutWeight(1)
        .margin({ left: 14, right: 14, top: 8, bottom: 8 })
        .borderRadius(10)
        .clip(true)
        .backgroundColor('#0E1013')

        this.toolbar()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#181A1E')
    .focusable(true)
    .defaultFocus(true)
    .onKeyEvent((event: KeyEvent) => this.handleKey(event))
  }

  private selectTool(kind: ToolKind): void {
    this.tool = this.tool === kind ? ToolKind.None : kind;
    this.draft = undefined;
    this.redraw();
  }

  private modifierPressed(event: KeyEvent, key: string): boolean {
    if (event.getModifierKeyState === undefined) {
      return false;
    }
    return event.getModifierKeyState([key]);
  }

  private handleKey(event: KeyEvent): void {
    if (event.type !== KeyType.Down || this.textDialogOpen) {
      return;
    }

    const ctrl = this.modifierPressed(event, 'Ctrl');
    const alt = this.modifierPressed(event, 'Alt');
    const shift = this.modifierPressed(event, 'Shift');

    if (event.keyCode === KeyCode.KEYCODE_ESCAPE) {
      if (!this.busy) {
        this.close();
      }
      event.stopPropagation();
      return;
    }

    if (event.keyCode === KeyCode.KEYCODE_ENTER && !ctrl && !alt && !shift) {
      void this.copyImage();
      event.stopPropagation();
      return;
    }

    if (ctrl && !alt && !shift) {
      switch (event.keyCode) {
        case KeyCode.KEYCODE_Z:
          this.undo();
          event.stopPropagation();
          break;
        case KeyCode.KEYCODE_C:
          void this.copyImage();
          event.stopPropagation();
          break;
        case KeyCode.KEYCODE_S:
          void this.saveImage();
          event.stopPropagation();
          break;
        default:
          break;
      }
      return;
    }

    if (ctrl || alt || shift) {
      return;
    }

    switch (event.keyCode) {
      case KeyCode.KEYCODE_R:
        this.selectTool(ToolKind.Rectangle);
        break;
      case KeyCode.KEYCODE_O:
        this.selectTool(ToolKind.Ellipse);
        break;
      case KeyCode.KEYCODE_A:
        this.selectTool(ToolKind.Arrow);
        break;
      case KeyCode.KEYCODE_P:
        this.selectTool(ToolKind.Pen);
        break;
      case KeyCode.KEYCODE_M:
        this.selectTool(ToolKind.Mosaic);
        break;
      case KeyCode.KEYCODE_T:
        this.selectTool(ToolKind.Text);
        break;
      default:
        return;
    }

    event.stopPropagation();
  }

  @Builder
  header() {
    Row({ space: 10 }) {
      Button('←')
        .fontSize(18)
        .width(36)
        .height(32)
        .backgroundColor(Color.Transparent)
        .fontColor('#E8EAED')
        .onClick(() => this.close())
      Text('截图编辑')
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor('#E8EAED')
      Blank()
      Button('OCR')
        .height(32)
        .fontSize(13)
        .backgroundColor('#24272D')
        .fontColor('#E8EAED')
        .enabled(!this.busy)
        .onClick(() => { void this.runOcr(); })
      Button('复制')
        .height(32)
        .fontSize(13)
        .backgroundColor('#CCFF3B30')
        .fontColor(Color.White)
        .enabled(!this.busy)
        .onClick(() => { void this.copyImage(); })
      Button('保存')
        .height(32)
        .fontSize(13)
        .backgroundColor('#24272D')
        .fontColor('#E8EAED')
        .enabled(!this.busy)
        .onClick(() => { void this.saveImage(); })
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 6 })
  }

  @Builder
  toolbar() {
    Scroll() {
      Row({ space: 6 }) {
        this.toolButton('矩形', ToolKind.Rectangle)
        this.toolButton('椭圆', ToolKind.Ellipse)
        this.toolButton('箭头', ToolKind.Arrow)
        this.toolButton('画笔', ToolKind.Pen)
        this.toolButton('马赛克', ToolKind.Mosaic)
        this.toolButton('文字', ToolKind.Text)
        Divider().vertical(true).height(20).color('#44FFFFFF')
        Button('撤销')
          .height(34)
          .fontSize(13)
          .backgroundColor('#24272D')
          .fontColor('#E8EAED')
          .enabled(this.hasAnnotation)
          .onClick(() => this.undo())
        if (this.status.length > 0) {
          Text(this.status)
            .fontSize(12)
            .fontColor('#AAB1BC')
            .margin({ left: 8 })
        }
      }
      .padding({ left: 14, right: 14, top: 8, bottom: 12 })
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
  }

  @Builder
  toolButton(label: string, kind: ToolKind) {
    Button(label)
      .height(34)
      .fontSize(13)
      .backgroundColor(this.tool === kind ? '#66FF3B30' : '#24272D')
      .fontColor(this.tool === kind ? '#FF6B5A' : '#E8EAED')
      .onClick(() => this.selectTool(kind))
  }

  private redraw(): void {
    if (this.capture === undefined || this.canvasWidth <= 0 || this.canvasHeight <= 0) {
      return;
    }

    const capture = this.capture;
    const scale = Math.min(this.canvasWidth / capture.width, this.canvasHeight / capture.height);
    if (scale <= 0) {
      return;
    }

    this.fitScale = scale;
    this.fitOffsetX = (this.canvasWidth - capture.width * scale) / 2;
    this.fitOffsetY = (this.canvasHeight - capture.height * scale) / 2;

    const context = this.canvasContext;
    context.clearRect(0, 0, this.canvasWidth, this.canvasHeight);
    context.fillStyle = '#0E1013';
    context.fillRect(0, 0, this.canvasWidth, this.canvasHeight);
    AnnotationRenderer.drawBase(context, capture.pixelMap, capture.width, capture.height,
      scale, this.fitOffsetX, this.fitOffsetY);
    AnnotationRenderer.drawAnnotations(context, this.document, this.draft, capture.pixelMap,
      scale, this.fitOffsetX, this.fitOffsetY);
  }

  private eventPoint(event: GestureEvent): Point {
    if (event.fingerList.length === 0) {
      return new Point();
    }
    return this.toImagePoint(event.fingerList[0].localX, event.fingerList[0].localY);
  }

  private toImagePoint(x: number, y: number): Point {
    if (this.capture === undefined || this.fitScale <= 0) {
      return new Point();
    }
    const imageX = (x - this.fitOffsetX) / this.fitScale;
    const imageY = (y - this.fitOffsetY) / this.fitScale;
    return new Point(
      Math.max(0, Math.min(this.capture.width, imageX)),
      Math.max(0, Math.min(this.capture.height, imageY))
    );
  }

  private beginStroke(event: GestureEvent): void {
    if (this.capture === undefined || this.busy || this.tool === ToolKind.None || this.tool === ToolKind.Text) {
      return;
    }

    const point = this.eventPoint(event);
    this.draft = new Annotation(this.tool, [point, point]);
    this.redraw();
  }

  private updateStroke(event: GestureEvent): void {
    if (this.draft === undefined) {
      return;
    }

    const point = this.eventPoint(event);
    if (this.tool === ToolKind.Pen) {
      this.draft.points.push(point);
    } else if (this.draft.points.length >= 2) {
      this.draft.points[1] = point;
    }
    this.redraw();
  }

  private endStroke(_event: GestureEvent): void {
    if (this.draft === undefined) {
      return;
    }

    if (this.isValid(this.draft)) {
      this.document.add(this.draft);
      this.hasAnnotation = this.document.canUndo;
    }
    this.draft = undefined;
    this.redraw();
  }

  private handleTap(event: GestureEvent): void {
    if (this.tool !== ToolKind.Text || this.busy) {
      return;
    }

    this.pendingTextPoint = this.eventPoint(event);
    this.textDialogOpen = true;
    this.textDialog.open();
  }

  private commitText(text: string): void {
    this.textDialogOpen = false;
    const value = text.trim();
    if (value.length === 0) {
      return;
    }

    this.document.add(new Annotation(ToolKind.Text, [this.pendingTextPoint], value));
    this.hasAnnotation = this.document.canUndo;
    this.redraw();
  }

  private isValid(annotation: Annotation): boolean {
    if (annotation.kind === ToolKind.Text) {
      return annotation.text.trim().length > 0;
    }
    if (annotation.kind === ToolKind.Pen) {
      return annotation.points.length > 1;
    }
    const bounds = annotation.bounds;
    return bounds.width >= 2 || bounds.height >= 2;
  }

  private undo(): void {
    if (this.document.undo()) {
      this.hasAnnotation = this.document.canUndo;
      this.redraw();
    }
  }

  private async exportPixelMap(): Promise<image.PixelMap> {
    if (this.capture === undefined) {
      throw new Error('截图不存在');
    }

    const capture = this.capture;
    const canvas = new OffscreenCanvas(capture.width, capture.height, LengthMetricsUnit.PX);
    const context = canvas.getContext('2d', new RenderingContextSettings(true));
    context.drawImage(capture.pixelMap, 0, 0, capture.width, capture.height,
      0, 0, capture.width, capture.height);
    AnnotationRenderer.drawAnnotations(context, this.document, undefined, capture.pixelMap, 1, 0, 0);
    return context.getPixelMap(0, 0, capture.width, capture.height);
  }

  private async copyImage(): Promise<void> {
    if (this.busy) {
      return;
    }

    this.beginBusy();
    let output: image.PixelMap | undefined = undefined;
    try {
      output = await this.exportPixelMap();
      await AppContainer.get().clipboardService.copyImage(output);
      if (this.dismissal.isDismissed()) {
        return;
      }
      this.showStatus('已复制到剪贴板');
      this.close();
    } catch (error) {
      if (!this.dismissal.isDismissed()) {
        this.showError(error as BusinessError);
      }
    } finally {
      if (output !== undefined) {
        output.release();
      }
      this.finishBusy();
    }
  }

  private async saveImage(): Promise<void> {
    if (this.busy) {
      return;
    }

    this.beginBusy();
    let output: image.PixelMap | undefined = undefined;
    try {
      output = await this.exportPixelMap();
      const title = 'Swallow_' + this.timestamp();
      const uri = await AppContainer.get().imageStore.saveImage(output, title);
      if (this.dismissal.isDismissed()) {
        return;
      }
      this.showStatus('已保存: ' + uri);
      this.close();
    } catch (error) {
      if (!this.dismissal.isDismissed()) {
        this.showError(error as BusinessError);
      }
    } finally {
      if (output !== undefined) {
        output.release();
      }
      this.finishBusy();
    }
  }

  private async runOcr(): Promise<void> {
    if (this.busy || this.dismissal.isDismissed() || this.capture === undefined) {
      return;
    }

    const capture = this.capture;
    this.beginBusy();
    try {
      // Windows recognizes the original selection without annotations.
      // Keep copy/save on the annotated export path instead.
      const text = await AppContainer.get().ocrService.recognize(capture.pixelMap);
      if (this.dismissal.isDismissed()) {
        return;
      }
      if (text.length === 0) {
        this.showStatus('未识别到文字');
        return;
      }
      await AppContainer.get().clipboardService.copyText(text);
      if (!this.dismissal.isDismissed()) {
        this.showStatus('已复制 ' + text.length + ' 个字符');
      }
    } catch (error) {
      if (!this.dismissal.isDismissed()) {
        this.showError(error as BusinessError);
      }
    } finally {
      this.finishBusy();
    }
  }

  private showStatus(message: string): void {
    this.status = message;
    promptAction.showToast({ message: message, duration: 2000 });
  }

  private showError(error: BusinessError): void {
    const message = error.message === undefined ? '操作失败' : error.message;
    this.status = message;
    promptAction.showToast({ message: message, duration: 3000 });
  }

  private beginBusy(): void {
    this.busy = true;
    this.dismissal.begin();
  }

  private finishBusy(): void {
    this.busy = false;
    this.dismissal.finish();
  }

  private releaseCapture(): void {
    if (this.capture !== undefined) {
      this.capture.release();
      this.capture = undefined;
    }
  }

  private close(): void {
    if (!this.dismissal.dismiss()) {
      return;
    }
    CaptureRepository.clear();
    void router.back();
  }

  private timestamp(): string {
    const now = new Date();
    const pad = (value: number): string => value.toString().padStart(2, '0');
    return now.getFullYear().toString() + pad(now.getMonth() + 1) + pad(now.getDate()) +
      '_' + pad(now.getHours()) + pad(now.getMinutes()) + pad(now.getSeconds());
  }
}

@CustomDialog
struct TextInputDialog {
  controller?: CustomDialogController;
  confirm: (text: string) => void = () => {};
  cancel: () => void = () => {};
  @State text: string = '';

  build() {
    Column({ space: 12 }) {
      Text('添加文字')
        .fontSize(16)
        .fontColor('#E8EAED')
        .alignSelf(ItemAlign.Start)
      TextInput({ placeholder: '输入文字', text: this.text })
        .height(40)
        .onChange((value: string) => {
          this.text = value;
        })
      Row({ space: 8 }) {
        Button('取消')
          .layoutWeight(1)
          .backgroundColor('#24272D')
          .fontColor('#E8EAED')
          .onClick(() => {
            this.cancel();
            this.controller?.close();
          })
        Button('添加')
          .layoutWeight(1)
          .backgroundColor('#FF3B30')
          .fontColor(Color.White)
          .onClick(() => {
            this.confirm(this.text);
            this.controller?.close();
          })
      }
    }
    .padding(20)
    .width(320)
    .backgroundColor('#202124')
    .borderRadius(12)
  }
}
