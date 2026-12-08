using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace Separatit;

internal sealed class Typing(Action<int, int> play, Action<uint> send)
{
    private static readonly Dictionary<Key, int> White = new()
    {
        [Key.A] = 0, [Key.S] = 2, [Key.D] = 4, [Key.F] = 5, [Key.G] = 7, [Key.H] = 9,
        [Key.J] = 11, [Key.K] = 12, [Key.L] = 14, [Key.OemSemicolon] = 16
    };
    private static readonly Dictionary<Key, int> Black = new()
    {
        [Key.W] = 1, [Key.E] = 3, [Key.T] = 6, [Key.Y] = 8, [Key.U] = 10, [Key.O] = 13, [Key.P] = 15
    };
    private readonly Dictionary<Key, int> held = new();
    private static readonly Dictionary<Key, (int Note, string Sound)> Pads = new()
    {
        [Key.Q] = (45, "lowTom"), [Key.W] = (47, "midTom"), [Key.E] = (50, "highTom"),
        [Key.R] = (49, "crash"), [Key.T] = (51, "ride"), [Key.A] = (36, "kick"),
        [Key.S] = (38, "snare"), [Key.D] = (42, "closedHat"), [Key.F] = (46, "openHat"), [Key.G] = (39, "clap")
    };
    internal bool DrumKit { get; private set; } = true;
    private readonly HashSet<int> sustained = new();
    private readonly Dictionary<Key, Button> keys = new();
    private Window? panel;
    private TextBlock? status;
    private bool sustain;
    private int basis = 60, velocity = 96;
    private Key? bending;
    private static readonly Key[] Modulation = [Key.D3, Key.D4, Key.D5, Key.D6, Key.D7, Key.D8];

    internal bool KeyDown(Key key, bool repeated)
    {
        if (Keyboard.Modifiers.HasFlag(ModifierKeys.Control) || Keyboard.Modifiers.HasFlag(ModifierKeys.Alt)) return false;
        int note = -1;
        if (DrumKit)
        {
            if (Pads.TryGetValue(key, out var pad)) note = pad.Note;
            else if (key is not (Key.C or Key.V)) return false;
        }
        else if (White.TryGetValue(key, out int step) || Black.TryGetValue(key, out step)) note = basis + step;
        if (note >= 0)
        {
            if (!repeated && !held.ContainsKey(key))
            {
                held[key] = note;
                sustained.Remove(note);
                play(note, velocity);
                Highlight(key);
            }
            return true;
        }

        int modulation = Array.IndexOf(Modulation, key);
        if (modulation >= 0)
        {
            if (!repeated) send(0xB00100u | (uint)(modulation * 127 / 5));
            return true;
        }
        if (key is Key.D1 or Key.D2)
        {
            if (!repeated) { bending = key; send(key == Key.D1 ? 0xE00000u : 0xE07F7Fu); }
            return true;
        }
        if (key is not (Key.Z or Key.X or Key.C or Key.V or Key.Tab)) return false;
        if (!repeated)
        {
            if (key is Key.Z or Key.X) basis = Math.Clamp(basis + (key == Key.X ? 12 : -12), 0, 108);
            if (key is Key.C or Key.V) velocity = Math.Clamp(velocity + (key == Key.V ? 16 : -16), 16, 127);
            if (key == Key.Tab)
            {
                sustain = !sustain;
                if (!sustain) ReleaseSustain();
            }
            RefreshStatus();
        }
        return true;
    }

    internal bool KeyUp(Key key)
    {
        if (key == bending) { bending = null; send(0xE00040); return true; }
        if (!held.Remove(key, out int note)) return false;
        if (sustain) sustained.Add(note);
        else play(note, 0);
        Highlight(key);
        return true;
    }

    private void ReleaseSustain()
    {
        foreach (var note in sustained) play(note, 0);
        sustained.Clear();
    }

    internal void Release()
    {
        var pressed = held.Keys.ToArray();
        foreach (var note in held.Values) play(note, 0);
        held.Clear();
        foreach (var key in pressed) Highlight(key);
        ReleaseSustain();
        if (bending is not null) { bending = null; send(0xE00040); }
        send(0xB00100);
    }

    internal void SetDrumKit(bool on)
    {
        if (on == DrumKit) return;
        Release();
        sustain = false;
        DrumKit = on;
        if (panel?.Owner is MixerWindow owner) { Close(); Show(owner); }
    }

