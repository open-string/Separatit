using System.Diagnostics;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Data;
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
    private readonly Path speakerWaves;
    internal Button MuteButton => speaker;
    private bool rendering;

    private static readonly Geometry SpeakerCone = Geometry.Parse("M0,5 L4,5 8,1 8,13 4,9 0,9 Z");
    private static readonly Geometry SpeakerWaves = Geometry.Parse("M11,4 Q14,7 11,10 M14,2 Q18,7 14,12");
    private static readonly Geometry SpeakerSlash = Geometry.Parse("M1,0 L16,14");

    internal Grid Row { get; }
    internal TrackMeter Meter { get; }

    internal MixerTrack(MixerWindow window, string name, int? index, TrackLevel level)
    {
        this.window = window;
        this.level = level;
        this.index = index;
        Row = new Grid { Height = index is null ? 36 : 50 };
        foreach (var width in new[] { new GridLength(86), new GridLength(1, GridUnitType.Star), new GridLength(56), new GridLength(40) })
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
        speaker = new Button { Style = (Style)window.FindResource("IconButton") };
        // The glyph takes the button's color, so it turns to ink under the pointer as on the Mac.
        var foreground = new Binding(nameof(Control.Foreground)) { Source = speaker };
        var cone = new Path { Data = SpeakerCone };
        cone.SetBinding(Shape.FillProperty, foreground);
        speakerWaves = new Path { StrokeThickness = 1.6, StrokeStartLineCap = PenLineCap.Round, StrokeEndLineCap = PenLineCap.Round };
        speakerWaves.SetBinding(Shape.StrokeProperty, foreground);
        speaker.Content = new Viewbox { Width = 15, Height = 13, Child = new Canvas { Width = 16, Height = 14, Children = { cone, speakerWaves } } };
        speaker.Click += (_, _) => ToggleMute();
        if (index is null) AutomationProperties.SetAutomationId(speaker, "masterMute");
        At(speaker, 3);
        level.Changed += Render;
        ApplyTheme();
    }

    internal void ApplyTheme()
    {
        Meter.Idle = window.BrushFor("MeterIdle");
        Meter.Active = window.BrushFor("Ink");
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
        speakerWaves.Data = muted ? SpeakerSlash : SpeakerWaves;
        // A muted track keeps its speaker in ink, like the Mac's emphasized button.
        speaker.Tag = muted;
        AutomationProperties.SetName(speaker, window.Text(muted ? "unmute" : "mute", label.Text));
        speaker.ToolTip = AutomationProperties.GetName(speaker) + (index is null ? "" : $" (Ctrl+{index + 1})");
    }

    private void At(UIElement element, int column) { Grid.SetColumn(element, column); Row.Children.Add(element); }
}

internal sealed class TrackMeter : FrameworkElement
{
    // The quietest level shown. Full scale, 0 dBFS, fills the meter.
    private const double Floor = -48;
    // Falls at 40 dB a second, as on the Mac.
    private const double ReleasePerSecond = 40 / -Floor;

    internal Brush Idle { get; set; } = Brushes.LightGray;
    internal Brush Active { get; set; } = Brushes.Gray;
    private double value;
    private long lastUpdate;

    // Rises at once and falls at a steady rate in decibels.
    internal void Update(float peak)
    {
        long now = Stopwatch.GetTimestamp();
        double elapsed = lastUpdate == 0 ? 0 : (double)(now - lastUpdate) / Stopwatch.Frequency;
        lastUpdate = now;
        double target = Math.Clamp((20 * Math.Log10(Math.Max(peak, .0001f)) - Floor) / -Floor, 0, 1);
        double next = Math.Max(target, Math.Max(0, value - ReleasePerSecond * elapsed));
        if (Math.Abs(value - next) < .002) return;
        value = next;
        InvalidateVisual();
    }

    internal void Reset()
    {
        lastUpdate = 0;
        if (value == 0) return;
        value = 0;
        InvalidateVisual();
    }

    protected override void OnRender(DrawingContext context)
    {
        int segments = (int)((ActualWidth + 2) / 4);
        for (int i = 0; i < segments; i++)
            context.DrawRoundedRectangle(i < value * segments ? Active : Idle, null, new Rect(i * 4, 0, 2, ActualHeight), 1, 1);
    }
}

// A faint green dot that lights when the source has audio.
internal sealed class VolumeLight : FrameworkElement
{
    private const float SignalThreshold = .0003f;
    private const double LitOpacity = .35;

    public VolumeLight() => Opacity = 0;

    internal Brush Lit { get; set; } = Brushes.LimeGreen;

    internal void Update(float peak) => Opacity = float.IsFinite(peak) && peak >= SignalThreshold ? LitOpacity : 0;

    protected override void OnRender(DrawingContext context)
    {
        var center = new Point(ActualWidth / 2, ActualHeight / 2);
        double radius = Math.Min(ActualWidth, ActualHeight) / 2;
        context.DrawEllipse(Lit, null, center, radius, radius);
    }
}
