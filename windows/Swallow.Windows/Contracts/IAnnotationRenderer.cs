using Avalonia;
using SkiaSharp;
using Swallow.Windows.Domain.Annotations;

namespace Swallow.Windows.Contracts;

public interface IAnnotationRenderer
{
    byte[] Render(SKBitmap baseImage, Rect selection, AnnotationDocument document, double scale);
}
