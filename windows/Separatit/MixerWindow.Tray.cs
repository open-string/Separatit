using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Controls.Primitives;
using System.Windows.Interop;
using Drawing = System.Drawing;
using Forms = System.Windows.Forms;

namespace Separatit;

public partial class MixerWindow
{
    private Window? trayPanel;
    private MixerTrack[]? trayTracks;
    private MixerTrack? trayMaster;
    private TextBlock? trayStatus;
    private System.Windows.Shapes.Ellipse? trayLight;
    private ToggleButton? traySwitch;
    private Button? openMixer, trayRecord;
    private Drawing.Icon? idleIcon, activeIcon, recordingIcon;
    private long dismissedTrayAt = -1000;

    private void ConfigureTray()
    {
        if (!showInTray)
        {
            trayPanel?.Hide();
            DisposeTray();
            if (IsLoaded && !IsVisible) RestoreWindow();
            return;
        }
        if (notification is null)
        {
            using var image = Application.GetResourceStream(new Uri("/Separatit;component/Assets/Separatit.ico", UriKind.Relative))!.Stream;
            using var original = new Drawing.Icon(image, 32, 32);
            idleIcon = (Drawing.Icon)original.Clone();
            activeIcon = RunningIcon(original, Drawing.Color.FromArgb(55, 211, 105));
            recordingIcon = RunningIcon(original, Drawing.Color.FromArgb(230, 64, 72));
            notification = new Forms.NotifyIcon { Icon = idleIcon, Text = "Separatit", Visible = true };
            notification.MouseClick += (_, args) =>
            {
                if (args.Button == Forms.MouseButtons.Left) Dispatcher.Invoke(ToggleTrayPanel);
            };
        }
        var menu = new Forms.ContextMenuStrip();
        menu.Items.Add(Text("openMixer"), null, (_, _) => Dispatcher.Invoke(RestoreWindow));
        var play = menu.Items.Add(Text("start"), null, (_, _) => Dispatcher.Invoke(() => ToggleSeparate(null, null)));
        menu.Opening += (_, _) => { play.Text = Text(separate ? "stop" : "start"); play.Enabled = !changing; };
        menu.Items.Add(new Forms.ToolStripSeparator());
        menu.Items.Add(Text("quit"), null, (_, _) => Dispatcher.Invoke(RequestQuit));
        var previous = notification.ContextMenuStrip;
        notification.ContextMenuStrip = menu;
        previous?.Dispose();
    }

    private static Drawing.Icon RunningIcon(Drawing.Icon original, Drawing.Color color)
    {
        using var bitmap = original.ToBitmap();
        using (var graphics = Drawing.Graphics.FromImage(bitmap))
        {
            graphics.SmoothingMode = Drawing.Drawing2D.SmoothingMode.AntiAlias;
            float size = bitmap.Width * .32f, y = bitmap.Height - size - 1;
            using var dot = new Drawing.SolidBrush(color);
            graphics.FillEllipse(Drawing.Brushes.Black, 0, y - 1, size + 2, size + 2);
            graphics.FillEllipse(dot, 1, y, size, size);
        }
        IntPtr handle = bitmap.GetHicon();
        try { using var icon = Drawing.Icon.FromHandle(handle); return (Drawing.Icon)icon.Clone(); }
        finally { DestroyIcon(handle); }
    }

    private void UpdateTray(string status, bool running)
    {
        if (notification is not null)
        {
            var icon = recording is not null ? recordingIcon : running ? activeIcon : idleIcon;
            if (notification.Icon != icon) notification.Icon = icon;
            string tip = "Separatit · " + (recording is not null ? Text("recordingStatus") : status);
            notification.Text = tip.Length <= 63 ? tip : tip[..62] + "…";
        }
        if (trayPanel is null) return;
        trayLight!.SetResourceReference(System.Windows.Shapes.Shape.FillProperty, running ? "Accent" : "Rail");
        trayStatus!.Text = recording is not null ? Text("recordingStatus") :
            status == Text("waiting") ? status : status + " · " + Text("systemAudio");
        trayStatus.ToolTip = trayStatus.Text;
        traySwitch!.ToolTip = Text(separate ? "stop" : "start");
        System.Windows.Automation.AutomationProperties.SetName(traySwitch, (string)traySwitch.ToolTip);
        traySwitch.IsEnabled = !changing;
        openMixer!.Content = Text("openMixer");
        trayRecord!.Visibility = recording is not null || pendingRecording is not null ? Visibility.Visible : Visibility.Collapsed;
        trayRecord.Content = RecordingAction;
        trayRecord.IsEnabled = !recordingBusy;
        trayTracks![4].Row.Visibility = jam ? Visibility.Visible : Visibility.Collapsed;
    }

    internal void ToggleTrayPanel()
    {
        if (OwnedWindows.Cast<Window>().Any(w => w.IsVisible && !IsEnabled)) { RestoreWindow(); return; }
        if (trayPanel?.IsVisible == true) { trayPanel.Hide(); return; }
        if (Environment.TickCount64 - dismissedTrayAt < Forms.SystemInformation.DoubleClickTime / 2) return;
        if (trayPanel is null) BuildTrayPanel();
        RefreshControls();
        var point = Forms.Cursor.Position;
        var area = Forms.Screen.FromPoint(point).WorkingArea;
        var panel = trayPanel!;
        panel.Opacity = 0;
        panel.Show();
        panel.UpdateLayout();
        var hwnd = new WindowInteropHelper(panel).Handle;
        if (GetWindowRect(hwnd, out var bounds))
        {
            int width = bounds.Right - bounds.Left, height = bounds.Bottom - bounds.Top;
            int x = Math.Clamp(point.X - width / 2, area.Left, Math.Max(area.Left, area.Right - width));
            int y = point.Y - height - 8 >= area.Top ? point.Y - height - 8 : point.Y + 8;
            y = Math.Clamp(y, area.Top, Math.Max(area.Top, area.Bottom - height));
            SetWindowPos(hwnd, IntPtr.Zero, x, y, 0, 0, 0x0015);
        }
        panel.Opacity = 1;
        panel.Activate();
        traySwitch!.Focus();
    }

