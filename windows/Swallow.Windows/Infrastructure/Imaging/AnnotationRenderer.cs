using Avalonia;
using SkiaSharp;
using Swallow.Windows.Contracts;
using Swallow.Windows.Domain.Annotations;

namespace Swallow.Windows.Infrastructure.Imaging;

/// <summary>
/// Renders the final PNG. Coordinates in the document are screen-relative DIPs.
/// The base bitmap is physical pixels, so every coordinate is multiplied by
/// the screen scale exactly once.
/// </summary>
public sealed class AnnotationRenderer : IAnnotationRenderer
{
    public byte[] Render(SKBitmap baseImage, Rect selection, AnnotationDocument document, double scale)
    {
        var left = (int)Math.Floor(selection.X * scale);
        var top = (int)Math.Floor(selection.Y * scale);
        var right = (int)Math.Ceiling(selection.Right * scale);
        var bottom = (int)Math.Ceiling(selection.Bottom * scale);
        left = Math.Clamp(left, 0, baseImage.Width);
        top = Math.Clamp(top, 0, baseImage.Height);
        right = Math.Clamp(right, left, baseImage.Width);
        bottom = Math.Clamp(bottom, top, baseImage.Height);

        var width = right - left;
        var height = bottom - top;
        if (width <= 0 || height <= 0)
        {
            throw new InvalidOperationException("截图区域为空。");
        }

        using var output = new SKBitmap(new SKImageInfo(width, height, SKColorType.Bgra8888, SKAlphaType.Premul));
        using var canvas = new SKCanvas(output);
        canvas.Clear(SKColors.Black);

        using (var baseImageSkia = SKImage.FromBitmap(baseImage))
        using (var paint = new SKPaint { IsAntialias = true })
        {
            canvas.DrawImage(baseImageSkia,
                new SKRect(left, top, right, bottom),
                new SKRect(0, 0, width, height),
                paint);
        }

        canvas.Save();
        canvas.ClipRect(new SKRect(0, 0, width, height));
        foreach (var annotation in document.Items)
        {
            DrawAnnotation(canvas, baseImage, annotation, selection, scale, left, top);
        }

        canvas.Restore();

        using var image = SKImage.FromBitmap(output);
        using var data = image.Encode(SKEncodedImageFormat.Png, 100);
        if (data is null)
        {
            throw new InvalidOperationException("PNG 编码失败。");
        }

        return data.ToArray();
    }

    private static void DrawAnnotation(SKCanvas canvas, SKBitmap baseImage, Annotation annotation,
        Rect selection, double scale, int cropLeft, int cropTop)
    {
        switch (annotation)
        {
            case RectangleAnnotation rectangle:
            {
                var rect = ToOutputRect(rectangle.Bounds, selection, scale);
                using var paint = StrokePaint();
                canvas.DrawRect(rect, paint);
                break;
            }
            case EllipseAnnotation ellipse:
            {
                var rect = ToOutputRect(ellipse.Bounds, selection, scale);
                using var paint = StrokePaint();
                canvas.DrawOval(rect, paint);
                break;
            }
            case ArrowAnnotation arrow:
            {
                var start = ToOutputPoint(arrow.Start, selection, scale);
                var end = ToOutputPoint(arrow.End, selection, scale);
                using var paint = StrokePaint(AnnotationStyle.ArrowWidth * (float)scale);
                canvas.DrawLine(start, end, paint);

                var angle = Math.Atan2(end.Y - start.Y, end.X - start.X);
                var head = 12 * scale;
                var left = new SKPoint(
                    (float)(end.X - head * Math.Cos(angle - Math.PI / 7)),
                    (float)(end.Y - head * Math.Sin(angle - Math.PI / 7)));
                var right = new SKPoint(
                    (float)(end.X - head * Math.Cos(angle + Math.PI / 7)),
                    (float)(end.Y - head * Math.Sin(angle + Math.PI / 7)));
                canvas.DrawLine(end, left, paint);
                canvas.DrawLine(end, right, paint);
                break;
            }
            case PenAnnotation pen:
            {
                if (pen.Points.Count < 2)
                {
                    break;
                }

                using var path = new SKPath();
                var first = ToOutputPoint(pen.Points[0], selection, scale);
                path.MoveTo(first);
                foreach (var point in pen.Points.Skip(1))
                {
                    path.LineTo(ToOutputPoint(point, selection, scale));
                }

                using var paint = StrokePaint(AnnotationStyle.StrokeWidth * (float)scale);
                canvas.DrawPath(path, paint);
                break;
            }
            case MosaicAnnotation mosaic:
            {
                DrawMosaic(canvas, baseImage, mosaic.Bounds, selection, scale);
                break;
            }
            case TextAnnotation text:
            {
                DrawText(canvas, text, selection, scale);
                break;
            }
        }
    }