    internal void Show(MixerWindow owner)
    {
        if (panel is not null) { panel.Activate(); return; }
        panel = new Window
        {
            Owner = owner, Title = owner.Text("musicalTyping"), Width = 376, SizeToContent = SizeToContent.Height,
            WindowStartupLocation = WindowStartupLocation.CenterOwner, ResizeMode = ResizeMode.NoResize,
            Background = owner.BrushFor("Surface"), Foreground = owner.BrushFor("Ink"), ShowInTaskbar = false
        };
        var body = new StackPanel { Margin = new Thickness(16) };
        var surface = new Canvas { Width = 340, Height = 92 };
        if (DrumKit)
        {
            int index = 0;
            foreach (var (key, pad) in Pads)
            {
                var button = new Button { Content = key + "\n" + owner.Text("drum." + pad.Sound),
                    Width = 65, Height = 43, FontSize = 10, Focusable = false };
                AddKey(surface, button, key, index % 5 * 68, index / 5 * 47);
                index++;
            }
        }
        else
        {
            int position = 0;
            foreach (var key in White.Keys) PianoKey(surface, key, position++ * 34, false);
            int[] blackPositions = [1, 2, 4, 5, 6, 8, 9];
            position = 0;
            foreach (var key in Black.Keys) PianoKey(surface, key, blackPositions[position++] * 34 - 11.5, true);
        }
        body.Children.Add(surface);
        status = new TextBlock { Margin = new Thickness(0, 11, 0, 8), FontFamily = new FontFamily("Consolas"), HorizontalAlignment = HorizontalAlignment.Center };
        body.Children.Add(status);
        if (!DrumKit) body.Children.Add(new TextBlock
        {
            Text = owner.Text("typingControls"), FontSize = 11,
            Foreground = owner.BrushFor("Secondary"), HorizontalAlignment = HorizontalAlignment.Center
        });
        panel.Content = body;
        panel.PreviewKeyDown += (_, args) => args.Handled = KeyDown(args.Key, args.IsRepeat);
        panel.PreviewKeyUp += (_, args) => args.Handled = KeyUp(args.Key);
        panel.Deactivated += (_, _) => Release();
        panel.Closed += (_, _) => { Release(); panel = null; status = null; keys.Clear(); };
        RefreshStatus();
        panel.Show();
    }

    internal void Close() => panel?.Close();

    private void PianoKey(Canvas piano, Key key, double offset, bool black)
    {
        var button = new Button
        {
            Content = key == Key.OemSemicolon ? ";" : key.ToString(),
            Width = black ? 23 : 32, Height = black ? 53 : 92, FontFamily = new FontFamily("Consolas"),
            BorderThickness = new Thickness(0), VerticalContentAlignment = VerticalAlignment.Bottom,
            Padding = new Thickness(0, 0, 0, 8), Focusable = false
        };
        AddKey(piano, button, key, offset, 0);
    }

    private void AddKey(Canvas surface, Button button, Key key, double x, double y)
    {
        button.PreviewMouseLeftButtonDown += (_, _) => KeyDown(key, false);
        button.PreviewMouseLeftButtonUp += (_, _) => KeyUp(key);
        button.LostMouseCapture += (_, _) => KeyUp(key);
        keys[key] = button;
        Highlight(key);
        Canvas.SetLeft(button, x);
        Canvas.SetTop(button, y);
        surface.Children.Add(button);
    }

    private void Highlight(Key key)
    {
        if (!keys.TryGetValue(key, out var button)) return;
        bool active = held.ContainsKey(key);
        bool black = !DrumKit && Black.ContainsKey(key);
        button.Background = new SolidColorBrush(active ? Color.FromRgb(18, 207, 82)
            : black ? Color.FromRgb(38, 38, 38) : Color.FromRgb(235, 235, 235));
        button.Foreground = black && !active ? Brushes.White : Brushes.Black;
    }

    private void RefreshStatus()
    {
        if (status is not null && panel?.Owner is MixerWindow owner)
            status.Text = DrumKit ? "C/V · " + owner.Text("typingVelocity", velocity) :
                $"{owner.Text("typingOctave", basis / 12 - 1)}   {owner.Text("typingVelocity", velocity)}   {(sustain ? "■" : "□")} {owner.Text("typingSustain")}";
    }
}
