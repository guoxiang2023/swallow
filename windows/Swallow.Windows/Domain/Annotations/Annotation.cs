using Avalonia;
using Avalonia.Media;
using SkiaSharp;

namespace Swallow.Windows.Domain.Annotations;

public enum ToolKind
{
    None,
    Rectangle,
    Ellipse,
    Arrow,
    Pen,
    Mosaic,
    Text,
}

public enum CompletionKind
{
    Copy,
    Save,
}

public abstract record Annotation;

public sealed record RectangleAnnotation(Rect Bounds) : Annotation;

public sealed record EllipseAnnotation(Rect Bounds) : Annotation;

public sealed record ArrowAnnotation(Point Start, Point End) : Annotation;

public sealed record PenAnnotation(IReadOnlyList<Point> Points) : Annotation;

public sealed record MosaicAnnotation(Rect Bounds) : Annotation;

public sealed record TextAnnotation(Point Origin, string Text) : Annotation;

public sealed class AnnotationDocument
{
    private readonly List<Annotation> _items = new();

    public IReadOnlyList<Annotation> Items => _items;
    public bool CanUndo => _items.Count > 0;

    public void Add(Annotation annotation) => _items.Add(annotation);

    public void Undo()
    {
        if (_items.Count > 0)
        {
            _items.RemoveAt(_items.Count - 1);
        }
    }

    public void Clear() => _items.Clear();

    public void Translate(Vector delta)
    {
        if (delta.X == 0 && delta.Y == 0)
        {
            return;
        }

        for (var index = 0; index < _items.Count; index++)
        {
            _items[index] = _items[index] switch
            {
                RectangleAnnotation rectangle => new RectangleAnnotation(rectangle.Bounds.Translate(delta)),
                EllipseAnnotation ellipse => new EllipseAnnotation(ellipse.Bounds.Translate(delta)),
                ArrowAnnotation arrow => new ArrowAnnotation(
                    new Point(arrow.Start.X + delta.X, arrow.Start.Y + delta.Y),
                    new Point(arrow.End.X + delta.X, arrow.End.Y + delta.Y)),
                PenAnnotation pen => new PenAnnotation(
                    pen.Points.Select(point => new Point(point.X + delta.X, point.Y + delta.Y)).ToArray()),
                MosaicAnnotation mosaic => new MosaicAnnotation(mosaic.Bounds.Translate(delta)),
                TextAnnotation text => new TextAnnotation(
                    new Point(text.Origin.X + delta.X, text.Origin.Y + delta.Y), text.Text),
                _ => _items[index],
            };
        }
    }
}

public static class AnnotationStyle
{
    public const float StrokeWidth = 2.5f;
    public const float ArrowWidth = 3f;
    public const float FontSize = 16f;
    public const double MosaicBlock = 12d;

    public static readonly Color Color = Color.Parse("#FF3B30");
    public static readonly IBrush Brush = new SolidColorBrush(Color);
    public static readonly IPen Pen = new Pen(Brush, StrokeWidth);
    public static readonly IPen ArrowPen = new Pen(Brush, ArrowWidth);
    public static readonly SKColor SkiaColor = new(0xFF, 0x3B, 0x30);
}
