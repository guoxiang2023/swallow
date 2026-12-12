using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Media;
using Swallow.Windows.Domain.Annotations;

namespace Swallow.Windows.Features.Capture;

public sealed class CaptureOverlayControl : Control
{
    private enum DragMode
    {
        None,
        Selecting,
        Moving,
        Resizing,
        Drawing,
    }

    [Flags]
    private enum ResizeEdges
    {
        None = 0,
        Left = 1,
        Right = 2,
        Top = 4,
        Bottom = 8,
    }

    private const double EdgeHitSize = 8;
    private const double MinimumSelection = 8;

    private readonly CaptureOverlayWindow _owner;
    private readonly AnnotationDocument _document = new();
    private readonly List<Point> _penPoints = new();
    private Rect _selection;
    private Rect _dragStartSelection;
    private Point _start;
    private Point _dragStartPoint;
    private Point _pointer;
    private bool _hasSelection;
    private bool _pointerActive;
    private Annotation? _draft;
    private ToolKind _tool;
    private DragMode _dragMode;
    private ResizeEdges _resizeEdges;

    public CaptureOverlayControl(CaptureOverlayWindow owner)
    {
        _owner = owner;
        Focusable = true;
        Cursor = new Cursor(StandardCursorType.Cross);
    }

    public AnnotationDocument Document => _document;
    public Rect Selection => _selection;
    public bool HasSelection => _hasSelection;
    public ToolKind Tool => _tool;

    public void SetTool(ToolKind tool)
    {
        _tool = tool;
        UpdateCursor();
        InvalidateVisual();
    }

    public void Undo()
    {
        _document.Undo();
        InvalidateVisual();
    }

    public void AddText(Point origin, string text)
    {
        if (!string.IsNullOrWhiteSpace(text))
        {
            _document.Add(new TextAnnotation(origin, text.Trim()));
            InvalidateVisual();
        }
    }

    protected override void OnPointerPressed(PointerPressedEventArgs e)
    {
        var current = e.GetCurrentPoint(this);
        if (!current.Properties.IsLeftButtonPressed)
        {
            return;
        }

        _owner.BeginInteraction();
        Focus();
        _pointer = current.Position;
        _pointerActive = true;

        if (e.ClickCount == 2 && _tool == ToolKind.None && _hasSelection && _selection.Contains(_pointer))
        {
            _owner.CopySelection();
            return;
        }

        if (!_hasSelection || !_selection.Contains(_pointer))
        {
            StartNewSelection(_pointer);
            e.Pointer.Capture(this);
            InvalidateVisual();
            return;
        }

        if (_tool == ToolKind.Text)
        {
            _ = _owner.BeginTextInputAsync(_pointer);
            return;
        }

        if (_tool == ToolKind.None)
        {
            _dragStartSelection = _selection;
            _dragStartPoint = _pointer;
            var edges = HitTestResizeEdges(_pointer);
            if (edges != ResizeEdges.None)
            {
                _dragMode = DragMode.Resizing;
                _resizeEdges = edges;
            }
            else
            {
                _dragMode = DragMode.Moving;
            }

            e.Pointer.Capture(this);
            UpdateCursor();
            return;
        }

        _dragMode = DragMode.Drawing;
        _start = _pointer;
        _penPoints.Clear();
        if (_tool == ToolKind.Pen)
        {
            _penPoints.Add(_pointer);
            _draft = new PenAnnotation(_penPoints.ToArray());
        }
        else
        {
            _draft = CreateDraft(_start, _pointer);
        }

        e.Pointer.Capture(this);
        InvalidateVisual();
    }

    protected override void OnPointerMoved(PointerEventArgs e)
    {
        _pointer = e.GetPosition(this);
        _pointerActive = true;

        switch (_dragMode)
        {
            case DragMode.Selecting:
                _selection = Normalize(_start, _pointer);
                _owner.OnSelectionChanged();
                break;
            case DragMode.Moving:
                MoveSelection(_pointer);
                break;
            case DragMode.Resizing:
                ResizeSelection(_pointer);
                break;
            case DragMode.Drawing:
                if (_tool == ToolKind.Pen)
                {
                    if (_penPoints.Count == 0 || Distance(_penPoints[^1], _pointer) >= 1.2)
                    {
                        _penPoints.Add(_pointer);
                        _draft = new PenAnnotation(_penPoints.ToArray());
                    }
                }
                else
                {
                    _draft = CreateDraft(_start, _pointer);
                }

                break;
            default:
                UpdateCursor();
                break;
        }

        InvalidateVisual();
    }

