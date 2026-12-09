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

// A green dot that breathes with the source's loudness, as on the Mac. Its brightness follows the level in decibels,
// and a halo blooms past its bounds only when the sound is loud.
internal sealed class VolumeLight : FrameworkElement
{
    // The quietest level that lights the dot, as on the track meters.
    private const double Floor = -48;
    // The light reaches full brightness at a 20% input peak.
    private static readonly double Ceiling = 20 * Math.Log10(.2);
    // Time constants in seconds. The light rises with a beat and fades over about a second.
    private const double Attack = .05, Release = .35;
    // The halo's radius at full strength.
    private const double Reach = 12;

    private Color lit = Color.FromRgb(0x12, 0xCF, 0x52);
    private Brush litBrush = Brushes.LimeGreen, halo = Brushes.Transparent, core = Brushes.Transparent;
    private long lastUpdate;

    public VolumeLight() => Lit = lit;

    internal Brush Idle { get; set; } = Brushes.LightGray;

    internal Color Lit
    {
        get => lit;
        set
        {
            lit = value;
            litBrush = Frozen(new SolidColorBrush(value));
            // Bright at the dot's edge and fading softly, like light around an LED.
            double edge = 3 / Reach;
            var stops = new GradientStopCollection();
            foreach (var (offset, alpha) in new (double, double)[] { (0, 1), (edge, 1), (.42, .6), (.62, .25), (.82, .07), (1, 0) })
                stops.Add(new GradientStop(Color.FromArgb((byte)Math.Round(alpha * 255), value.R, value.G, value.B), offset));
            halo = Frozen(new RadialGradientBrush(stops));
            core = Frozen(new RadialGradientBrush(Color.FromArgb(191, 255, 255, 255), Color.FromArgb(0, 255, 255, 255)));
        }
    }

    // The smoothed level, from 0 at the floor to 1 at the ceiling, linear in decibels.
    internal double Level { get; private set; }

    internal void Update(float peak)
    {
        long now = Stopwatch.GetTimestamp();
        double elapsed = lastUpdate == 0 ? 0 : (double)(now - lastUpdate) / Stopwatch.Frequency;
        lastUpdate = now;
        double next = Next(Level, peak, elapsed);
        if (next < .002) next = 0;
        if (next == Level) return;
        Level = next;
        InvalidateVisual();
    }

    internal void Reset()
    {
        lastUpdate = 0;
        if (Level == 0) return;
        Level = 0;
        InvalidateVisual();
    }

    // Follows the peak in decibels: a quick attack and a slower release give the light its breath.
    internal static double Next(double level, float peak, double elapsed)
    {
        double target = peak > 0 ? Math.Clamp((20 * Math.Log10(peak) - Floor) / (Ceiling - Floor), 0, 1) : 0;
        double time = target > level ? Attack : Release;
        return level + (target - level) * (1 - Math.Exp(-elapsed / time));
    }

    // How strongly the dot is lit. Quiet sound still shows a faint green.
    internal static double Brightness(double level) => Math.Pow(Math.Clamp(level, 0, 1), .7);

    // The halo fades in over the upper part of the light's range.
    internal static double Glow(double level)
    {
        double x = Math.Clamp((level - .55) / .45, 0, 1);
        return x * x * (3 - 2 * x);
    }

    protected override void OnRender(DrawingContext context)
    {
        var center = new Point(ActualWidth / 2, ActualHeight / 2);
        double glow = Glow(Level);
        double radius = Math.Min(ActualWidth, ActualHeight) / 2 * (1 + .15 * glow);
        if (glow > 0)
        {
            double reach = Reach * (.55 + .45 * glow);
            context.PushOpacity(glow);
            context.DrawEllipse(halo, null, center, reach, reach);
            context.Pop();
        }
        context.DrawEllipse(Idle, null, center, radius, radius);
        context.PushOpacity(Brightness(Level));
        context.DrawEllipse(litBrush, null, center, radius, radius);
        context.Pop();
        if (glow > 0)
        {
            context.PushOpacity(glow * glow);
            context.DrawEllipse(core, null, center, radius, radius);
            context.Pop();
        }
    }

    private static Brush Frozen(Brush brush)
    {
        brush.Freeze();
        return brush;
    }
}
