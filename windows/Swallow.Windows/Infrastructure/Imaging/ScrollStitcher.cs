using SkiaSharp;

namespace Swallow.Windows.Infrastructure.Imaging;

public sealed class ScrollStitcher : IDisposable
{
    public const int MaximumHeight = 20000;
    private readonly SKBitmap _canvas;
    private readonly int _width;
    private readonly int _frameHeight;
    private SKBitmap _lastFrame;
    private int _height;

    public ScrollStitcher(SKBitmap initial)
    {
        _width = initial.Width;
        _frameHeight = initial.Height;
        _canvas = new SKBitmap(new SKImageInfo(_width, MaximumHeight, SKColorType.Bgra8888, SKAlphaType.Premul));
        using (var canvas = new SKCanvas(_canvas))
        {
            canvas.Clear(SKColors.Transparent);
            canvas.DrawBitmap(initial, 0, 0);
        }

        _height = initial.Height;
        _lastFrame = initial.Copy();
    }

    public int Height => _height;
    public int FrameHeight => _frameHeight;

    public int Append(SKBitmap frame)
    {
        if (frame.Width != _width || frame.Height != _frameHeight)
        {
            return 0;
        }

        var offset = FindScrollOffset(_lastFrame, frame);
        if (offset <= 0 || _height >= MaximumHeight)
        {
            // Keep the last accepted frame. If this tick was a miss, the next
            // successful match is measured from the last contiguous frame,
            // not from the gap.
            return 0;
        }

        var append = Math.Min(offset, MaximumHeight - _height);
        using (var canvas = new SKCanvas(_canvas))
        {
            canvas.DrawBitmap(frame,
                new SKRect(0, frame.Height - append, frame.Width, frame.Height),
                new SKRect(0, _height, _width, _height + append));
        }

        _height += append;
        _lastFrame.Dispose();
        _lastFrame = frame.Copy();
        return append;
    }

    public byte[] EncodePng()
    {
        using var output = new SKBitmap(new SKImageInfo(_width, _height, SKColorType.Bgra8888, SKAlphaType.Premul));
        using (var canvas = new SKCanvas(output))
        {
            canvas.DrawBitmap(_canvas,
                new SKRect(0, 0, _width, _height),
                new SKRect(0, 0, _width, _height));
        }

        using var image = SKImage.FromBitmap(output);
        using var data = image.Encode(SKEncodedImageFormat.Png, 100);
        if (data is null)
        {
            throw new InvalidOperationException("长截图 PNG 编码失败。");
        }

        return data.ToArray();
    }

    private static int FindScrollOffset(SKBitmap previous, SKBitmap current)
    {
        if (LooksUnchanged(previous, current))
        {
            return 0;
        }

        var bandHeight = Math.Min(48, Math.Max(8, previous.Height / 5));
        var previousY = previous.Height - bandHeight;
        var maxCurrentY = current.Height - bandHeight;
        if (maxCurrentY < 0)
        {
            return 0;
        }

        var widthStep = Math.Max(1, previous.Width / 180);
        var rowStep = Math.Max(1, bandHeight / 12);
        var bestOffset = 0;
        var bestError = double.MaxValue;

        for (var candidateY = 0; candidateY <= maxCurrentY; candidateY++)
        {
            var offset = previousY - candidateY;
            if (offset <= 0)
            {
                continue;
            }

            long error = 0;
            var samples = 0;
            for (var row = 0; row < bandHeight; row += rowStep)
            {
                for (var x = 0; x < previous.Width; x += widthStep)
                {
                    var a = previous.GetPixel(x, previousY + row);
                    var b = current.GetPixel(x, candidateY + row);
                    error += Math.Abs(a.Red - b.Red) + Math.Abs(a.Green - b.Green) + Math.Abs(a.Blue - b.Blue);
                    samples++;
                }
            }

            if (samples == 0)
            {
                continue;
            }

            var normalized = error / (samples * 3.0);
            if (normalized < bestError)
            {
                bestError = normalized;
                bestOffset = offset;
            }
        }

        if (bestOffset <= 0 || bestError > 14)
        {
            return 0;
        }

        // Adjacent offsets are the same scroll position within a few pixels.
        // A far-away tie means a repetitive band cannot prove a real scroll.
        var secondError = double.MaxValue;
        for (var candidateY = 0; candidateY <= maxCurrentY; candidateY++)
        {
            var offset = previousY - candidateY;
            if (offset <= 0 || Math.Abs(offset - bestOffset) <= 3)
            {
                continue;
            }

            long error = 0;
            var samples = 0;
            for (var row = 0; row < bandHeight; row += rowStep)
            {
                for (var x = 0; x < previous.Width; x += widthStep)
                {
                    var a = previous.GetPixel(x, previousY + row);
                    var b = current.GetPixel(x, candidateY + row);
                    error += Math.Abs(a.Red - b.Red) + Math.Abs(a.Green - b.Green) + Math.Abs(a.Blue - b.Blue);
                    samples++;
                }
            }

            if (samples > 0)
            {
                secondError = Math.Min(secondError, error / (samples * 3.0));
            }
        }

        if (secondError - bestError < 1.0)
        {
            return 0;
        }

        return bestOffset;
    }

    private static bool LooksUnchanged(SKBitmap previous, SKBitmap current)
    {
        if (previous.Width != current.Width || previous.Height != current.Height)
        {
            return false;
        }

        var stepX = Math.Max(1, previous.Width / 48);
        var stepY = Math.Max(1, previous.Height / 48);
        long error = 0;
        var samples = 0;
        for (var y = 0; y < previous.Height; y += stepY)
        {
            for (var x = 0; x < previous.Width; x += stepX)
            {
                var a = previous.GetPixel(x, y);
                var b = current.GetPixel(x, y);
                error += Math.Abs(a.Red - b.Red) + Math.Abs(a.Green - b.Green) + Math.Abs(a.Blue - b.Blue);
                samples++;
            }
        }

        return samples > 0 && error / (samples * 3.0) < 0.8;
    }

    public void Dispose()
    {
        _canvas.Dispose();
        _lastFrame.Dispose();
    }
}
