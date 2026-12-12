import { image } from '@kit.ImageKit';
import { LengthMetricsUnit } from '@kit.ArkUI';
import { Annotation, AnnotationDocument, ToolKind } from '../../domain/Annotation';
import { Point } from '../../domain/Geometry';

type Painter = CanvasRenderingContext2D | OffscreenCanvasRenderingContext2D;

/**
 * Shared annotation renderer for both the on-screen Canvas and the
 * full-resolution OffscreenCanvas used for export. Coordinates are always in
 * source-image pixels; scale/offset only vary for the preview.
 */
export class AnnotationRenderer {
  private static readonly color: string = '#FF3B30';
  private static readonly strokeWidth: number = 2.5;
  private static readonly arrowWidth: number = 3;
  private static readonly fontSize: number = 16;
  private static readonly mosaicBlock: number = 12;

  static drawBase(painter: Painter, base: image.PixelMap, imageWidth: number, imageHeight: number,
    scale: number, offsetX: number, offsetY: number): void {
    painter.save();
    painter.imageSmoothingEnabled = true;
    painter.drawImage(base, 0, 0, imageWidth, imageHeight,
      offsetX, offsetY, imageWidth * scale, imageHeight * scale);
    painter.restore();
  }

  static drawAnnotations(painter: Painter, document: AnnotationDocument, draft: Annotation | undefined,
    base: image.PixelMap, scale: number, offsetX: number, offsetY: number): void {
    for (let index = 0; index < document.annotations.length; index++) {
      AnnotationRenderer.drawAnnotation(painter, document.annotations[index], base, scale, offsetX, offsetY);
    }

    if (draft !== undefined) {
      AnnotationRenderer.drawAnnotation(painter, draft, base, scale, offsetX, offsetY);
    }
  }

  private static drawAnnotation(painter: Painter, annotation: Annotation, base: image.PixelMap,
    scale: number, offsetX: number, offsetY: number): void {
    painter.save();
    painter.strokeStyle = AnnotationRenderer.color;
    painter.fillStyle = AnnotationRenderer.color;
    painter.lineWidth = AnnotationRenderer.strokeWidth * scale;
    painter.lineCap = 'round';
    painter.lineJoin = 'round';

    switch (annotation.kind) {
      case ToolKind.Rectangle:
        AnnotationRenderer.drawRectangle(painter, annotation, scale, offsetX, offsetY);
        break;
      case ToolKind.Ellipse:
        AnnotationRenderer.drawEllipse(painter, annotation, scale, offsetX, offsetY);
        break;
      case ToolKind.Arrow:
        AnnotationRenderer.drawArrow(painter, annotation, scale, offsetX, offsetY);
        break;
      case ToolKind.Pen:
        AnnotationRenderer.drawPen(painter, annotation, scale, offsetX, offsetY);
        break;
      case ToolKind.Mosaic:
        AnnotationRenderer.drawMosaic(painter, annotation, base, scale, offsetX, offsetY);
        break;
      case ToolKind.Text:
        AnnotationRenderer.drawText(painter, annotation, scale, offsetX, offsetY);
        break;
      default:
        break;
    }

    painter.restore();
  }

  private static drawRectangle(painter: Painter, annotation: Annotation, scale: number,
    offsetX: number, offsetY: number): void {
    const bounds = annotation.bounds;
    painter.beginPath();
    painter.rect(bounds.x * scale + offsetX, bounds.y * scale + offsetY,
      bounds.width * scale, bounds.height * scale);
    painter.stroke();
  }

  private static drawEllipse(painter: Painter, annotation: Annotation, scale: number,
    offsetX: number, offsetY: number): void {
    const bounds = annotation.bounds;
    const centerX = (bounds.x + bounds.width / 2) * scale + offsetX;
    const centerY = (bounds.y + bounds.height / 2) * scale + offsetY;
    painter.beginPath();
    painter.ellipse(centerX, centerY, Math.max(1, bounds.width * scale / 2),
      Math.max(1, bounds.height * scale / 2), 0, 0, Math.PI * 2);
    painter.stroke();
  }

