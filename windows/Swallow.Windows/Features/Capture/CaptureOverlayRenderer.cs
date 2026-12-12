using System.Globalization;
using Avalonia;
using Avalonia.Media;
using Swallow.Windows.Domain.Annotations;

namespace Swallow.Windows.Features.Capture;

/// <summary>
/// Pure drawing for the frozen-screen overlay. Kept separate from pointer
/// state so the renderer can evolve independently from the selection model.
/// </summary>
internal static class CaptureOverlayRenderer
{
    private static readonly IBrush DimBrush = new SolidColorBrush(Color.FromArgb(150, 0, 0, 0));
    private static readonly IBrush HintBrush = new SolidColorBrush(Color.FromArgb(235, 255, 255, 255));
    private static readonly IBrush HintBackground = new SolidColorBrush(Color.FromArgb(150, 0, 0, 0));
    private static readonly IPen BorderPen = new Pen(Brushes.White, 1);
    private static readonly IPen CrosshairPen = new Pen(new SolidColorBrush(Color.FromArgb(160, 255, 255, 255)), 1);
    private static readonly IBrush MosaicBrush = new SolidColorBrush(Color.FromArgb(120, 20, 20, 20));
    private static readonly IPen MosaicPen = new Pen(new SolidColorBrush(Color.FromArgb(220, 255, 255, 255)), 1);

    public static void Render(DrawingContext context, Rect bounds, bool hasSelection,
        bool isSelecting, Rect selection, bool pointerActive, Point pointer,
        IReadOnlyList<Annotation> annotations, Annotation? draft)
    {
        // Avalonia hit-tests rendered shapes. Keep the selected interior
        // hit-testable even though the dimming path has a hole there.
        context.DrawRectangle(Brushes.Transparent, null, bounds);
        var liveSelection = selection.Width > 0 && selection.Height > 0;
        if (hasSelection || (isSelecting && liveSelection))
        {
            DrawDimOutside(context, bounds, selection);
            using (context.PushClip(selection))
            {
                foreach (var annotation in annotations)
                {
                    DrawAnnotation(context, annotation);
                }

                if (draft is not null)
                {
                    DrawAnnotation(context, draft);
                }
            }

            context.DrawRectangle(null, BorderPen, selection);
            DrawSizeBadge(context, bounds, selection);
        }
        else
        {
            context.DrawRectangle(DimBrush, null, bounds);
            DrawHint(context, bounds, "拖动选择区域   ·   Esc 取消");
            if (pointerActive)
            {
                context.DrawLine(CrosshairPen, new Point(pointer.X, 0), new Point(pointer.X, bounds.Height));
                context.DrawLine(CrosshairPen, new Point(0, pointer.Y), new Point(bounds.Width, pointer.Y));
            }
        }
    }

    private static void DrawDimOutside(DrawingContext context, Rect bounds, Rect selection)
    {
        if (selection.Top > 0)
        {
            context.DrawRectangle(DimBrush, null, new Rect(0, 0, bounds.Width, selection.Top));
        }

        if (selection.Bottom < bounds.Height)
        {
            context.DrawRectangle(DimBrush, null,
                new Rect(0, selection.Bottom, bounds.Width, bounds.Height - selection.Bottom));
        }

        if (selection.Left > 0)
        {
            context.DrawRectangle(DimBrush, null,
                new Rect(0, selection.Top, selection.Left, selection.Height));
        }

        if (selection.Right < bounds.Width)
        {
            context.DrawRectangle(DimBrush, null,
                new Rect(selection.Right, selection.Top, bounds.Width - selection.Right, selection.Height));
        }
    }

    private static void DrawAnnotation(DrawingContext context, Annotation annotation)
    {
        switch (annotation)
        {
            case RectangleAnnotation rectangle:
                context.DrawRectangle(null, AnnotationStyle.Pen, rectangle.Bounds);
                break;
            case EllipseAnnotation ellipse:
                context.DrawEllipse(null, AnnotationStyle.Pen, ellipse.Bounds);
                break;
            case ArrowAnnotation arrow:
                DrawArrow(context, arrow.Start, arrow.End);
                break;
            case PenAnnotation pen:
                DrawPen(context, pen);
                break;
            case MosaicAnnotation mosaic:
                context.DrawRectangle(MosaicBrush, MosaicPen, mosaic.Bounds);
                DrawMosaicLabel(context, mosaic.Bounds);
                break;
            case TextAnnotation text:
                DrawText(context, text);
                break;
        }
    }