    protected override void OnPointerReleased(PointerReleasedEventArgs e)
    {
        if (!_pointerActive)
        {
            return;
        }

        switch (_dragMode)
        {
            case DragMode.Selecting:
                if (_selection.Width >= MinimumSelection && _selection.Height >= MinimumSelection)
                {
                    _hasSelection = true;
                    _owner.OnSelectionCompleted();
                }
                else
                {
                    _hasSelection = false;
                    _selection = default;
                    _document.Clear();
                    _owner.OnSelectionChanged();
                }

                break;
            case DragMode.Drawing:
                if (_draft is not null && IsDraftValid(_draft))
                {
                    _document.Add(_draft);
                }

                _draft = null;
                _penPoints.Clear();
                break;
        }

        _dragMode = DragMode.None;
        _resizeEdges = ResizeEdges.None;
        _pointerActive = false;
        e.Pointer.Capture(null);
        UpdateCursor();
        InvalidateVisual();
    }

    protected override void OnPointerExited(PointerEventArgs e)
    {
        if (_dragMode == DragMode.None)
        {
            _pointerActive = false;
            UpdateCursor();
            InvalidateVisual();
        }
    }

    private void StartNewSelection(Point point)
    {
        _hasSelection = false;
        _dragMode = DragMode.Selecting;
        _draft = null;
        _document.Clear();
        _start = point;
        _selection = new Rect(point, point);
        _owner.OnSelectionStarted();
        _owner.OnSelectionChanged();
    }

    private void MoveSelection(Point pointer)
    {
        var dx = pointer.X - _dragStartPoint.X;
        var dy = pointer.Y - _dragStartPoint.Y;
        var x = Math.Clamp(_dragStartSelection.X + dx, 0, Math.Max(0, Bounds.Width - _dragStartSelection.Width));
        var y = Math.Clamp(_dragStartSelection.Y + dy, 0, Math.Max(0, Bounds.Height - _dragStartSelection.Height));
        ApplySelection(new Rect(x, y, _dragStartSelection.Width, _dragStartSelection.Height));
    }

    private void ResizeSelection(Point pointer)
    {
        var start = _dragStartSelection;
        var dx = pointer.X - _dragStartPoint.X;
        var dy = pointer.Y - _dragStartPoint.Y;
        var left = start.Left;
        var right = start.Right;
        var top = start.Top;
        var bottom = start.Bottom;

        if (_resizeEdges.HasFlag(ResizeEdges.Left))
        {
            left = Math.Clamp(start.Left + dx, 0, start.Right - MinimumSelection);
        }

        if (_resizeEdges.HasFlag(ResizeEdges.Right))
        {
            right = Math.Clamp(start.Right + dx, start.Left + MinimumSelection, Bounds.Width);
        }

        if (_resizeEdges.HasFlag(ResizeEdges.Top))
        {
            top = Math.Clamp(start.Top + dy, 0, start.Bottom - MinimumSelection);
        }

        if (_resizeEdges.HasFlag(ResizeEdges.Bottom))
        {
            bottom = Math.Clamp(start.Bottom + dy, start.Top + MinimumSelection, Bounds.Height);
        }

        ApplySelection(new Rect(left, top, Math.Max(0, right - left), Math.Max(0, bottom - top)));
    }

    private void ApplySelection(Rect selection)
    {
        var originDelta = selection.Position - _selection.Position;
        _selection = selection;
        _document.Translate(originDelta);
        _owner.OnSelectionChanged();
    }

    private ResizeEdges HitTestResizeEdges(Point point)
    {
        var edges = ResizeEdges.None;
        if (Math.Abs(point.X - _selection.Left) <= EdgeHitSize)
        {
            edges |= ResizeEdges.Left;
        }
        else if (Math.Abs(point.X - _selection.Right) <= EdgeHitSize)
        {
            edges |= ResizeEdges.Right;
        }

        if (Math.Abs(point.Y - _selection.Top) <= EdgeHitSize)
        {
            edges |= ResizeEdges.Top;
        }
        else if (Math.Abs(point.Y - _selection.Bottom) <= EdgeHitSize)
        {
            edges |= ResizeEdges.Bottom;
        }

        return edges;
    }

