using Swallow.Windows.Contracts;
using Tesseract;

namespace Swallow.Windows.Infrastructure.Ocr;

/// <summary>
/// Unpackaged OCR backend. Windows.Media.Ocr requires package identity for
/// desktop apps, so this ships Tesseract plus chi_sim/eng traineddata.
/// </summary>
public sealed class TesseractOcrService : IOcrService
{
    private static readonly object Gate = new();
    private static TesseractEngine? _engine;

    public Task<string> RecognizeAsync(byte[] png) => Task.Run(() =>
    {
        var dataPath = Path.Combine(AppContext.BaseDirectory, "tessdata");
        if (!File.Exists(Path.Combine(dataPath, "chi_sim.traineddata")) ||
            !File.Exists(Path.Combine(dataPath, "eng.traineddata")))
        {
            throw new InvalidOperationException("缺少 tessdata/chi_sim.traineddata 或 tessdata/eng.traineddata。");
        }

        lock (Gate)
        {
            _engine ??= new TesseractEngine(dataPath, "chi_sim+eng", EngineMode.Default);
            using var pix = Pix.LoadFromMemory(png);
            using var page = _engine.Process(pix, PageSegMode.Auto);
            return page.GetText()?.Trim() ?? string.Empty;
        }
    });
}
