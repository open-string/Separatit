using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Controls.Primitives;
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
    private readonly AudioMixer audio;
    private readonly PlayerRouting playerRouting;
    private readonly TrackLevel masterLevel = new();
    private readonly MixerTrack masterTrack;
    private readonly DispatcherTimer saveMaster = new() { Interval = TimeSpan.FromMilliseconds(400) };
    private readonly DispatcherTimer recoverPlayers = new() { Interval = TimeSpan.FromSeconds(4) };
    private bool recovering;
    private readonly Labels labels = new();
    private Forms.NotifyIcon? notification;
    private bool showInTray = true;
    internal EngineMode Engine { get; private set; }
    private readonly TrackLevel[] levels = AudioMixer.Names.Select(_ => new TrackLevel()).ToArray();
    private readonly MixerTrack[] tracks;
    private bool quitting;
    private string? displayedStatus;
    private bool syncingSwitch;
    private KeyValuePair<uint, string>[] sourceApps = [];
    private bool finishedTour;
    private string? outputTitle;
    private readonly DispatcherTimer meters;
    private readonly Typing typing;
    private bool separate, jam, changing;
    private uint source;
    private string? sourceTitle;
    private string? output, isolation, input;
    private string? playerCable, dryPlayerCable;
    private bool sendToCable, installingCable;
    private int channel, midi = -1;
    private bool keyboard;
    private string appearance = "System";
    private VstInstrument? plugin;
    private Window? pluginWindow;
    private Instrument[]? instrumentList;
    private readonly HashSet<Instrument> addedInstruments = new();
    private bool scanning;
    private bool manualScan;

    private readonly string settingsFile;

    public MixerWindow() : this(DefaultSettingsFile) { }

    internal MixerWindow(string settingsFile)
    {
        this.settingsFile = settingsFile;
        playerRouting = new PlayerRouting(Path.ChangeExtension(settingsFile, "player-routes.json"));
        audio = new AudioMixer(playerRouting);
        InitializeComponent();
        masterTrack = new MixerTrack(this, Text("masterVolume"), null, masterLevel);
        MasterRow.Child = masterTrack.Row;
        tracks = AudioMixer.Names.Select((name, index) => new MixerTrack(this, name, index, levels[index])).ToArray();
        for (int i = 0; i < levels.Length; i++)
        {
            int index = i;
            var level = levels[i];
            bool muted = level.Muted;
            level.Changed += () =>
            {
                audio.SetTrack(index, level.Volume, level.Muted);
                if (level.Muted != muted)
                {
                    muted = level.Muted;
                    if (index == 0 || index == 2) TourAction(tracks[index].MuteButton);
                }
            };
        }
        foreach (var track in tracks) Tracks.Children.Add(track.Row);
        typing = new Typing(audio.Note, audio.Midi);
        audio.Failed += (route, error) => Dispatcher.InvokeAsync(async () =>
        {
            if (route == CurrentRoute()) await ReportAudioFailure(error);
        });
        audio.RecordingInterrupted += take => Dispatcher.InvokeAsync(async () =>
            await FinishRecording(take, interrupted: true, save: false));
        meters = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(33) };
        meters.Tick += (_, _) =>
        {
            UpdateStatus();
            UpdateRecordingTime();
            for (int i = 0; i < tracks.Length; i++)
            {
                float peak = audio.Peak(i);
                if (IsVisible) tracks[i].Meter.Update(peak);
                if (trayPanel?.IsVisible == true) trayTracks![i].Meter.Update(peak);
            }
        };
        labels.Code = Labels.SystemLanguage();
        LoadSettings();
        audio.SetMaster(masterLevel.Volume, masterLevel.Muted);
        masterLevel.Changed += () =>
        {
            audio.SetMaster(masterLevel.Volume, masterLevel.Muted);
            saveMaster.Stop();
            saveMaster.Start();
        };
        saveMaster.Tick += (_, _) => { saveMaster.Stop(); SaveSettings(); };
        recoverPlayers.Tick += async (_, _) => await RecoverPlayers();
        ApplyTheme();
        UpdateLabels();
        ConfigureTray();
        StateChanged += (_, _) => { if (showInTray && WindowState == WindowState.Minimized) HideMixer(); };
        IsVisibleChanged += (_, _) => UpdateMeterTimer();
        RefreshControls();
        Loaded += async (_, _) =>
        {
            if (!finishedTour) ShowTour();
            _ = audio.Preload(Engine);
            WatchAudioDevices();
            recoverPlayers.Start();
            await RecoverPlayers();
            if (isolation is not null || sendToCable) await EditRoute(() => { });
        };
        PreviewKeyDown += Shortcut;
        PreviewKeyUp += (_, e) => { if (typing.KeyUp(e.Key)) e.Handled = true; };
        Application.Current.Deactivated += (_, _) => typing.Release();
        Application.Current.SessionEnding += EndingSession;
        SystemEvents.UserPreferenceChanged += SystemPreferenceChanged;
        Closing += BeforeClose;
        Closed += (_, _) =>
        {
            quitting = true;
            Application.Current.SessionEnding -= EndingSession;
            SystemEvents.UserPreferenceChanged -= SystemPreferenceChanged;
            StopWatchingDevices();
            recoverPlayers.Stop();
            if (saveMaster.IsEnabled) { saveMaster.Stop(); SaveSettings(); }
            meters.Stop();
            typing.Close(); pluginWindow?.Close(); trayPanel?.Close();
            audio.Dispose(); plugin?.Dispose(); DisposeTray();
            if (pendingRecording is { } take) RecordingTake.TryDelete(take.Path);
        };
    }

    internal string Text(string key, params object[] args) => labels.Get(key, args);

    internal Brush BrushFor(string key) => (Brush)FindResource(key);

    private void EndingSession(object? sender, SessionEndingCancelEventArgs args) => quitting = true;

    private async Task RecoverPlayers()
    {
        if (quitting || changing || recovering || separate || !playerRouting.Pending) return;
        recovering = true;
        try { await Task.Run(playerRouting.Recover); }
        catch (Exception error) { if (!quitting) ShowNotice(Text("playerRestoreFailed") + " " + error.Message); }
        finally { recovering = false; }
    }

    private void SystemPreferenceChanged(object sender, UserPreferenceChangedEventArgs args) =>
        Dispatcher.InvokeAsync(() => { if (!quitting && appearance == "System") { ApplyTheme(); RefreshControls(); } });

    private void UpdateMeterTimer()
    {
        bool visible = IsVisible || trayPanel?.IsVisible == true;
        meters.IsEnabled = visible && (audio.SeparationRunning || jam || recording is not null);
        if (!meters.IsEnabled && visible)
            foreach (var track in tracks.Concat(trayTracks ?? [])) track.Meter.Update(0);
    }

    private Route CurrentRoute()
    {
        bool player = source != 0 && !sendToCable;
        string? capture = player ? (separate ? playerCable : dryPlayerCable) : isolation;
        return new Route(source, capture, headphoneOutput ?? output,
            separate, jam, input, channel, midi, keyboard, plugin, sendToCable, typing.DrumKit, Engine, player && separate);
    }

    private async Task ApplyRoute()
    {
        RefreshControls();
        if (source != 0 && separate && !sendToCable)
        {
            var endpoints = Endpoints(DataFlow.Render);
            // Prefer the basic cable already used for isolation, including an older setup.
            var cable = endpoints.FirstOrDefault(e => e.IsCable && e.Id == isolation) ?? PrimaryCable(endpoints);
            if (cable is null) throw new PlayerRoutingException("playerNeedsCable");
            playerCable = cable.Id;
            if (!SelectPlayerMonitor(endpoints, cable))
                throw new PlayerRoutingException("chooseIndependentMonitor");
        }
        await audio.Configure(CurrentRoute());
        RefreshControls();
    }

    private async Task EditRoute(Action change)
    {
        if (changing) return;
        changing = true;
        try { change(); await ApplyRoute(); }
        catch (Exception error) { await ReportAudioFailure(error); }
        finally { changing = false; RefreshControls(); if (quitting) _ = Dispatcher.InvokeAsync(Close); }
    }

    private async Task ReportAudioFailure(Exception failure)
    {
        string error = failure switch
        {
            SeparationOverload overload => overload.Describe(labels),
            GpuUnavailableException => Text("gpuUnavailable"),
            PlayerRoutingException routing => Text(routing.Key) + (routing.InnerException is { } detail ? $" ({detail.Message})" : ""),
            _ => failure.Message
        };
        bool wasSeparating = separate;
        separate = false;
        dryPlayerCable = wasSeparating ? playerRouting.OriginalCable(source) : null;
        if (wasSeparating && CurrentRoute().HasMonitor)
        {
            try
            {
                await ApplyRoute();
                ShowNotice(error + " " + Text("originalPlaying"));
                return;
            }
            catch (Exception) { }
        }
        jam = false;
        dryPlayerCable = null;
        ClearHeadphones();
        try { await audio.Configure(CurrentRoute()); } catch { }
        RefreshControls();
        ShowNotice(error);
    }

    private void ShowNotice(string? message)
    {
        Notice.Text = message ?? "";
        Notice.Visibility = string.IsNullOrEmpty(message) ? Visibility.Collapsed : Visibility.Visible;
    }

    private void UpdateStatus(bool force = false)
    {
        bool running = audio.SeparationRunning;
        string status = Text(running ? audio.ReceivingSound ? "separating" : "waiting" : separate ? "connecting" : "stopped");
        string sourceLabel = running && audio.ActiveDevice is { } device ? device : Text("source");
        if (!force && status == displayedStatus && SourceLabel.Text == sourceLabel) return;
        SourceLabel.Text = sourceLabel;
        SourceLabel.ToolTip = sourceLabel;
        displayedStatus = status;
        SourceLight.Fill = BrushFor(running ? "Active" : "Rail");
        SourceLight.ToolTip = running ? status + " · " + sourceLabel + " · " + Text("latency", audio.LatencyMilliseconds) : status;
        AutomationProperties.SetName(SourceLight, status);
        UpdateTray(status, running);
    }

    private void RefreshControls()
    {
        bool running = audio.SeparationRunning;
        SeparateButton.IsEnabled = !changing;
        UpdateStatus(force: true);
        UpdateMeterTimer();
        SyncSwitches();
        string label = Text(separate ? "stop" : "start");
        AutomationProperties.SetName(SeparateButton, label);
        SeparateButton.ToolTip = label + " (Ctrl+Enter)" + (running ? " · " + Text("latency", audio.LatencyMilliseconds) : "");
        JamButton.Background = BrushFor(jam ? "Ink" : "Circle");
        JamButton.Foreground = BrushFor(jam ? "Active" : "Secondary");
        tracks[4].Row.Visibility = jam ? Visibility.Visible : Visibility.Collapsed;
        JamControls.Visibility = jam ? Visibility.Visible : Visibility.Collapsed;
        KeyboardButton.Visibility = jam && keyboard ? Visibility.Visible : Visibility.Collapsed;
        bool showsInstrument = jam && (keyboard || midi >= 0);
        InstrumentButton.Visibility = showsInstrument ? Visibility.Visible : Visibility.Collapsed;
        InstrumentScanProgress.Visibility = showsInstrument && manualScan ? Visibility.Visible : Visibility.Collapsed;
        AutomationProperties.SetName(InstrumentScanProgress, Text("scanningPlugins"));
        InstrumentButton.Content = "♪ " + (plugin?.Instrument.Display ?? Text(typing.DrumKit ? "builtInSynthDrums" : "builtInPiano"));
        InstrumentButton.ToolTip = InstrumentButton.Content;
        InputButton.ToolTip = InputButton.Content;
        PluginButton.Visibility = showsInstrument && plugin is not null ? Visibility.Visible : Visibility.Collapsed;
        RefreshRecordingControls();
    }

    private void SyncSwitches()
    {
        syncingSwitch = true;
        try
        {
            SeparateButton.IsChecked = separate;
            if (traySwitch is not null) traySwitch.IsChecked = separate;
        }
        finally { syncingSwitch = false; }
    }

    private void SwitchChanged(object sender, RoutedEventArgs args)
    {
        if (syncingSwitch) return;
        // Reflect the accepted route, including when routing setup is cancelled.
        SyncSwitches();
        ToggleSeparate(sender, args);
    }

    private async void ToggleSeparate(object? sender, RoutedEventArgs? e)
    {
        if (changing || installingCable) return;
        bool previous = separate;
        if (!separate)
        {
            if (source == 0 && (!sendToCable || !ProcessAudio.IsSupported))
            {
                if (isolation is null) { if (!IsVisible) RestoreWindow(); await PickIsolation(); }
                if (isolation is null || !HasIndependentOutput(headphoneOutput ?? output, isolation)) return;
            }
            else if (source != 0 && !sendToCable && PrimaryCable(Endpoints(DataFlow.Render)) is null)
            {
                if (!IsVisible) RestoreWindow();
                if (MessageBox.Show(this, Text("playerNeedsCable"), "Separatit", MessageBoxButton.OKCancel,
                    MessageBoxImage.Information) == MessageBoxResult.OK) await InstallCable();
                if (PrimaryCable(Endpoints(DataFlow.Render)) is null) return;
            }
        }
        ShowNotice(null);
        await EditRoute(() =>
        {
            dryPlayerCable = separate ? playerRouting.OriginalCable(source) : null;
            separate = !separate;
        });
        if (separate != previous) TourAction(SeparateButton);
    }

    private bool SelectPlayerMonitor(Endpoint[] endpoints, Endpoint cable)
    {
        using var devices = new MMDeviceEnumerator();
        string? current = headphoneOutput ?? output;
        if (current is null && devices.HasDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia))
        {
            using var system = devices.GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia);
            current = system.ID;
        }
        var speakers = endpoints.Where(e => !e.IsCable).ToArray();
        if (speakers.Any(e => e.Id == current)) return true;
        if (speakers.Length == 0) return false;

        // Older setups used VB-CABLE as the Windows default. Keep Windows as it is
        // and ask inside the mixer only if the listening device is ambiguous.
        var playing = PlayerSessions.Read(devices, source, cable.Id).Where(s => s.Active).Select(s => s.Endpoint).ToHashSet();
        var audible = speakers.Where(e => playing.Contains(e.Id)).ToArray();
        Endpoint? chosen = audible.Length == 1 ? audible[0] : speakers.Length == 1 ? speakers[0] : null;
        if (chosen is null)
        {
            if (!IsVisible) RestoreWindow();
            var dialog = new Window { Owner = this, Title = Text("chooseOutput"), Width = 370,
                SizeToContent = SizeToContent.Height, ResizeMode = ResizeMode.NoResize, ShowInTaskbar = false,
                WindowStartupLocation = WindowStartupLocation.CenterOwner };
            dialog.Resources.MergedDictionaries.Add(Resources);
            dialog.SetResourceReference(BackgroundProperty, "Surface");
            var choices = new StackPanel { Margin = new Thickness(16) };
            foreach (var speaker in speakers)
            {
                var button = new Button { Content = speaker.Name, HorizontalContentAlignment = HorizontalAlignment.Left,
                    Padding = new Thickness(10, 6, 10, 6), Margin = new Thickness(0, 3, 0, 3) };
                button.Click += (_, _) => { chosen = speaker; dialog.DialogResult = true; };
                choices.Children.Add(button);
            }
            dialog.Content = choices;
            dialog.PreviewKeyDown += (_, e) => { if (e.Key == Key.Escape) dialog.DialogResult = false; };
            if (dialog.ShowDialog() != true || chosen is null) return false;
        }
        output = chosen.Id;
        outputTitle = chosen.Name;
        UpdateOutputTitle();
        SaveSettings();
        return true;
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

    private async void ToggleJam(object? sender, RoutedEventArgs? e)
    {
        if (changing) return;
        if (!jam && input is not null && !ConfirmHeadphones()) return;
        if (!jam && (keyboard || (input is null && midi < 0 && MidiIn.NumberOfDevices == 0)))
        {
            await PickKeyboard();
            return;
        }
        bool previous = jam;
        await EditRoute(() =>
        {
            jam = !jam;
            if (jam && input is not null) SelectHeadphones();
            else ClearHeadphones();
            if (!jam) { typing.Release(); typing.Close(); pluginWindow?.Close(); }
        });
        if (jam != previous) TourAction(JamButton);
    }

    private async Task PickKeyboard()
    {
        if (changing) return;
        bool previous = jam;
        await EditRoute(() =>
        {
            ClearHeadphones();
            jam = keyboard = true;
            input = null; midi = -1;
            InputButton.Content = Text("computerKeyboard");
        });
        if (jam != previous) TourAction(JamButton);
        if (jam) typing.Show(this);
    }

    private async void ShowKeyboard(object sender, RoutedEventArgs e) => await PickKeyboard();

    private async void ShowSource(object sender, RoutedEventArgs e)
    {
        var menu = Menu(SourceButton);
        void Populate()
        {
            menu.Items.Clear();
            Add(menu, Text("systemAudio"), () => SetSource(0, Text("systemAudio")), source == 0);
            if (sourceApps.Length > 0) menu.Items.Add(new Separator());
            foreach (var app in sourceApps)
                Add(menu, app.Value, () => SetSource(app.Key, app.Value), source == app.Key);
        }
        Populate();
        menu.IsOpen = true;
        try
        {
            var apps = await Task.Run(ListSourceApps);
            if (quitting || SourceButton.ContextMenu != menu || sourceApps.SequenceEqual(apps)) return;
            sourceApps = apps;
            if (menu.IsOpen) Populate();
        }
        catch (Win32Exception error) { ShowNotice(error.Message); }
    }

    private static KeyValuePair<uint, string>[] ListSourceApps()
    {
        var entries = new Dictionary<uint, string>();
        foreach (var process in Process.GetProcesses())
        {
            using (process)
            {
                try
                {
                    if (process.Id == Environment.ProcessId || process.MainWindowHandle == IntPtr.Zero) continue;
                    string name = process.ProcessName;
                    try
                    {
                        var description = process.MainModule?.FileVersionInfo.FileDescription;
                        if (!string.IsNullOrWhiteSpace(description)) name = description;
                    }
                    catch (Win32Exception) { }
                    entries[(uint)process.Id] = name;
                }
                catch (InvalidOperationException) { }
                catch (Win32Exception) { }
            }
        }
        return entries.OrderBy(item => item.Value, StringComparer.CurrentCultureIgnoreCase).ThenBy(item => item.Key).ToArray();
    }

    private async Task SetSource(uint id, string title)
    {
        if (!ProcessAudio.IsSupported && sendToCable && id != 0)
        {
            ShowNotice(Text("olderWindowsCapture"));
            return;
        }
        uint previous = source;
        await EditRoute(() =>
        {
            source = id;
            dryPlayerCable = id != 0 ? isolation : null;
            if (id == 0 && isolation is null && !sendToCable) separate = false;
            sourceTitle = id == 0 ? null : title;
            SourceButton.Content = title;
            SourceButton.ToolTip = title;
        });
        if (source != previous) TourAction(SourceButton);
    }

    private void ShowOutput(object sender, RoutedEventArgs e)
    {
        var menu = Menu((Button)sender);
        var endpoints = Endpoints(DataFlow.Render);
        var cable = PrimaryCable(endpoints);
        Add(menu, Text("defaultOutput"), () => SetOutput(null, Text("defaultOutput")), (headphoneOutput ?? output) is null);
        menu.Items.Add(new Separator());
        foreach (var endpoint in endpoints.Where(item => !item.IsCable))
            Add(menu, endpoint.Name, () => SetOutput(endpoint.Id, endpoint.Name), (headphoneOutput ?? output) == endpoint.Id);
        var routing = new MenuItem { Header = Text("audioRouting").TrimEnd('…') };
        menu.Items.Add(routing);
        Add(routing, Text("systemAudio") + "…", PickIsolation);
        if (cable is null)
            Add(routing, Text("installCable"), InstallCable);
        else
            Add(routing, Text("cableOutput"), () => SetOutput(cable.Id, "VB-CABLE", true), (headphoneOutput ?? output) == cable.Id);
        foreach (var endpoint in endpoints.Where(item => item.IsCable && item != cable))
            Add(routing, endpoint.Name, () => SetOutput(endpoint.Id, endpoint.Name, true), output == endpoint.Id);
        if (cable is not null) Add(routing, Text("soundSettings"), () => OpenLink("ms-settings:sound"));
        Add(routing, Text("cableSupport"), () => OpenLink(VBCable.Website));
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
            if (!ProcessAudio.IsSupported && (source != 0 || (separate && isolation is null)))
            {
                ShowNotice(Text("olderWindowsCapture"));
                return;
            }
            try
            {
                using var devices = new MMDeviceEnumerator();
                if (VBCable.SendConflicts(devices, id, CurrentRoute().IsolationEndpoint)) { ShowNotice(Text("cableConflict")); return; }
            }
            catch (System.Runtime.InteropServices.COMException error) { ShowNotice(error.Message); return; }
        }
        else if (CurrentRoute().IsolationEndpoint is { } capture && !HasIndependentOutput(id, capture)) return;

        ShowNotice(send ? Text("cableReceiver") : null);
        await EditRoute(() =>
        {
            output = id;
            sendToCable = send;
            if (!send && isolation is null && source == 0) separate = false;
            headphoneOutput = null;
            outputTitle = id is null ? null : name;
            UpdateOutputTitle();
        });
        SaveSettings();
    }

    private void ShowInput(object sender, RoutedEventArgs e)
    {
        var menu = Menu((Button)sender);
        Add(menu, Text("noInput"), () => SetInput(null, 0, -1, Text("chooseInput")), input is null && midi < 0 && !keyboard);
        menu.Items.Add(new Separator());
        foreach (var item in Endpoints(DataFlow.Capture).Where(item => !item.IsCable))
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
        if (changing) return;
        if (endpoint is not null && endpoint != input && !ConfirmHeadphones()) return;
        await EditRoute(() =>
        {
            typing.Release(); typing.Close(); pluginWindow?.Close();
            if (endpoint is null) ClearHeadphones();
            else if (endpoint != input) SelectHeadphones();
            input = endpoint; channel = selectedChannel; midi = midiDevice; keyboard = false;
            InputButton.Content = name;
        });
    }

    private void ShowInstruments(object sender, RoutedEventArgs e)
    {
        var menu = Menu((Button)sender);
        PopulateInstruments(menu);
        menu.IsOpen = true;
        _ = ScanInstruments(false);
    }

    private void PopulateInstruments(ContextMenu menu)
    {
        menu.Items.Clear();
        Add(menu, Text("builtInSynthDrums"), () => SelectInstrument(null, drums: true), typing.DrumKit);
        Add(menu, Text("builtInPiano"), () => SelectInstrument(null), plugin is null && !typing.DrumKit);
        foreach (var instrument in instrumentList ?? [])
            Add(menu, instrument.Display, () => SelectInstrument(instrument), instrument == plugin?.Instrument);
        menu.Items.Add(new Separator());
        Add(menu, Text("addPlugin"), AddInstrument);
        Add(menu, Text(manualScan ? "scanningPlugins" : "scanPlugins"), () => ScanInstruments(true)).IsEnabled = !manualScan;
    }

    private async Task ScanInstruments(bool manual)
    {
        if (manual) { manualScan = true; RefreshControls(); }
        if (scanning || (instrumentList is not null && !manual)) return;
        scanning = true;
        try
        {
            var results = new List<Instrument>();
            foreach (string path in await Task.Run(() => InstrumentScan.Paths().Distinct().ToArray()))
                results.AddRange(await InstrumentScan.Probe(path));
            instrumentList = results.Union(addedInstruments).OrderBy(instrument => instrument.Name).ToArray();
        }
        catch (Exception error) { ShowNotice(error.Message); }
        finally
        {
            scanning = manualScan = false;
            RefreshControls();
            if (InstrumentButton.ContextMenu is { IsOpen: true } menu) PopulateInstruments(menu);
        }
    }

    private async Task AddInstrument()
    {
        var dialog = new OpenFileDialog { Title = Text("choosePlugin"), Filter = "VST instruments (*.vst3;*.dll)|*.vst3;*.dll" };
        if (dialog.ShowDialog(this) != true) return;
        var found = await InstrumentScan.Probe(dialog.FileName);
        if (found.Length == 0) { ShowNotice(Text("noPluginsFound")); return; }
        addedInstruments.UnionWith(found);
        instrumentList = (instrumentList ?? []).Concat(found).Distinct().OrderBy(item => item.Name).ToArray();
        await SelectInstrument(found[0]);
    }

    private async Task SelectInstrument(Instrument? instrument, bool drums = false)
    {
        if (changing || (plugin?.Instrument == instrument && typing.DrumKit == drums)) return;
        var old = plugin;
        VstInstrument? next = null;
        try { if (instrument is not null) next = new VstInstrument(instrument); }
        catch (Exception error) { ShowNotice(error.Message); return; }
        pluginWindow?.Close();
        typing.Release();
        await EditRoute(() => { plugin = next; typing.SetDrumKit(drums); });
        old?.Dispose();
        SaveSettings();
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

    internal void ResetMix()
    {
        foreach (var track in tracks) track.Reset();
    }

    private void ShowSettings(object? sender, RoutedEventArgs? e) =>
        new SettingsDialog(this, appearance, labels.Code, showInTray).ShowDialog();

    internal Task SetEngine(EngineMode value) => EditRoute(() =>
    {
        Engine = value;
        if (!separate) _ = audio.Preload(value);
        SaveSettings();
    });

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
        SourceButton.Content = (sourceTitle ?? Text("systemAudio"));
        AutomationProperties.SetName(SourceButton, Text("source"));
        UpdateOutputTitle();
        SourceButton.ToolTip = sourceTitle ?? Text("chooseSource");
        AutomationProperties.SetName(OutputButton, Text("chooseOutput"));
        if (keyboard || (input is null && midi < 0))
            InputButton.Content = Text(keyboard ? "computerKeyboard" : "chooseInput");
        JamButton.Content = Text("practice");
        AutomationProperties.SetName(SettingsButton, Text("settings"));
        SettingsButton.ToolTip = Text("settings") + " (Ctrl+,)";
        PluginButton.ToolTip = Text("editPlugin") + " (Ctrl+Alt+E)";
        AutomationProperties.SetName(PluginButton, Text("editPlugin"));
        AutomationProperties.SetName(InputButton, Text("chooseInput"));
        AutomationProperties.SetName(KeyboardButton, Text("musicalTyping"));
        AutomationProperties.SetName(InstrumentButton, Text("choosePlugin"));
        KeyboardButton.ToolTip = Text("musicalTyping") + " (Ctrl+K)";
        string[] keys = ["vocals", "bass", "drums", "other", "practice"];
        masterTrack.Translate(Text("masterVolume"));
        trayMaster?.Translate(Text("masterVolume"));
        for (int i = 0; i < tracks.Length; i++)
        {
            tracks[i].Translate(Text(keys[i]));
            trayTracks?[i].Translate(Text(keys[i]));
        }
        if (TourLayer.IsVisible) RenderTour();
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
        dialog.Resources.MergedDictionaries.Add(Resources);
        dialog.SetResourceReference(BackgroundProperty, "Surface");
        dialog.SetResourceReference(ForegroundProperty, "Ink");
        dialog.PreviewKeyDown += (_, args) => { if (args.Key == Key.Escape) dialog.DialogResult = false; };
        var panel = new StackPanel { Margin = new Thickness(20) };
        panel.Children.Add(new TextBlock
        {
            Text = Text("routeSystemToCable"),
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
        link.Click += async (_, _) => await OpenLink("ms-settings:sound");
        panel.Children.Add(link);
        var save = new Button { Content = Text("useEndpoint"), IsEnabled = choice.SelectedItem is Endpoint, IsDefault = true, Padding = new Thickness(10, 5, 10, 5), HorizontalAlignment = HorizontalAlignment.Right };
        choice.SelectionChanged += (_, _) => save.IsEnabled = choice.SelectedItem is Endpoint;
        save.Click += (_, _) => { if (choice.SelectedItem is Endpoint) dialog.DialogResult = true; };
        var disable = new Button { Content = Text("disableIsolation"), Visibility = isolation is null ? Visibility.Collapsed : Visibility.Visible, Padding = new Thickness(10, 5, 10, 5), Margin = new Thickness(0, 0, 8, 0) };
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
            await EditRoute(() => { isolation = null; if (source == 0 && !sendToCable) separate = false; });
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

    private static MenuItem Add(ItemsControl parent, string label, Func<Task> action, bool selected = false)
    {
        var item = new MenuItem { Header = label, IsCheckable = selected, IsChecked = selected };
        item.Click += async (_, _) => await action();
        parent.Items.Add(item);
        return item;
    }

    private record Endpoint(string Id, string Name, int Channels, bool IsCable, bool Headphones);

    private static Endpoint? PrimaryCable(IEnumerable<Endpoint> endpoints) =>
        endpoints.Where(item => item.IsCable).OrderBy(item => VBCable.IsExtendedInput(item.Name))
            .ThenBy(item => item.Channels < 2).ThenBy(item => item.Channels).FirstOrDefault();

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
                        VBCable.IsBasicAdapter(device), direction == DataFlow.Render && IsHeadphoneDevice(device)));
                }
                catch (System.Runtime.InteropServices.COMException) { }
            }
        }
        return result.ToArray();
    }

    private void Shortcut(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.F1) { if (!e.IsRepeat) ShowTour(); e.Handled = true; return; }
        if (HandleTourKey(e)) return;
        if (Keyboard.Modifiers == (ModifierKeys.Control | ModifierKeys.Shift) && e.Key == Key.R)
        {
            if (!e.IsRepeat) ToggleRecording(null, null);
            e.Handled = true;
            return;
        }
        if (Keyboard.Modifiers == (ModifierKeys.Control | ModifierKeys.Alt) && (e.Key == Key.E || e.SystemKey == Key.E))
        {
            if (!e.IsRepeat && jam && plugin is not null) ShowPlugin(this, new RoutedEventArgs());
            e.Handled = true;
            return;
        }
        if (Keyboard.Modifiers == ModifierKeys.Control)
        {
            if (e.IsRepeat) return;
            if (e.Key == Key.Enter) { ToggleSeparate(null, null); e.Handled = true; }
            else if (e.Key == Key.OemComma) { ShowSettings(null, null); e.Handled = true; }
            else if (e.Key == Key.D0) { ResetMix(); e.Handled = true; }
            else if (e.Key == Key.K) { _ = PickKeyboard(); e.Handled = true; }
            else if ((int)e.Key >= (int)Key.D1 && (int)e.Key <= (int)Key.D5)
            {
                var index = (int)e.Key - (int)Key.D1;
                if (index < 4 || jam) tracks[index].ToggleMute();
                e.Handled = true;
            }
        }
        else if (jam && keyboard && typing.KeyDown(e.Key, e.IsRepeat)) e.Handled = true;
    }

    private void ApplyTheme()
    {
        bool dark = appearance == "Dark" || (appearance == "System" &&
            Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "AppsUseLightTheme", 1) is 0);
        var colors = dark
            ? new[] { "#202020", "#F5F5F5", "#A3A3A3", "#505050", "#343434", "#47CC73", "#333333", "#2AFFFFFF" }
            : new[] { "#FFFFFF", "#252525", "#6B6B6B", "#D8D8D8", "#ECECEC", "#12C854", "#EEEEEE", "#14000000" };
        string[] keys = ["Surface", "Ink", "Secondary", "Rail", "MeterIdle", "Active", "Circle", "Hover"];
        for (int i = 0; i < keys.Length; i++)
            Resources[keys[i]] = new SolidColorBrush((Color)ColorConverter.ConvertFromString(colors[i])!);
        foreach (var track in tracks.Concat(trayTracks ?? [])) track.ApplyTheme();
        masterTrack.ApplyTheme();
        trayMaster?.ApplyTheme();
        if (TourLayer.IsVisible) RenderTour();
    }

    private static string DefaultSettingsFile => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Separatit", "settings.json");
    // Releases up to 0.1.5 used the "Seperatit" spelling for the settings folder.
    private static string LegacySettingsFile => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Seperatit", "settings.json");
    private record Preferences(string Appearance, string? Output, string? Isolation, string? Language, bool? Tray, bool? SynthDrums = null, bool PreferCpu = false, bool FinishedTour = false, string? Engine = null, int? MasterVolume = null, bool MasterMuted = false);

    internal static string? SavedLanguage()
    {
        try
        {
            string file = File.Exists(DefaultSettingsFile) ? DefaultSettingsFile : LegacySettingsFile;
            return File.Exists(file) ? System.Text.Json.JsonSerializer.Deserialize<Preferences>(File.ReadAllText(file))?.Language : null;
        }
        catch (IOException) { return null; }
        catch (UnauthorizedAccessException) { return null; }
        catch (System.Text.Json.JsonException) { return null; }
    }

    private void LoadSettings()
    {
        try
        {
            string file = settingsFile == DefaultSettingsFile && !File.Exists(settingsFile) ? LegacySettingsFile : settingsFile;
            if (!File.Exists(file)) return;
            var data = System.Text.Json.JsonSerializer.Deserialize<Preferences>(File.ReadAllText(file));
            if (data is null) return;
            appearance = data.Appearance;
            labels.Code = data.Language ?? Labels.SystemLanguage();
            finishedTour = data.FinishedTour;
            showInTray = data.Tray ?? true;
            Engine = data.Engine switch
            {
                "Gpu" => EngineMode.Gpu, "Cpu" => EngineMode.Cpu, "Automatic" => EngineMode.Automatic,
                _ => data.PreferCpu ? EngineMode.Cpu : EngineMode.Automatic
            };
            typing.SetDrumKit(data.SynthDrums ?? true);
            masterLevel.Set(Math.Clamp(data.MasterVolume ?? 100, 0, 100), data.MasterMuted);
            var endpoints = Endpoints(DataFlow.Render);
            isolation = endpoints.Any(item => item.Id == data.Isolation) ? data.Isolation : null;
            if (endpoints.FirstOrDefault(item => item.Id == data.Output) is { } endpoint)
            {
                output = endpoint.Id;
                sendToCable = endpoint.IsCable;
                outputTitle = sendToCable ? "VB-CABLE" : endpoint.Name;
                UpdateOutputTitle();
            }
        }
        catch (IOException) { }
        catch (System.Text.Json.JsonException) { }
        catch (UnauthorizedAccessException) { }
    }

    private void SaveSettings()
    {
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(settingsFile)!);
            string temp = settingsFile + "." + Guid.NewGuid().ToString("N") + ".tmp";
            try
            {
                File.WriteAllText(temp, System.Text.Json.JsonSerializer.Serialize(new Preferences(appearance, output, isolation, labels.Code, showInTray, typing.DrumKit, Engine == EngineMode.Cpu, finishedTour, Engine.ToString(), masterLevel.Volume, masterLevel.Muted)));
                File.Move(temp, settingsFile, true);
            }
            finally { File.Delete(temp); }
        }
        catch (IOException error) { ShowNotice(error.Message); }
        catch (UnauthorizedAccessException error) { ShowNotice(error.Message); }
    }
}
