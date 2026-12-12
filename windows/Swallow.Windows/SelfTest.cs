using Avalonia;
using SkiaSharp;
using Swallow.Windows.Domain.Annotations;
using Swallow.Windows.Features.Recording;
using Swallow.Windows.Infrastructure.Imaging;
using Swallow.Windows.Infrastructure.Recording;

namespace Swallow.Windows;

internal static class SelfTest
{
    public static bool TryRun(string[] args)
    {
        if (args.Contains("--scrolltest", StringComparer.OrdinalIgnoreCase))
        {
            RunScrollTest();
            return true;
        }

        if (args.Contains("--audiotest", StringComparer.OrdinalIgnoreCase))
        {
            RunAudioTest();
            return true;
        }

        if (!args.Contains("--self-test", StringComparer.OrdinalIgnoreCase))
        {
            return false;
        }

        var output = args.SkipWhile(a => !a.Equals("--self-test", StringComparison.OrdinalIgnoreCase))
            .Skip(1)
            .FirstOrDefault();
        if (string.IsNullOrWhiteSpace(output))
        {
            output = Path.Combine(Path.GetTempPath(), "swallow-selftest.png");
        }

        using var bitmap = new SKBitmap(new SKImageInfo(1800, 1200, SKColorType.Bgra8888, SKAlphaType.Premul));
        using (var canvas = new SKCanvas(bitmap))
        {
            using var background = new SKPaint
            {
                Shader = SKShader.CreateLinearGradient(
                    new SKPoint(0, 0),
                    new SKPoint(1800, 1200),
                    new[] { new SKColor(0x1B, 0x2A, 0x41), new SKColor(0xE8, 0xEE, 0xF5) },
                    null,
                    SKShaderTileMode.Clamp),
            };
            canvas.DrawRect(new SKRect(0, 0, 1800, 1200), background);
        }

        var document = new AnnotationDocument();
        document.Add(new RectangleAnnotation(new Rect(160, 140, 240, 120)));
        document.Add(new EllipseAnnotation(new Rect(450, 140, 180, 120)));
        document.Add(new ArrowAnnotation(new Point(180, 420), new Point(390, 330)));
        document.Add(new PenAnnotation(new[] { new Point(500, 420), new Point(560, 390), new Point(620, 450), new Point(680, 380) }));
        document.Add(new MosaicAnnotation(new Rect(680, 160, 100, 80)));
        document.Add(new TextAnnotation(new Point(160, 300), "Swallow 截图"));

        var png = new AnnotationRenderer().Render(bitmap, new Rect(100, 80, 700, 440), document, 2);
        File.WriteAllBytes(output, png);
        Console.WriteLine($"self-test: {output} ({png.Length} bytes)");
        return true;
    }

    private static void RunAudioTest()
    {
        var buffer = new byte[] { 0x00, 0x80, 0xFF, 0x7F };
        var peak = AudioRecorderEngine.PeakAbsolute(buffer, buffer.Length);
        if (peak != 32768)
        {
            throw new InvalidOperationException($"PCM16 peak mismatch: {peak}");
        }

        Console.WriteLine($"audiotest: peak={peak} (0x8000 + 0x7fff)");
    }

    private static void RunScrollTest()
    {
        using var source = new SKBitmap(new SKImageInfo(300, 1400, SKColorType.Bgra8888, SKAlphaType.Premul));
        using (var canvas = new SKCanvas(source))
        {
            canvas.Clear(SKColors.White);
            var random = new Random(42);
            for (var y = 0; y < source.Height; y += 10)
            {
                for (var x = 0; x < source.Width; x += 10)
                {
                    var color = new SKColor(
                        (byte)random.Next(0, 220),
                        (byte)random.Next(0, 220),
                        (byte)random.Next(0, 220));
                    using var paint = new SKPaint { Color = color };
                    canvas.DrawRect(new SKRect(x, y, x + 10, y + 10), paint);
                }
            }
        }

        using var initial = CropFrame(source, 0);
        using var stitcher = new ScrollStitcher(initial);
        var heights = new List<int> { stitcher.Height };
        for (var offset = 100; offset <= 1000; offset += 100)
        {
            using var frame = CropFrame(source, offset);
            stitcher.Append(frame);
            heights.Add(stitcher.Height);
        }

        // Unchanged and blank frames must not grow the canvas.
        using (var unchanged = CropFrame(source, 1000))
        {
            stitcher.Append(unchanged);
        }

        using (var blank = new SKBitmap(new SKImageInfo(300, 400, SKColorType.Bgra8888, SKAlphaType.Premul)))
        {
            using var blankCanvas = new SKCanvas(blank);
            blankCanvas.Clear(SKColors.White);
            stitcher.Append(blank);
        }

        var png = stitcher.EncodePng();
        var output = Path.Combine(Path.GetTempPath(), "swallow-scrolltest.png");
        File.WriteAllBytes(output, png);
        Console.WriteLine($"scrolltest: {output}, heights={string.Join(",", heights)}, final={stitcher.Height}");
    }

    private static SKBitmap CropFrame(SKBitmap source, int offset)
    {
        var frame = new SKBitmap(new SKImageInfo(source.Width, 400, SKColorType.Bgra8888, SKAlphaType.Premul));
        using var canvas = new SKCanvas(frame);
        canvas.DrawBitmap(source,
            new SKRect(0, offset, source.Width, offset + 400),
            new SKRect(0, 0, source.Width, 400));
        return frame;
    }
}