    private void BuildTrayPanel()
    {
        // The Mac's menu bar panel: the same rows as the mixer, with the switch lined up over the mute buttons.
        var panel = new Window
        {
            Title = "Separatit", Width = 380, SizeToContent = SizeToContent.Height, ShowInTaskbar = false,
            WindowStyle = WindowStyle.None, ResizeMode = ResizeMode.NoResize, Topmost = true,
            FontFamily = FontFamily, FontSize = FontSize
        };
        Themed(panel, round: true);
        var body = new StackPanel { Margin = new Thickness(20, 16, 12, 10) };
        var header = new DockPanel();
        traySwitch = new ToggleButton { Style = (Style)FindResource("MixerSwitch"), Margin = new Thickness(12, 0, 6, 0) };
        traySwitch.Checked += SwitchChanged;
        traySwitch.Unchecked += SwitchChanged;
        DockPanel.SetDock(traySwitch, Dock.Right);
        header.Children.Add(traySwitch);
        var title = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
        title.Children.Add(new TextBlock { Text = "Separatit", FontSize = 15, FontWeight = FontWeights.SemiBold });
        var statusLine = new DockPanel { Margin = new Thickness(0, 3, 0, 0) };
        trayLight = new System.Windows.Shapes.Ellipse { Width = 7, Height = 7, Margin = new Thickness(0, 1, 6, 0), VerticalAlignment = VerticalAlignment.Center };
        statusLine.Children.Add(trayLight);
        trayStatus = new TextBlock { FontSize = 12, TextTrimming = TextTrimming.CharacterEllipsis };
        trayStatus.SetResourceReference(ForegroundProperty, "Secondary");
        statusLine.Children.Add(trayStatus);
        title.Children.Add(statusLine);
        header.Children.Add(title);
        body.Children.Add(header);
        var rows = new StackPanel { Margin = new Thickness(0, 10, 0, 6) };
        trayTracks = tracks.Select((_, index) => new MixerTrack(this, AudioMixer.Names[index], index, levels[index])).ToArray();
        foreach (var track in trayTracks) rows.Children.Add(track.Row);
        trayMaster = new MixerTrack(this, Text("masterVolume"), null, masterLevel);
        rows.Children.Add(trayMaster.Row);
        body.Children.Add(rows);
        trayRecord = new Button { Style = (Style)FindResource("TextButton"), HorizontalAlignment = HorizontalAlignment.Left,
            FontSize = 12, Height = 28 };
        trayRecord.Click += (_, _) =>
        {
            RestoreWindow();
            ToggleRecording(null, null);
        };
        body.Children.Add(trayRecord);
        openMixer = new Button { Style = (Style)FindResource("TextButton"), HorizontalAlignment = HorizontalAlignment.Left,
            FontSize = 12, Height = 28 };
        openMixer.Click += (_, _) => RestoreWindow();
        body.Children.Add(openMixer);
        panel.Content = body;
        panel.IsVisibleChanged += (_, _) => UpdateMeterTimer();
        panel.Deactivated += (_, _) =>
        {
            if (!panel.IsVisible) return;
            dismissedTrayAt = Environment.TickCount64;
            panel.Hide();
        };
        panel.PreviewKeyDown += (_, e) =>
        {
            if (e.Key == Key.Escape) { e.Handled = true; panel.Hide(); }
            else if (Keyboard.Modifiers == ModifierKeys.Control && e.Key is >= Key.D0 and <= Key.D5)
            {
                if (!e.IsRepeat)
                {
                    int key = e.Key - Key.D0;
                    if (key == 0) ResetMix();
                    else if (key < 5 || jam) tracks[key - 1].ToggleMute();
                }
                e.Handled = true;
            }
        };
        trayPanel = panel;
        UpdateLabels();
    }

    private void HideMixer()
    {
        typing.Release(); typing.Close(); pluginWindow?.Close();
        Hide();
    }

    internal void RestoreWindow()
    {
        trayPanel?.Hide();
        Show();
        WindowState = WindowState.Normal;
        if (IsEnabled) Activate();
        else OwnedWindows.Cast<Window>().LastOrDefault(w => w.IsVisible)?.Activate();
    }

    internal void RequestQuit() { quitting = true; Close(); }

    private void DisposeTray()
    {
        if (notification is null) return;
        notification.Visible = false;
        notification.ContextMenuStrip?.Dispose();
        notification.Dispose();
        notification = null;
        idleIcon?.Dispose(); activeIcon?.Dispose(); recordingIcon?.Dispose();
        idleIcon = activeIcon = recordingIcon = null;
    }

    [StructLayout(LayoutKind.Sequential)] private struct ScreenRect { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] private static extern bool GetWindowRect(IntPtr hwnd, out ScreenRect rect);
    [DllImport("user32.dll")] private static extern bool SetWindowPos(IntPtr hwnd, IntPtr after, int x, int y, int w, int h, uint flags);
    [DllImport("user32.dll")] private static extern bool DestroyIcon(IntPtr icon);
}
