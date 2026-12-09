using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Shapes;

namespace Separatit;

internal sealed class TrackLevel
{
    internal int Volume { get; private set; } = 100;
    internal bool Muted { get; private set; }
    internal event Action? Changed;
    internal void Set(int volume, bool muted)
    {
        if (volume == Volume && muted == Muted) return;
        Volume = volume;
        Muted = muted;
        Changed?.Invoke();
    }
}

internal sealed class MixerTrack
{
    private readonly MixerWindow window;
    private readonly TrackLevel level;
    private readonly int? index;
    private readonly Slider fader;
    private readonly TextBlock label;
    private readonly TextBlock percentage;
    private readonly Button speaker;
    internal Button MuteButton => speaker;
    private bool rendering;

    private static readonly Geometry SpeakerCone = Geometry.Parse("M0,5 L4,5 8,1 8,13 4,9 0,9 Z");
    private static readonly Geometry SpeakerWaves = Geometry.Parse("M11,4 Q14,7 11,10 M14,2 Q18,7 14,12");
    private static readonly Geometry SpeakerSlash = Geometry.Parse("M1,0 L16,14");

    internal Grid Row { get; }
    internal TrackMeter Meter { get; }

    internal MixerTrack(MixerWindow window, string name, int? index, TrackLevel level, bool compact = false)
    {
        this.window = window;
        this.level = level;
        this.index = index;
        Row = new Grid { Height = index is null ? 36 : compact ? 42 : 50 };
        foreach (var width in new[] { new GridLength(compact ? 75 : 86), new GridLength(1, GridUnitType.Star), new GridLength(56), new GridLength(40) })
            Row.ColumnDefinitions.Add(new ColumnDefinition { Width = width });

        label = new TextBlock { Text = name, VerticalAlignment = VerticalAlignment.Center, TextTrimming = TextTrimming.CharacterEllipsis };
        if (index is null) label.FontWeight = FontWeights.SemiBold;
        At(label, 0);
        var assembly = new Grid { Height = 37 };
        fader = new Slider { Value = 100, Style = (Style)window.FindResource("GainSlider"), Height = 25, VerticalAlignment = VerticalAlignment.Center };
        AutomationProperties.SetName(fader, name + " volume");
        if (index is null)
        {
            fader.Maximum = 100;
            AutomationProperties.SetAutomationId(fader, "masterVolume");
        }
        fader.SmallChange = 1;
        fader.LargeChange = 10;
        bool dragging = false;
        fader.AddHandler(System.Windows.Controls.Primitives.Thumb.DragStartedEvent, new System.Windows.Controls.Primitives.DragStartedEventHandler((_, _) => dragging = true));
        fader.AddHandler(System.Windows.Controls.Primitives.Thumb.DragCompletedEvent, new System.Windows.Controls.Primitives.DragCompletedEventHandler((_, _) => dragging = false));
        fader.ValueChanged += (_, _) =>
        {
            if (rendering) return;
            int value = dragging && Math.Abs(fader.Value - 100) < 2 ? 100 : (int)Math.Round(fader.Value);
            level.Set(value, level.Muted);
            if (dragging && value == 100 && fader.Value != 100) fader.Value = 100;
        };
        fader.MouseDoubleClick += (_, e) => { fader.Value = 100; e.Handled = true; };
        assembly.Children.Add(fader);
        Meter = new TrackMeter { Height = 4, VerticalAlignment = VerticalAlignment.Bottom, IsHitTestVisible = false };
        if (index is not null) assembly.Children.Add(Meter);
        At(assembly, 1);
        percentage = new TextBlock { FontSize = 12, Width = 34, TextAlignment = TextAlignment.Right, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Center };
        At(percentage, 2);
        speaker = new Button { Width = 28, Height = 28, Style = (Style)window.FindResource("QuietButton") };
        speaker.Content = new Image { Source = null, Width = 15, Height = 13 };
        speaker.Click += (_, _) => ToggleMute();
        if (index is null) AutomationProperties.SetAutomationId(speaker, "masterMute");
        At(speaker, 3);
        level.Changed += Render;
        ApplyTheme();
    }

    internal void ApplyTheme()
    {
        Meter.Idle = window.BrushFor("MeterIdle");
        Meter.Active = window.BrushFor("Secondary");
        Meter.InvalidateVisual();
        Render();
    }

    internal void Translate(string title)
    {
        label.Text = title;
        label.ToolTip = title;
        fader.ToolTip = window.Text("sliderHelp");
        AutomationProperties.SetName(fader, index is null ? title : window.Text("volume", title));
        Render();
    }

    internal void ToggleMute() => level.Set(level.Volume, !level.Muted);
    internal void Reset() => level.Set(100, false);

    private void Render()
    {
        bool muted = level.Muted;
        int value = level.Volume;
        rendering = true;
        fader.Value = value;
        rendering = false;
        fader.Tag = muted;
        AutomationProperties.SetHelpText(fader, $"{value}%");
        percentage.Text = $"{value}%";
        percentage.Foreground = window.BrushFor("Secondary");
        label.Foreground = window.BrushFor(muted ? "Secondary" : "Ink");
        fader.Foreground = window.BrushFor(muted ? "Rail" : "Ink");
        var color = window.BrushFor(muted ? "Ink" : "Secondary");
        var glyph = new DrawingGroup();
        glyph.Children.Add(new GeometryDrawing(color, null, SpeakerCone));
        glyph.Children.Add(new GeometryDrawing(null, new Pen(color, 1.6), muted ? SpeakerSlash : SpeakerWaves));
        ((Image)speaker.Content).Source = new DrawingImage(glyph);
        speaker.Background = muted ? window.BrushFor("Circle") : Brushes.Transparent;
        AutomationProperties.SetName(speaker, window.Text(muted ? "unmute" : "mute", label.Text));
        speaker.ToolTip = AutomationProperties.GetName(speaker) + (index is null ? "" : $" (Ctrl+{index + 1})");
    }

    private void At(UIElement element, int column) { Grid.SetColumn(element, column); Row.Children.Add(element); }
}

internal sealed class TrackMeter : FrameworkElement
{
    public bool IsVertical { get; set; }
    internal Brush Idle { get; set; } = Brushes.LightGray;
    internal Brush Active { get; set; } = Brushes.Gray;
    private double value;

    internal void Update(float peak)
    {
        var next = Math.Clamp((20 * Math.Log10(Math.Max(peak, .0001f)) + 48) / 48, 0, 1);
        if (Math.Abs(value - next) < .002) return;
        value = next;
        InvalidateVisual();
    }

    protected override void OnRender(DrawingContext context)
    {
        double length = IsVertical ? ActualHeight : ActualWidth;
        int segments = (int)((length + 2) / 4);
        for (int i = 0; i < segments; i++)
        {
            var segment = IsVertical
                ? new Rect(0, ActualHeight - i * 4 - 2, ActualWidth, 2)
                : new Rect(i * 4, 0, 2, ActualHeight);
            context.DrawRoundedRectangle(i < value * segments ? Active : Idle, null, segment, 1, 1);
        }
    }
}
