using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Threading;
using Microsoft.Win32;
using NAudio.CoreAudioApi;
using NAudio.Midi;
using Forms = System.Windows.Forms;

namespace Separatit;

public partial class MixerWindow : Window
{
    private readonly AudioMixer audio = new();
    private readonly Labels labels = new();
    private Forms.NotifyIcon? notification;
    private bool showInTray = true;
    private readonly MixerTrack[] tracks;
    private readonly DispatcherTimer meters;
    private readonly Typing typing;
    private bool separate, jam, recording, changing, allowClose;
    private bool recordingMono;
    private Recording? pending;
    private uint source;
    private string? sourceTitle;
    private string? output, isolation, input;
    private bool sendToCable, installingCable;
    private int channel, midi = -1;
    private bool keyboard;
    private string appearance = "System";
    private VstInstrument? plugin;
    private Window? pluginWindow;
    private Instrument[]? instrumentList;
    private bool scanning;

    public MixerWindow()
    {
        InitializeComponent();
        tracks = AudioMixer.Names.Select((name, index) => new MixerTrack(this, name, index)).ToArray();
        foreach (var track in tracks) Tracks.Children.Add(track.Row);
        typing = new Typing(audio.Note, audio.Midi);
        audio.Failed += message => Dispatcher.InvokeAsync(async () => await ReportAudioFailure(message));
        meters = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(33) };
        meters.Tick += (_, _) =>
        {
            for (int i = 0; i < tracks.Length; i++) tracks[i].Meter.Update(audio.Peak(i));
        };
        meters.Start();
        LoadSettings();
        ApplyTheme();
        UpdateLabels();
        ConfigureTray();
        StateChanged += (_, _) => { if (showInTray && WindowState == WindowState.Minimized) Hide(); };
        RefreshControls();
        Loaded += async (_, _) => { if (isolation is not null || sendToCable) await EditRoute(() => { }); };
        PreviewKeyDown += Shortcut;
        PreviewKeyUp += (_, e) => { if (typing.KeyUp(e.Key)) e.Handled = true; };
        Application.Current.Deactivated += (_, _) => typing.Release();
        Closing += BeforeClose;
        Closed += (_, _) => { meters.Stop(); typing.Close(); pluginWindow?.Close(); audio.Dispose(); plugin?.Dispose(); DisposeTray(); };
    }

    internal string Text(string key, params object[] args) => labels.Get(key, args);

    internal Brush BrushFor(string key) => (Brush)FindResource(key);

    internal void UpdateTrack(int index, int value, bool muted) => audio.SetTrack(index, value, muted);

    private Route CurrentRoute()
    {
        return new Route(source, isolation, output,
            separate, recording, jam, input, channel, midi, keyboard, plugin, sendToCable);
    }

    private async Task ApplyRoute()
    {
        RefreshControls();
        await audio.Configure(CurrentRoute());
        RefreshControls();
    }

    private async Task EditRoute(Action change)
    {
        if (changing) return;
        changing = true;
        try { change(); await ApplyRoute(); }
        catch (Exception error) { await ReportAudioFailure(error.Message); }
        finally { changing = false; RefreshControls(); }
    }

    private async Task ReportAudioFailure(string error)
    {
        bool wasSeparating = separate;
        separate = false;
        if (wasSeparating && (isolation is not null || sendToCable))
        {
            try
            {
                await ApplyRoute();
                ShowNotice(error + " " + "Original audio is playing through the selected output.");
                return;
            }
            catch (Exception) { }
        }
        jam = false;
        if (recording)
        {
            recording = false;
            pending = audio.EndTake();
        }
        try { await audio.Configure(CurrentRoute()); } catch { }
        RefreshControls();
        ShowNotice(error);
    }

    private void ShowNotice(string? message)
    {
        Notice.Text = message ?? "";
        Notice.Visibility = string.IsNullOrEmpty(message) ? Visibility.Collapsed : Visibility.Visible;
    }

    private void RefreshControls()
    {
        SourceLight.Fill = BrushFor(separate ? "Active" : "Rail");
        SplitMark.Stroke = BrushFor(separate ? "Active" : "Surface");
        string label = Text(separate ? "stop" : "start");
        AutomationProperties.SetName(SeparateButton, label);
        SeparateButton.ToolTip = label + " (Ctrl+Enter)" + (separate ? $" · {audio.LatencyMilliseconds} ms" : "");
        RecordMark.Data = Geometry.Parse(recording ? "M 1,1 L 13,1 13,13 1,13 Z" : pending is not null
            ? "M 7,0 L 7,9 M 3,6 L 7,10 11,6 M 1,9 L 1,13 13,13 13,9" : "M 7,0 A 7,7 0 1 1 6.99,0 Z");
        RecordMark.Stroke = pending is null ? null : BrushFor("Ink");
        RecordMark.Fill = pending is null ? BrushFor("Record") : Brushes.Transparent;
        string recordLabel = Text(recording ? "stopRecording" : pending is not null ? "saveRecording" : "recordOutput");
        AutomationProperties.SetName(RecordButton, recordLabel);
        RecordButton.ToolTip = recordLabel + " (Ctrl+Shift+R)";
        JamButton.Background = BrushFor(jam ? "Ink" : "Circle");
        JamButton.Foreground = BrushFor(jam ? "Active" : "Secondary");
        tracks[4].Row.Visibility = jam ? Visibility.Visible : Visibility.Collapsed;
        JamControls.Visibility = jam ? Visibility.Visible : Visibility.Collapsed;
        KeyboardButton.Visibility = jam && keyboard ? Visibility.Visible : Visibility.Collapsed;
        bool showsInstrument = jam && (keyboard || midi >= 0);
        InstrumentButton.Visibility = showsInstrument ? Visibility.Visible : Visibility.Collapsed;
        InstrumentButton.Content = "♪ " + (plugin?.Instrument.Display ?? Text("builtInPiano")) + "  ˅";
        PluginButton.Visibility = showsInstrument && plugin is not null ? Visibility.Visible : Visibility.Collapsed;
    }

    private async void ToggleSeparate(object? sender, RoutedEventArgs? e)
    {
        if (!separate && isolation is null && !sendToCable) await PickIsolation();
        if (!separate && !(isolation is null ? sendToCable : HasIndependentOutput(output, isolation))) return;
        ShowNotice(null);
        await EditRoute(() => separate = !separate);
    }

    private bool HasIndependentOutput(string? id, string isolated)
    {
        try
        {
            using var enumerator = new MMDeviceEnumerator();
            using var selected = id is null ? enumerator.GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia) : enumerator.GetDevice(id);
            if (selected.ID == isolated || VBCable.IsSameCable(enumerator, selected, isolated))
            {
                ShowNotice(Text("chooseIndependentMonitor"));
                return false;
            }
        }
        catch (Exception error) { ShowNotice(error.Message); return false; }
        return true;
    }

    private async void ToggleRecording(object? sender, RoutedEventArgs? args)
    {
        if (changing) return;
        if (pending is not null) { SaveTake(); return; }
        if (!recording)
        {
            ShowNotice(null);
            await EditRoute(() =>
            {
                recordingMono = sendToCable || IsMonoOutput(output);
                audio.BeginTake(recordingMono);
                recording = true;
            });
        }
        else
        {
            pending = audio.EndTake();
            await EditRoute(() => recording = false);
            SaveTake();
        }
    }

    private bool SaveTake()
    {
        if (pending is null) return true;
        if (!pending.HasFrames)
        {
            pending.Discard();
            pending = null;
            RefreshControls();
            return true;
        }
        var save = new SaveFileDialog
        {
            Title = Text("saveRecording"),
            InitialDirectory = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory),
            FileName = pending.FileName,
            DefaultExt = ".wav",
            Filter = "WAV audio (*.wav)|*.wav"
        };
        if (save.ShowDialog(this) != true) { ShowNotice(Text("unsavedRecording")); return false; }
        string staging = Path.Combine(Path.GetDirectoryName(save.FileName)!, $".Separatit-{Guid.NewGuid():N}.wav");
        try
        {
            File.Copy(pending.Path, staging);
            File.Move(staging, save.FileName, true);
            pending.Discard();
            pending = null;
            ShowNotice(null);
            RefreshControls();
            return true;
        }
        catch (IOException error) { ShowNotice(error.Message); return false; }
        catch (UnauthorizedAccessException error) { ShowNotice(error.Message); return false; }
        finally
        {
            try { File.Delete(staging); }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }
    }

    private async void ToggleJam(object? sender, RoutedEventArgs? e)
    {
        if (!jam && input is null && midi < 0 && MidiIn.NumberOfDevices == 0)
        {
            await PickKeyboard();
            return;
        }
        await EditRoute(() => { jam = !jam; if (!jam) { typing.Release(); typing.Close(); pluginWindow?.Close(); } });
    }

    private async Task PickKeyboard()
    {
        await EditRoute(() =>
        {
            jam = keyboard = true;
            input = null; midi = -1;
            InputButton.Content = Text("computerKeyboard") + "  ˅";
        });
        if (jam) typing.Show(this);
    }

    private async void ShowKeyboard(object sender, RoutedEventArgs e) => await PickKeyboard();

    private void ShowSource(object sender, RoutedEventArgs e)
    {
        var menu = Menu((Button)sender);
        var entries = new Dictionary<uint, string>();
        foreach (var process in Process.GetProcesses())
        {
            using (process)
            {
                try
                {
                    if (process.Id == Environment.ProcessId || process.MainWindowHandle == IntPtr.Zero) continue;
                    entries[(uint)process.Id] = process.ProcessName;
                }
                catch (InvalidOperationException) { }
                catch (Win32Exception) { }
            }
        }
        Add(menu, Text("systemAudio"), () => SetSource(0, Text("systemAudio")), source == 0);
        menu.Items.Add(new Separator());
        foreach (var item in entries.OrderBy(item => item.Value))
            Add(menu, item.Value, () => SetSource(item.Key, item.Value), source == item.Key);
        menu.IsOpen = true;
    }

    private async Task SetSource(uint id, string title)
    {
        await EditRoute(() => { source = id; sourceTitle = id == 0 ? null : title; SourceButton.Content = title + "  ˅"; });
    }

    private void ShowOutput(object sender, RoutedEventArgs e)
    {
        var menu = Menu((Button)sender);
        var endpoints = Endpoints(DataFlow.Render);
        var cable = PrimaryCable(endpoints);
        Add(menu, Text("defaultOutput"), () => SetOutput(null, Text("defaultOutput")), output is null);
        menu.Items.Add(new Separator());
        if (cable is null)
            Add(menu, Text("installCable"), InstallCable);
        else
            Add(menu, Text("cableOutput"), () => SetOutput(cable.Id, "VB-CABLE", true), output == cable.Id);
        foreach (var endpoint in endpoints.Where(item => item != cable))
            Add(menu, endpoint.Name, () => SetOutput(endpoint.Id, endpoint.Name, endpoint.IsCable), output == endpoint.Id);
        menu.Items.Add(new Separator());
        Add(menu, Text("audioRouting"), PickIsolation);
        if (cable is not null) Add(menu, Text("soundSettings"), () => OpenLink("ms-settings:sound"));
        Add(menu, Text("cableSupport"), () => OpenLink(VBCable.Website));
        menu.IsOpen = true;
    }

    private async Task InstallCable()
    {
        if (installingCable) return;
        installingCable = true;
        ShowNotice(Text("cableOpening"));
        try
        {
            await VBCable.LaunchInstaller();
            ShowNotice(Text("cableRestart"));
        }
        catch (Win32Exception error) when (error.NativeErrorCode == 1223) { ShowNotice(null); }
        catch (Exception error) { ShowNotice(Text("cableInstallError", error.Message)); }
        finally { installingCable = false; }
    }

    private Task OpenLink(string address)
    {
        try { Process.Start(new ProcessStartInfo(address) { UseShellExecute = true })?.Dispose(); }
        catch (Win32Exception error) { ShowNotice(error.Message); }
        return Task.CompletedTask;
    }

    private async Task SetOutput(string? id, string name, bool send = false)
    {
        if (changing) return;
        if (send && id is not null)
        {
            try
            {
                using var devices = new MMDeviceEnumerator();
                if (VBCable.SendConflicts(devices, id, isolation)) { ShowNotice(Text("cableConflict")); return; }
            }
            catch (System.Runtime.InteropServices.COMException error) { ShowNotice(error.Message); return; }
        }
        else if (isolation is not null && !HasIndependentOutput(id, isolation)) return;

        bool endedTake = recording && (send || IsMonoOutput(id)) != recordingMono;
        ShowNotice(send ? Text("cableReceiver") : null);
        await EditRoute(() =>
        {
            if (endedTake) { pending = audio.EndTake(); recording = false; }
            output = id;
            sendToCable = send;
            if (!send && isolation is null) separate = false;
            OutputButton.Content = name + "  ˅";
        });
        SaveSettings();
        if (endedTake) SaveTake();
    }

    private static bool IsMonoOutput(string? id)
    {
        try
        {
            using var devices = new MMDeviceEnumerator();
            using var endpoint = id is null ? devices.GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia) : devices.GetDevice(id);
            return endpoint.AudioClient.MixFormat.Channels == 1;
        }
        catch (System.Runtime.InteropServices.COMException) { return false; }
    }

    private void ShowInput(object sender, RoutedEventArgs e)
    {
        var menu = Menu((Button)sender);
        Add(menu, Text("noInput"), () => SetInput(null, 0, -1, Text("chooseInput")));
        menu.Items.Add(new Separator());
        foreach (var item in Endpoints(DataFlow.Capture))
        {
            if (item.Channels <= 1)
                Add(menu, item.Name, () => SetInput(item.Id, 0, -1, item.Name), input == item.Id);
            else
            {
                var channels = new MenuItem { Header = item.Name };
                for (int index = 0; index < item.Channels; index++)
                {
                    int number = index;
                    Add(channels, Text("channel", index + 1), () => SetInput(item.Id, number, -1, $"{item.Name} · {number + 1}"),
                        input == item.Id && channel == number);
                }
                menu.Items.Add(channels);
            }
        }
        menu.Items.Add(new Separator());
        Add(menu, Text("computerKeyboard"), PickKeyboard, keyboard);
        for (var i = 0; i < MidiIn.NumberOfDevices; i++)
        {
            int number = i;
            string name = MidiIn.DeviceInfo(i).ProductName;
            Add(menu, name, () => SetInput(null, 0, number, name), midi == number);
        }
        menu.IsOpen = true;
    }

    private async Task SetInput(string? endpoint, int selectedChannel, int midiDevice, string name)
    {
        await EditRoute(() =>
        {
            typing.Release(); typing.Close(); pluginWindow?.Close();
            input = endpoint; channel = selectedChannel; midi = midiDevice; keyboard = false;
            InputButton.Content = name + "  ˅";
        });
    }

    private async void ShowInstruments(object sender, RoutedEventArgs e)
    {
        await ScanInstruments(false);
        var menu = Menu((Button)sender);
        Add(menu, Text("builtInPiano"), () => SelectInstrument(null), plugin is null);
        foreach (var instrument in instrumentList ?? [])
            Add(menu, instrument.Display, () => SelectInstrument(instrument), instrument == plugin?.Instrument);
        menu.Items.Add(new Separator());
        Add(menu, "Add plug-in…", AddInstrument);
        Add(menu, Text("scanPlugins"), () => ScanInstruments(true));
        menu.IsOpen = true;
    }

    private async Task ScanInstruments(bool force)
    {
        if (scanning || (instrumentList is not null && !force)) return;
        scanning = true;
        InstrumentButton.IsEnabled = false;
        ShowNotice(Text("scanningPlugins"));
        try
        {
            var results = new List<Instrument>();
            foreach (string path in await Task.Run(() => InstrumentScan.Paths().Distinct().ToArray()))
                results.AddRange(await InstrumentScan.Probe(path));
            instrumentList = results.Distinct().OrderBy(instrument => instrument.Name).ToArray();
            ShowNotice(null);
        }
        catch (Exception error) { ShowNotice(error.Message); }
        finally { scanning = false; InstrumentButton.IsEnabled = true; }
    }

    private async Task AddInstrument()
    {
        var dialog = new OpenFileDialog { Title = "Add an instrument", Filter = "VST instruments (*.vst3;*.dll)|*.vst3;*.dll" };
        if (dialog.ShowDialog(this) != true) return;
        var found = await InstrumentScan.Probe(dialog.FileName);
        if (found.Length == 0) { ShowNotice("No compatible instrument was found."); return; }
        instrumentList = (instrumentList ?? []).Concat(found).Distinct().OrderBy(item => item.Name).ToArray();
        await SelectInstrument(found[0]);
    }

    private async Task SelectInstrument(Instrument? instrument)
    {
        if (changing || plugin?.Instrument == instrument) return;
        var old = plugin;
        VstInstrument? next = null;
        try { if (instrument is not null) next = new VstInstrument(instrument); }
        catch (Exception error) { ShowNotice(error.Message); return; }
        pluginWindow?.Close();
        typing.Release();
        await EditRoute(() => plugin = next);
        old?.Dispose();
    }

    private void ShowPlugin(object sender, RoutedEventArgs e)
    {
        if (plugin is null) return;
        if (pluginWindow is not null) { pluginWindow.Activate(); return; }
        var instrument = plugin;
        var window = new Window
        {
            Owner = this, Title = instrument.Instrument.Name, Width = 640, Height = 440,
            ResizeMode = ResizeMode.NoResize, WindowStartupLocation = WindowStartupLocation.CenterOwner
        };
        pluginWindow = window;
        window.Loaded += (_, _) =>
        {
            var parent = new WindowInteropHelper(window).Handle;
            if (instrument.AttachEditor(parent)) return;
            ShowNotice(Text("pluginNoEditor"));
            window.Close();
        };
        window.Closing += (_, _) => instrument.RemoveEditor();
        window.Closed += (_, _) => pluginWindow = null;
        window.Show();
    }

    private void ResetMix(object? sender, RoutedEventArgs? e)
    {
        foreach (var track in tracks) track.Reset();
    }

    private void ShowSettings(object? sender, RoutedEventArgs? e) =>
        new SettingsDialog(this, appearance, labels.Code, showInTray).ShowDialog();

    internal void SetAppearance(string value)
    {
        appearance = value;
        ApplyTheme();
        RefreshControls();
        SaveSettings();
    }

    internal void SetLanguage(string value)
    {
        labels.Code = value;
        UpdateLabels();
        ConfigureTray();
        RefreshControls();
        SaveSettings();
    }

    internal void SetTray(bool enabled)
    {
        showInTray = enabled;
        ConfigureTray();
        SaveSettings();
    }

    private void UpdateLabels()
    {
        SourceLabel.Text = Text("source");
        SourceButton.Content = (sourceTitle ?? Text("systemAudio")) + "  ˅";
        AutomationProperties.SetName(SourceButton, Text("source"));
        if (output is null) OutputButton.Content = Text("defaultOutput") + "  ˅";
        AutomationProperties.SetName(OutputButton, Text("chooseOutput"));
        if (keyboard || (input is null && midi < 0))
            InputButton.Content = Text(keyboard ? "computerKeyboard" : "chooseInput") + "  ˅";
        JamButton.Content = Text("practice");
        ResetButton.ToolTip = Text("reset") + " (Ctrl+0)";
        AutomationProperties.SetName(ResetButton, Text("reset"));
        AutomationProperties.SetName(SettingsButton, Text("settings"));
        SettingsButton.ToolTip = Text("settings") + " (Ctrl+,)";
        PluginButton.ToolTip = Text("editPlugin");
        KeyboardButton.ToolTip = Text("musicalTyping") + " (Ctrl+K)";
        string[] keys = ["vocals", "bass", "drums", "other", "jamTrack"];
        for (int i = 0; i < tracks.Length; i++) tracks[i].Translate(Text(keys[i]));
    }

    private void ConfigureTray()
    {
        DisposeTray();
        if (!showInTray) { if (IsLoaded && !IsVisible) RestoreWindow(); return; }
        notification = new Forms.NotifyIcon { Icon = System.Drawing.Icon.ExtractAssociatedIcon(Environment.ProcessPath!), Text = "Separatit", Visible = true };
        var menu = new Forms.ContextMenuStrip();
        menu.Items.Add(Text("openMixer"), null, (_, _) => Dispatcher.Invoke(RestoreWindow));
        var play = menu.Items.Add(Text(separate ? "stop" : "start"), null, (_, _) => Dispatcher.Invoke(() => ToggleSeparate(null, null)));
        menu.Opening += (_, _) => play.Text = Text(separate ? "stop" : "start");
        menu.Items.Add(new Forms.ToolStripSeparator());
        menu.Items.Add(Text("quit"), null, (_, _) => Dispatcher.Invoke(Close));
        notification.ContextMenuStrip = menu;
        notification.MouseClick += (_, args) => { if (args.Button == Forms.MouseButtons.Left) Dispatcher.Invoke(RestoreWindow); };
    }

    private void RestoreWindow()
    {
        Show();
        WindowState = WindowState.Normal;
        Activate();
    }

    private void DisposeTray()
    {
        if (notification is null) return;
        notification.Visible = false;
        notification.ContextMenuStrip?.Dispose();
        notification.Icon?.Dispose();
        notification.Dispose();
        notification = null;
    }

    internal async Task PickIsolation()
    {
        if (changing) return;
        var endpoints = Endpoints(DataFlow.Render);
        var choice = new ComboBox { Margin = new Thickness(0, 12, 0, 10), ItemsSource = endpoints, DisplayMemberPath = "Name" };
        choice.SelectedItem = endpoints.FirstOrDefault(item => item.Id == isolation) ?? PrimaryCable(endpoints);
        var dialog = new Window
        {
            Title = Text("audioRouting").TrimEnd('…'),
            Owner = this,
            Width = 410,
            SizeToContent = SizeToContent.Height,
            ResizeMode = ResizeMode.NoResize,
            WindowStartupLocation = WindowStartupLocation.CenterOwner
        };
        var panel = new StackPanel { Margin = new Thickness(20) };
        panel.Children.Add(new TextBlock
        {
            Text = Text(source == 0 ? "routeSystemToCable" : "routeAppToCable", sourceTitle ?? ""),
            TextWrapping = TextWrapping.Wrap
        });
        panel.Children.Add(choice);
        if (PrimaryCable(endpoints) is null)
        {
            var install = new Button { Content = Text("installCable"), Padding = new Thickness(8, 4, 8, 4), Margin = new Thickness(0, 0, 0, 8), HorizontalAlignment = HorizontalAlignment.Left };
            install.Click += async (_, _) => { dialog.Close(); await InstallCable(); };
            panel.Children.Add(install);
        }
        var link = new Button { Content = Text("soundSettings"), Padding = new Thickness(8, 4, 8, 4), Margin = new Thickness(0, 0, 0, 8), HorizontalAlignment = HorizontalAlignment.Left };
        link.Click += async (_, _) => await OpenLink(source == 0 ? "ms-settings:sound" : "ms-settings:apps-volume");
        panel.Children.Add(link);
        var save = new Button { Content = "Use endpoint", IsDefault = true, Padding = new Thickness(10, 5, 10, 5), HorizontalAlignment = HorizontalAlignment.Right };
        save.Click += (_, _) => { if (choice.SelectedItem is Endpoint) dialog.DialogResult = true; };
        var disable = new Button { Content = "Turn off isolation", Padding = new Thickness(10, 5, 10, 5), Margin = new Thickness(0, 0, 8, 0) };
        bool disabled = false;
        disable.Click += (_, _) => { disabled = true; dialog.DialogResult = true; };
        var buttons = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right };
        buttons.Children.Add(disable);
        buttons.Children.Add(save);
        panel.Children.Add(buttons);
        dialog.Content = panel;
        if (dialog.ShowDialog() != true) return;
        if (disabled)
        {
            await EditRoute(() => { isolation = null; if (!sendToCable) separate = false; });
            SaveSettings();
        }
        else if (choice.SelectedItem is Endpoint endpoint)
        {
            if (sendToCable && endpoint.IsCable) { ShowNotice(Text("cableConflict")); return; }
            if (!HasIndependentOutput(output, endpoint.Id)) return;
            await EditRoute(() => isolation = endpoint.Id);
            SaveSettings();
        }
    }

    private ContextMenu Menu(Button button)
    {
        var menu = new ContextMenu { PlacementTarget = button, Placement = System.Windows.Controls.Primitives.PlacementMode.Bottom };
        button.ContextMenu = menu;
        return menu;
    }

    private static void Add(ItemsControl parent, string label, Func<Task> action, bool selected = false)
    {
        var item = new MenuItem { Header = label, IsCheckable = selected, IsChecked = selected };
        item.Click += async (_, _) => await action();
        parent.Items.Add(item);
    }

    private record Endpoint(string Id, string Name, int Channels, bool IsCable);

    private static Endpoint? PrimaryCable(IEnumerable<Endpoint> endpoints) =>
        endpoints.Where(item => item.IsCable).OrderBy(item => item.Channels).FirstOrDefault();

    private static Endpoint[] Endpoints(DataFlow direction)
    {
        using var enumerator = new MMDeviceEnumerator();
        var result = new List<Endpoint>();
        foreach (var device in enumerator.EnumerateAudioEndPoints(direction, DeviceState.Active))
        {
            using (device)
            {
                try
                {
                    result.Add(new Endpoint(device.ID, device.FriendlyName, device.AudioClient.MixFormat.Channels,
                        direction == DataFlow.Render && VBCable.IsBasicAdapter(device)));
                }
                catch (System.Runtime.InteropServices.COMException) { }
            }
        }
        return result.ToArray();
    }

    private void Shortcut(object sender, KeyEventArgs e)
    {
        if (Keyboard.Modifiers == ModifierKeys.Control)
        {
            if (e.Key == Key.Enter) { ToggleSeparate(null, null); e.Handled = true; }
            else if (e.Key == Key.OemComma) { ShowSettings(null, null); e.Handled = true; }
            else if (e.Key == Key.D0) { ResetMix(null, null); e.Handled = true; }
            else if (e.Key == Key.K) { _ = PickKeyboard(); e.Handled = true; }
            else if ((int)e.Key >= (int)Key.D1 && (int)e.Key <= (int)Key.D5)
            {
                var index = (int)e.Key - (int)Key.D1;
                if (index < 4 || jam) tracks[index].ToggleMute();
                e.Handled = true;
            }
        }
        else if (Keyboard.Modifiers == (ModifierKeys.Control | ModifierKeys.Shift) && e.Key == Key.R)
        {
            ToggleRecording(null, null); e.Handled = true;
        }
        else if (jam && keyboard && typing.KeyDown(e.Key, e.IsRepeat)) e.Handled = true;
    }

    private async void BeforeClose(object? sender, CancelEventArgs e)
    {
        if (allowClose) return;
        if (changing || recording || pending is not null)
        {
            e.Cancel = true;
            if (changing) return;
            if (recording)
            {
                pending = audio.EndTake();
                await EditRoute(() => recording = false);
            }
            if (pending is not null)
            {
                var result = MessageBox.Show(this, Text("discardRecordingQuestion"), Text("saveRecording"),
                    MessageBoxButton.YesNoCancel, MessageBoxImage.Question, MessageBoxResult.Cancel);
                if (result == MessageBoxResult.Cancel) return;
                if (result == MessageBoxResult.Yes)
                {
                    pending.Discard();
                    pending = null;
                }
                else if (!SaveTake()) return;
            }
            allowClose = true;
            _ = Dispatcher.InvokeAsync(Close);
        }
    }

    private void ApplyTheme()
    {
        bool dark = appearance == "Dark" || (appearance == "System" &&
            Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "AppsUseLightTheme", 1) is 0);
        var colors = dark
            ? new[] { "#202020", "#F5F5F5", "#A3A3A3", "#505050", "#343434", "#47CC73", "#FF5A4F", "#333333", "#2AFFFFFF" }
            : new[] { "#FFFFFF", "#252525", "#6B6B6B", "#D8D8D8", "#ECECEC", "#12C854", "#D92D20", "#EEEEEE", "#14000000" };
        string[] keys = ["Surface", "Ink", "Secondary", "Rail", "MeterIdle", "Active", "Record", "Circle", "Hover"];
        for (int i = 0; i < keys.Length; i++)
            Resources[keys[i]] = new SolidColorBrush((Color)ColorConverter.ConvertFromString(colors[i])!);
        foreach (var track in tracks) track.ApplyTheme();
    }

    private static string SettingsFile => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Separatit", "settings.json");
    // Releases up to 0.1.5 used the "Seperatit" spelling for the settings folder.
    private static string LegacySettingsFile => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Seperatit", "settings.json");
    private record Preferences(string Appearance, string? Output, string? Isolation, string? Language, bool? Tray);

    internal static string? SavedLanguage()
    {
        try
        {
            string file = File.Exists(SettingsFile) ? SettingsFile : LegacySettingsFile;
            return File.Exists(file) ? System.Text.Json.JsonSerializer.Deserialize<Preferences>(File.ReadAllText(file))?.Language : null;
        }
        catch (IOException) { return null; }
        catch (System.Text.Json.JsonException) { return null; }
    }

    private void LoadSettings()
    {
        try
        {
            string file = File.Exists(SettingsFile) ? SettingsFile : LegacySettingsFile;
            if (!File.Exists(file)) return;
            var data = System.Text.Json.JsonSerializer.Deserialize<Preferences>(File.ReadAllText(file));
            if (data is null) return;
            appearance = data.Appearance;
            labels.Code = data.Language ?? "en";
            showInTray = data.Tray ?? true;
            isolation = data.Isolation;
            if (Endpoints(DataFlow.Render).FirstOrDefault(item => item.Id == data.Output) is { } endpoint)
            {
                output = endpoint.Id;
                sendToCable = endpoint.IsCable;
                OutputButton.Content = (sendToCable ? "VB-CABLE" : endpoint.Name) + "  ˅";
            }
        }
        catch (IOException) { }
        catch (System.Text.Json.JsonException) { }
    }

    private void SaveSettings()
    {
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(SettingsFile)!);
            File.WriteAllText(SettingsFile, System.Text.Json.JsonSerializer.Serialize(new Preferences(appearance, output, isolation, labels.Code, showInTray)));
        }
        catch (IOException error) { ShowNotice(error.Message); }
        catch (UnauthorizedAccessException error) { ShowNotice(error.Message); }
    }
}
