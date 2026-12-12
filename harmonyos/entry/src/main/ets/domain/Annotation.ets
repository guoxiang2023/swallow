import { AnnotationRect, Point } from './Geometry';

export enum ToolKind {
  None,
  Rectangle,
  Ellipse,
  Arrow,
  Pen,
  Mosaic,
  Text
}

export class Annotation {
  kind: ToolKind;
  points: Point[] = [];
  text: string = '';

  constructor(kind: ToolKind, points: Point[] = [], text: string = '') {
    this.kind = kind;
    this.points = points;
    this.text = text;
  }

  get bounds(): AnnotationRect {
    if (this.points.length === 0) {
      return new AnnotationRect();
    }

    let minX = this.points[0].x;
    let minY = this.points[0].y;
    let maxX = minX;
    let maxY = minY;
    for (let index = 1; index < this.points.length; index++) {
      const point = this.points[index];
      minX = Math.min(minX, point.x);
      minY = Math.min(minY, point.y);
      maxX = Math.max(maxX, point.x);
      maxY = Math.max(maxY, point.y);
    }

    return new AnnotationRect(minX, minY, maxX - minX, maxY - minY);
  }
}

export class AnnotationDocument {
  private items: Annotation[] = [];

  get annotations(): Annotation[] {
    return this.items;
  }

  get canUndo(): boolean {
    return this.items.length > 0;
  }

  add(annotation: Annotation): void {
    this.items.push(annotation);
  }

  undo(): boolean {
    if (this.items.length === 0) {
      return false;
    }

    this.items.pop();
    return true;
  }

  clear(): void {
    this.items = [];
  }
}