    private static void DrawMosaic(SKCanvas canvas, SKBitmap baseImage, Rect bounds, Rect selection, double scale)
    {
        var sourceLeft = (int)Math.Floor(bounds.X * scale);
        var sourceTop = (int)Math.Floor(bounds.Y * scale);
        var sourceRight = (int)Math.Ceiling(bounds.Right * scale);
        var sourceBottom = (int)Math.Ceiling(bounds.Bottom * scale);
        sourceLeft = Math.Clamp(sourceLeft, 0, baseImage.Width - 1);
        sourceTop = Math.Clamp(sourceTop, 0, baseImage.Height - 1);
        sourceRight = Math.Clamp(sourceRight, sourceLeft + 1, baseImage.Width);
        sourceBottom = Math.Clamp(sourceBottom, sourceTop + 1, baseImage.Height);

        var block = Math.Max(4, (int)Math.Round(AnnotationStyle.MosaicBlock * scale));
        var origin = new SKPoint(
            (float)((sourceLeft / scale - selection.X) * scale),
            (float)((sourceTop / scale - selection.Y) * scale));

        using var paint = new SKPaint { IsAntialias = false };
        for (var y = sourceTop; y < sourceBottom; y += block)
        {
            for (var x = sourceLeft; x < sourceRight; x += block)
            {
                var sampleX = Math.Min(baseImage.Width - 1, x + block / 2);
                var sampleY = Math.Min(baseImage.Height - 1, y + block / 2);
                paint.Color = baseImage.GetPixel(sampleX, sampleY);
                var width = Math.Min(block, sourceRight - x);
                var height = Math.Min(block, sourceBottom - y);
                canvas.DrawRect(new SKRect(
                    origin.X + (x - sourceLeft),
                    origin.Y + (y - sourceTop),
                    origin.X + (x - sourceLeft) + width,
                    origin.Y + (y - sourceTop) + height), paint);
            }
        }
    }

    private static void DrawText(SKCanvas canvas, TextAnnotation text, Rect selection, double scale)
    {
        var typeface = ResolveTypeface();
        using var font = new SKFont(typeface, (float)(AnnotationStyle.FontSize * scale));
        using var paint = new SKPaint { Color = AnnotationStyle.SkiaColor, IsAntialias = true };
        var origin = ToOutputPoint(text.Origin, selection, scale);
        var lineHeight = font.Size * 1.35f;
        var lines = text.Text.Replace("\r\n", "\n").Replace('\r', '\n').Split('\n');
        for (var index = 0; index < lines.Length; index++)
        {
            canvas.DrawText(lines[index], origin.X, origin.Y + lineHeight * (index + 1), font, paint);
        }
    }

    private static SKTypeface ResolveTypeface()
    {
        var cjk = SKFontManager.Default.MatchCharacter('中');
        if (cjk is not null)
        {
            return cjk;
        }

        foreach (var family in new[] { "Microsoft YaHei", "Segoe UI", "PingFang SC", "Noto Sans CJK SC" })
        {
            var typeface = SKTypeface.FromFamilyName(family);
            if (typeface is not null)
            {
                return typeface;
            }
        }

        return SKTypeface.Default;
    }

    private static SKPaint StrokePaint(float? width = null) => new()
    {
        Color = AnnotationStyle.SkiaColor,
        IsAntialias = true,
        Style = SKPaintStyle.Stroke,
        StrokeWidth = width ?? AnnotationStyle.StrokeWidth,
        StrokeCap = SKStrokeCap.Round,
        StrokeJoin = SKStrokeJoin.Round,
    };

    private static SKRect ToOutputRect(Rect rect, Rect selection, double scale) => new(
        (float)((rect.X - selection.X) * scale),
        (float)((rect.Y - selection.Y) * scale),
        (float)((rect.Right - selection.X) * scale),
        (float)((rect.Bottom - selection.Y) * scale));

    private static SKPoint ToOutputPoint(Point point, Rect selection, double scale) => new(
        (float)((point.X - selection.X) * scale),
        (float)((point.Y - selection.Y) * scale));
}