  private static drawArrow(painter: Painter, annotation: Annotation, scale: number,
    offsetX: number, offsetY: number): void {
    if (annotation.points.length < 2) {
      return;
    }

    const start = AnnotationRenderer.toDisplay(annotation.points[0], scale, offsetX, offsetY);
    const end = AnnotationRenderer.toDisplay(annotation.points[1], scale, offsetX, offsetY);
    painter.lineWidth = AnnotationRenderer.arrowWidth * scale;
    painter.beginPath();
    painter.moveTo(start.x, start.y);
    painter.lineTo(end.x, end.y);
    painter.stroke();

    const angle = Math.atan2(end.y - start.y, end.x - start.x);
    const head = 12 * scale;
    const left = new Point(
      end.x - head * Math.cos(angle - Math.PI / 7),
      end.y - head * Math.sin(angle - Math.PI / 7)
    );
    const right = new Point(
      end.x - head * Math.cos(angle + Math.PI / 7),
      end.y - head * Math.sin(angle + Math.PI / 7)
    );
    painter.beginPath();
    painter.moveTo(end.x, end.y);
    painter.lineTo(left.x, left.y);
    painter.moveTo(end.x, end.y);
    painter.lineTo(right.x, right.y);
    painter.stroke();
  }

  private static drawPen(painter: Painter, annotation: Annotation, scale: number,
    offsetX: number, offsetY: number): void {
    if (annotation.points.length < 2) {
      return;
    }

    painter.beginPath();
    const first = AnnotationRenderer.toDisplay(annotation.points[0], scale, offsetX, offsetY);
    painter.moveTo(first.x, first.y);
    for (let index = 1; index < annotation.points.length; index++) {
      const point = AnnotationRenderer.toDisplay(annotation.points[index], scale, offsetX, offsetY);
      painter.lineTo(point.x, point.y);
    }
    painter.stroke();
  }

  private static drawMosaic(painter: Painter, annotation: Annotation, base: image.PixelMap,
    scale: number, offsetX: number, offsetY: number): void {
    const bounds = annotation.bounds;
    if (bounds.width < 2 || bounds.height < 2) {
      return;
    }

    const destinationX = bounds.x * scale + offsetX;
    const destinationY = bounds.y * scale + offsetY;
    const destinationWidth = Math.max(1, bounds.width * scale);
    const destinationHeight = Math.max(1, bounds.height * scale);
    const columns = Math.max(1, Math.floor(bounds.width / AnnotationRenderer.mosaicBlock));
    const rows = Math.max(1, Math.floor(bounds.height / AnnotationRenderer.mosaicBlock));

    painter.save();
    painter.beginPath();
    painter.rect(destinationX, destinationY, destinationWidth, destinationHeight);
    painter.clip();

    const small = new OffscreenCanvas(columns, rows, LengthMetricsUnit.PX);
    const smallContext = small.getContext('2d', new RenderingContextSettings(true));
    smallContext.drawImage(base, bounds.x, bounds.y, bounds.width, bounds.height, 0, 0, columns, rows);
    const mosaic = small.transferToImageBitmap();
    painter.imageSmoothingEnabled = false;
    painter.drawImage(mosaic, 0, 0, columns, rows,
      destinationX, destinationY, destinationWidth, destinationHeight);
    mosaic.close();
    painter.restore();
  }

  private static drawText(painter: Painter, annotation: Annotation, scale: number,
    offsetX: number, offsetY: number): void {
    if (annotation.text.length === 0 || annotation.points.length === 0) {
      return;
    }

    const point = AnnotationRenderer.toDisplay(annotation.points[0], scale, offsetX, offsetY);
    const size = Math.max(10, AnnotationRenderer.fontSize * scale);
    painter.font = size.toString() + 'px sans-serif';
    painter.textBaseline = 'top';
    painter.fillText(annotation.text, point.x, point.y);
  }

  private static toDisplay(point: Point, scale: number, offsetX: number, offsetY: number): Point {
    return new Point(point.x * scale + offsetX, point.y * scale + offsetY);
  }
}