    private void UpdateCursor()
    {
        if (!_hasSelection || _dragMode == DragMode.Selecting || _dragMode == DragMode.Drawing)
        {
            Cursor = new Cursor(_tool == ToolKind.Text ? StandardCursorType.Ibeam : StandardCursorType.Cross);
            return;
        }

        if (_tool != ToolKind.None)
        {
            Cursor = new Cursor(_tool == ToolKind.Text ? StandardCursorType.Ibeam : StandardCursorType.Cross);
            return;
        }

        var edges = HitTestResizeEdges(_pointer);
        Cursor = edges switch
        {
            ResizeEdges.Left | ResizeEdges.Top => new Cursor(StandardCursorType.TopLeftCorner),
            ResizeEdges.Right | ResizeEdges.Top => new Cursor(StandardCursorType.TopRightCorner),
            ResizeEdges.Left | ResizeEdges.Bottom => new Cursor(StandardCursorType.BottomLeftCorner),
            ResizeEdges.Right | ResizeEdges.Bottom => new Cursor(StandardCursorType.BottomRightCorner),
            ResizeEdges.Left | ResizeEdges.Right => new Cursor(StandardCursorType.SizeWestEast),
            ResizeEdges.Top | ResizeEdges.Bottom => new Cursor(StandardCursorType.SizeNorthSouth),
            ResizeEdges.Left => new Cursor(StandardCursorType.SizeWestEast),
            ResizeEdges.Right => new Cursor(StandardCursorType.SizeWestEast),
            ResizeEdges.Top => new Cursor(StandardCursorType.SizeNorthSouth),
            ResizeEdges.Bottom => new Cursor(StandardCursorType.SizeNorthSouth),
            _ => new Cursor(StandardCursorType.SizeAll),
        };
    }

    public override void Render(DrawingContext context)
    {
        var bounds = new Rect(Bounds.Size);
        CaptureOverlayRenderer.Render(
            context,
            bounds,
            _hasSelection,
            _dragMode == DragMode.Selecting,
            _selection,
            _pointerActive,
            _pointer,
            _document.Items,
            _draft);
    }

    private Annotation CreateDraft(Point start, Point end)
    {
        return _tool switch
        {
            ToolKind.Ellipse => new EllipseAnnotation(Normalize(start, end)),
            ToolKind.Arrow => new ArrowAnnotation(start, end),
            ToolKind.Mosaic => new MosaicAnnotation(Normalize(start, end)),
            _ => new RectangleAnnotation(Normalize(start, end)),
        };
    }

    private static bool IsDraftValid(Annotation annotation) => annotation switch
    {
        RectangleAnnotation rect => rect.Bounds.Width >= 2 && rect.Bounds.Height >= 2,
        EllipseAnnotation ellipse => ellipse.Bounds.Width >= 2 && ellipse.Bounds.Height >= 2,
        MosaicAnnotation mosaic => mosaic.Bounds.Width >= 4 && mosaic.Bounds.Height >= 4,
        ArrowAnnotation arrow => Distance(arrow.Start, arrow.End) >= 4,
        PenAnnotation pen => pen.Points.Count >= 2,
        _ => false,
    };

    private Rect Normalize(Point start, Point end)
    {
        var x = Math.Clamp(Math.Min(start.X, end.X), 0, Bounds.Width);
        var y = Math.Clamp(Math.Min(start.Y, end.Y), 0, Bounds.Height);
        var right = Math.Clamp(Math.Max(start.X, end.X), 0, Bounds.Width);
        var bottom = Math.Clamp(Math.Max(start.Y, end.Y), 0, Bounds.Height);
        return new Rect(x, y, right - x, bottom - y);
    }

    private static double Distance(Point a, Point b)
    {
        var dx = a.X - b.X;
        var dy = a.Y - b.Y;
        return Math.Sqrt(dx * dx + dy * dy);
    }
}