    private static void DrawArrow(DrawingContext context, Point start, Point end)
    {
        context.DrawLine(AnnotationStyle.ArrowPen, start, end);
        var angle = Math.Atan2(end.Y - start.Y, end.X - start.X);
        const double head = 12;
        var left = new Point(
            end.X - head * Math.Cos(angle - Math.PI / 7),
            end.Y - head * Math.Sin(angle - Math.PI / 7));
        var right = new Point(
            end.X - head * Math.Cos(angle + Math.PI / 7),
            end.Y - head * Math.Sin(angle + Math.PI / 7));
        context.DrawLine(AnnotationStyle.ArrowPen, end, left);
        context.DrawLine(AnnotationStyle.ArrowPen, end, right);
    }

    private static void DrawPen(DrawingContext context, PenAnnotation pen)
    {
        if (pen.Points.Count < 2)
        {
            return;
        }

        var geometry = new StreamGeometry();
        using (var stream = geometry.Open())
        {
            stream.BeginFigure(pen.Points[0], false);
            for (var index = 1; index < pen.Points.Count; index++)
            {
                stream.LineTo(pen.Points[index], true);
            }

            stream.EndFigure(false);
        }

        context.DrawGeometry(null, AnnotationStyle.Pen, geometry);
    }

    private static void DrawText(DrawingContext context, TextAnnotation text)
    {
        var formatted = new FormattedText(
            text.Text,
            CultureInfo.CurrentCulture,
            FlowDirection.LeftToRight,
            new Typeface("Microsoft YaHei"),
            AnnotationStyle.FontSize,
            AnnotationStyle.Brush);
        context.DrawText(formatted, text.Origin);
    }

    private static void DrawMosaicLabel(DrawingContext context, Rect rect)
    {
        if (rect.Width < 68 || rect.Height < 24)
        {
            return;
        }

        var formatted = new FormattedText(
            "马赛克",
            CultureInfo.CurrentCulture,
            FlowDirection.LeftToRight,
            new Typeface("Microsoft YaHei"),
            12,
            new SolidColorBrush(Color.FromArgb(220, 255, 255, 255)));
        context.DrawText(formatted, new Point(rect.X + 6, rect.Y + 4));
    }

    private static void DrawHint(DrawingContext context, Rect bounds, string text)
    {
        var formatted = new FormattedText(
            text,
            CultureInfo.CurrentCulture,
            FlowDirection.LeftToRight,
            new Typeface("Microsoft YaHei"),
            14,
            HintBrush);
        var width = formatted.Width + 28;
        var height = formatted.Height + 16;
        var x = (bounds.Width - width) / 2;
        var y = 28;
        context.DrawRectangle(HintBackground, null, new Rect(x, y, width, height), 8, 8);
        context.DrawText(formatted, new Point(x + 14, y + 8));
    }

    private static void DrawSizeBadge(DrawingContext context, Rect bounds, Rect selection)
    {
        var text = $"{Math.Round(selection.Width)} × {Math.Round(selection.Height)}";
        var formatted = new FormattedText(
            text,
            CultureInfo.CurrentCulture,
            FlowDirection.LeftToRight,
            new Typeface("Segoe UI"),
            12,
            Brushes.White);
        var width = formatted.Width + 14;
        var height = formatted.Height + 8;
        var x = selection.Right - width;
        var y = selection.Bottom + 6;
        if (y + height > bounds.Height - 4)
        {
            y = selection.Bottom - height - 6;
        }

        x = Math.Clamp(x, 4, Math.Max(4, bounds.Width - width - 4));
        y = Math.Clamp(y, 4, Math.Max(4, bounds.Height - height - 4));
        context.DrawRectangle(HintBackground, null, new Rect(x, y, width, height), 5, 5);
        context.DrawText(formatted, new Point(x + 7, y + 4));
    }
}
