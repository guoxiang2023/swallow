using Avalonia;
using Avalonia.Controls;
using Avalonia.Media;

namespace Swallow.Windows.Features.Recording;

public sealed class AudioLevelMeter : Control
{
    private const int Capacity = 120;
    private readonly Queue<double> _levels = new();
    private readonly IBrush _background = new SolidColorBrush(Color.Parse("#15171B"));
    private readonly IPen _linePen = new Pen(new SolidColorBrush(Color.Parse("#FF6B5A")), 1.5);
    private readonly IBrush _fill = new SolidColorBrush(Color.Parse("#33FF3B30"));

    public void AddLevel(double level)
    {
        _levels.Enqueue(Math.Clamp(level, 0, 1));
        while (_levels.Count > Capacity)
        {
            _levels.Dequeue();
        }

        InvalidateVisual();
    }

    public override void Render(DrawingContext context)
    {
        var bounds = new Rect(Bounds.Size);
        context.DrawRectangle(_background, null, bounds, 4, 4);
        if (_levels.Count < 2)
        {
            return;
        }

        var values = _levels.ToArray();
        var step = bounds.Width / (Capacity - 1);
        var geometry = new StreamGeometry();
        using (var stream = geometry.Open())
        {
            var start = new Point(0, bounds.Height - values[0] * bounds.Height);
            stream.BeginFigure(start, true);
            for (var index = 1; index < values.Length; index++)
            {
                stream.LineTo(new Point(index * step, bounds.Height - values[index] * bounds.Height), true);
            }

            stream.LineTo(new Point((values.Length - 1) * step, bounds.Height), false);
            stream.LineTo(new Point(0, bounds.Height), false);
            stream.EndFigure(true);
        }

        context.DrawGeometry(_fill, _linePen, geometry);
    }
}
