using System.IO;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Automation.Peers;
using System.Windows.Automation.Provider;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Controls.Primitives;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using NAudio.CoreAudioApi;
using NAudio.Wave;

namespace Separatit;

internal static partial class Program
{
    private static object VerifyPreparedModel()
    {
        using var cache = new PreparedSeparator();
        cache.Preload(EngineMode.Cpu).GetAwaiter().GetResult();
        var handle = cache.Acquire(EngineMode.Cpu);
        var samples = Enumerable.Repeat(.25f, 256).ToArray();
        var output = new float[samples.Length * 8];
        for (int i = 0; i < 12; i++)
            Check(NativeAudio.sep_split_process(handle, samples, samples, samples.Length, output) == 0, "CPU stream failed.");
        cache.Release();
        var second = cache.Acquire(NativeAudio.DiscreteGpu() is null ? EngineMode.Automatic : EngineMode.Cpu);
        try
        {
            Check(second == handle, "The warmed model was reloaded for the next route.");
            Array.Clear(samples);
            Array.Fill(output, 1f);
            Check(NativeAudio.sep_split_process(second, samples, samples, samples.Length, output) == 0 &&
                output.All(value => value == 0) && NativeAudio.sep_split_starved(second) == 0, "Stale audio after restarting the route.");
        }
        finally { cache.Release(); }
        return new { status = "passed", reusedWeights = true, restartedSilent = true };
    }

    private static object VerifyOutputChannels()
    {
        static (float Left, float Right) Mix(float l, float r, float jl, float jr, bool cable, bool mic)
        {
            AudioMixer.MixOutputFrame(ref l, ref r, jl, jr, cable, mic);
            return (l, r);
        }
        Check(Mix(.5f, .25f, 0, 0, true, false) == (.375f, 0f), "Backing bled into the vocal channel.");
        Check(Mix(.5f, .25f, .125f, .375f, true, false) == (.625f, 0f), "Instrument routed to the vocal channel.");
        Check(Mix(.5f, .25f, .125f, .375f, true, true) == (.375f, .25f), "Microphone and backing must remain independent.");
        Check(Mix(.5f, .25f, .125f, .375f, false, true) == (.625f, .625f), "Physical stereo monitoring changed.");
        Check(Mix(.75f, .25f, .75f, -.125f, false, false) == (1f, .125f), "Stereo output must limit each channel.");
        float left = .9f, right = -.8f;
        AudioMixer.MixOutputFrame(ref left, ref right, .5f, .3f, false, false, .5f);
        Check(Math.Abs(left - .7f) < .00001f && Math.Abs(right + .25f) < .00001f, "Master gain must precede clipping.");
        left = .75f;
        right = .25f;
        AudioMixer.MixOutputFrame(ref left, ref right, .25f, .25f, false, true, .5f);
        Check(left == .5f && right == .25f, "Direct microphone monitoring must respect the master level.");
        AudioMixer.MixOutputFrame(ref left, ref right, 1, 1, true, true, 0);
        Check(left == 0 && right == 0, "Master mute must silence both cable channels.");
        return new { status = "passed", noMic = "silent channel 2", instrument = 1, microphone = 2, stereoMonitor = true };
    }

    private static object VerifyPracticeRecording(string output)
    {
        var recorder = new OutputRecording();
        var mix = new float[AudioMixer.FramesPerBlock * 2];
        for (int frame = 0; frame < AudioMixer.FramesPerBlock; frame++)
        {
            mix[frame * 2] = .375f;
            mix[frame * 2 + 1] = .25f;
        }
        Check(recorder.Append(mix, splitVirtualTracks: false), "Could not enqueue the stereo mix.");
        Check(recorder.Append(mix, splitVirtualTracks: true), "Could not enqueue the folded mic and backing.");
        var take = recorder.Finish().GetAwaiter().GetResult() ?? throw new InvalidOperationException("No completed take.");
        string destination = Path.Combine(Path.GetFullPath(output), "User chosen practice mix.wav");
        try
        {
            try
            {
                take.Save(Path.Combine(Path.GetFullPath(output), Guid.NewGuid().ToString("N"), "missing.wav"));
                throw new InvalidOperationException("Saving to a missing directory must fail.");
            }
            catch (IOException) { Check(File.Exists(take.Path), "A failed save must retain the take."); }
            take.Save(destination);
            Check(!File.Exists(take.Path), "A successful save must remove the temporary take.");
            using var wave = new WaveFileReader(destination);
            Check(wave.WaveFormat.SampleRate == Rate && wave.WaveFormat.Channels == 2 &&
                wave.SampleCount == AudioMixer.FramesPerBlock * 2, "The saved WAV has the wrong format or length.");
            Check(wave.ReadNextSampleFrame().SequenceEqual(new[] { .375f, .25f }), "Ordinary stereo must stay stereo.");
            wave.Position = AudioMixer.FramesPerBlock * AudioMixer.MixFormat.BlockAlign;
            Check(wave.ReadNextSampleFrame().SequenceEqual(new[] { .625f, .625f }), "The virtual output must contain one mix.");
        }
        finally
        {
            take.Discard();
            File.Delete(destination);
        }
        var discarded = new OutputRecording();
        Check(discarded.Append(mix, false), "Could not start a second take.");
        var unsaved = discarded.Finish().GetAwaiter().GetResult() ?? throw new InvalidOperationException("No unsaved take.");
        unsaved.Discard();
        Check(!File.Exists(unsaved.Path), "Discard must delete the temporary take.");
        var empty = new OutputRecording();
        Check(empty.Finish().GetAwaiter().GetResult() is null, "An empty take must not offer an export.");

        using var idleMixer = new AudioMixer(new PlayerRouting(Path.Combine(output, Guid.NewGuid().ToString("N"), "routes.json")));
        var idleRoute = new Route(0, null, null, false, false, null, 0, -1, false, null, false);
        var idleRecording = idleMixer.StartRecording(idleRoute).GetAwaiter().GetResult();
        Thread.Sleep(90);
        var silent = idleMixer.FinishRecording(idleRecording).GetAwaiter().GetResult()
            ?? throw new InvalidOperationException("Recording without a device selection must produce a take.");
        try
        {
            using var wave = new WaveFileReader(silent.Path);
            Check(wave.SampleCount >= Rate * .05, "The idle recording clock did not advance.");
            for (int frame = 0; frame < wave.SampleCount; frame++)
                Check(wave.ReadNextSampleFrame().All(sample => sample == 0), "An idle take included unrelated audio.");
        }
        finally { silent.Discard(); }
        string jamWhileRecording = VerifyJamInActiveRecording(idleMixer, idleRoute);
        return new { status = "passed", stereo = true, singleMix = true, saveRetry = true, discarded = true, noInput = true, jamWhileRecording };
    }

    private static string VerifyJamInActiveRecording(AudioMixer mixer, Route idleRoute)
    {
        using var devices = new MMDeviceEnumerator();
        if (!devices.HasDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia)) return "no render endpoint";
        using var endpoint = devices.GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia);
        var recording = mixer.StartRecording(idleRoute).GetAwaiter().GetResult();
        RecordingTake? take = null;
        try
        {
            mixer.Configure(idleRoute with { Jam = true, ComputerKeys = true, Output = endpoint.ID }).GetAwaiter().GetResult();
            mixer.Note(69, 100);
            Check(SpinWait.SpinUntil(() => mixer.Peak(4) > .02f, 3000), "Jam produced no audio after recording started.");
            mixer.Configure(idleRoute).GetAwaiter().GetResult();
            take = mixer.FinishRecording(recording).GetAwaiter().GetResult()
                ?? throw new InvalidOperationException("No take after toggling Jam while recording.");
            using var wave = new WaveFileReader(take.Path);
            Check(wave.ReadNextSampleFrame().All(sample => sample == 0), "The take lost the section before Jam was enabled.");
            bool heardJam = false;
            float[]? frame;
            while ((frame = wave.ReadNextSampleFrame()) is not null)
                heardJam |= frame.Any(sample => Math.Abs(sample) > .02f);
            Check(heardJam, "The take did not include Jam audio added mid-recording.");
            wave.Position = wave.Length - wave.WaveFormat.BlockAlign;
            Check(wave.ReadNextSampleFrame().All(sample => sample == 0), "The take did not continue after Jam was disabled.");
        }
        finally { (take ?? mixer.FinishRecording(recording).GetAwaiter().GetResult())?.Discard(); }
        return "passed";
    }

    private static IEnumerable<T> Children<T>(DependencyObject parent) where T : DependencyObject
    {
        for (int i = 0; i < VisualTreeHelper.GetChildrenCount(parent); i++)
        {
            var child = VisualTreeHelper.GetChild(parent, i);
            if (child is T match) yield return match;
            foreach (var descendant in Children<T>(child)) yield return descendant;
        }
    }

    private static void Click(Button button) => button.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));

    private static RenderTargetBitmap Picture(Window window, string path)
    {
        window.UpdateLayout();
        // Theme resources and text changes reach the retained drawing on a dispatcher render pass.
        window.Dispatcher.Invoke(() => { }, DispatcherPriority.ApplicationIdle);
        // The window decorator includes the owner's padding. Rendering a child
        // with its own margin would crop the tray footer or confirmation button.
        var client = (FrameworkElement)VisualTreeHelper.GetChild(window, 0);
        var image = new RenderTargetBitmap((int)Math.Ceiling(client.ActualWidth), (int)Math.Ceiling(client.ActualHeight),
            96, 96, PixelFormats.Pbgra32);
        image.Render(window);
        var png = new PngBitmapEncoder();
        png.Frames.Add(BitmapFrame.Create(image));
        using var file = File.Create(path);
        png.Save(file);
        return image;
    }

    private static void VerifyMixerInteractions(MixerWindow window, string output, string settings, bool automaticRoute)
    {
        var layer = (Canvas)window.FindName("TourLayer");
        Button TourButton(string id) => Children<Button>(layer).Single(b => AutomationProperties.GetAutomationId(b) == id);
        var tracks = (StackPanel)window.FindName("Tracks");
        var mute = Children<Button>(tracks).ToArray();
        Check(window.FindName("ResetButton") is null, "The mixer header still shows Reset Mix.");
        Check(layer.IsVisible, "Fresh profile must show the guide.");
        Check(TourButton("tour.audioRouting").IsVisible &&
              AutomationProperties.GetHelpText(TourButton("tour.next")).Contains("CABLE Input") &&
              AutomationProperties.GetHelpText(TourButton("tour.next")).Contains("Separatit"),
            "The first guide step must explain both audio outputs and open Audio routing.");
        Picture(window, Path.Combine(output, "quick-tour.png"));
        Click(TourButton("tour.next"));
        Click(TourButton("tour.next"));
        Click(mute[0]);
        Click(mute[2]);
        Click(TourButton("tour.done"));
        var faders = Children<Slider>(tracks).ToArray();
        Check(!layer.IsVisible && faders[0].Tag is true && faders[2].Tag is true,
            "Live mute controls did not advance the guide.");
        window.ShowTour();
        Click(TourButton("tour.skip"));
        window.ResetMix();
        var separation = (ToggleButton)window.FindName("SeparateButton");
        var pin = window.PinButton;
        var pinToggle = (IToggleProvider)new ToggleButtonAutomationPeer(pin).GetPattern(PatternInterface.Toggle);
        Check(!window.Topmost && pinToggle.ToggleState == ToggleState.Off &&
            pin.TranslatePoint(new Point(), window).X > separation.TranslatePoint(new Point(separation.ActualWidth, 0), window).X,
            "The pin should start off and sit to the right of the separation switch.");
        pinToggle.Toggle();
        Check(window.Topmost && pinToggle.ToggleState == ToggleState.On, "Pinning did not make the mixer topmost.");
        pinToggle.Toggle();
        Check(!window.Topmost && pinToggle.ToggleState == ToggleState.Off, "Unpinning did not restore normal window order.");
        window.Dispatcher.BeginInvoke(DispatcherPriority.ApplicationIdle, () =>
        {
            var route = window.OwnedWindows.Cast<Window>().Single(w => w.IsVisible);
            route.Close();
        });
        if (automaticRoute) window.PickIsolation().GetAwaiter().GetResult();
        else separation.IsChecked = true;
        Check(separation.IsChecked == false, "Cancelling routing must leave the separation switch off.");
        var mainSlider = Children<Slider>(tracks).First();
        Slider Master(Window w) => Children<Slider>(w).Single(s => AutomationProperties.GetAutomationId(s) == "masterVolume");
        Button MuteMaster(Window w) => Children<Button>(w).Single(b => AutomationProperties.GetAutomationId(b) == "masterMute");
        var mainMaster = Master(window);
        Check(mainMaster.Value == 100 && mainMaster.Maximum == 100, "Unexpected master range or initial level.");
        mainMaster.Value = 38;
        mainSlider.Value = 72;
        window.SetAppearance("Dark");
        window.SetLanguage("zh-Hans");
        Check(window.SourceTitle.Text == "系统音频", "Language did not change.");
        Check(AutomationProperties.GetName(pin) == "窗口置顶", "The pin's accessibility label was not translated.");
        window.UpdateLayout();
        var titleEnd = window.SourceTitle.TranslatePoint(new Point(window.SourceTitle.ActualWidth, window.SourceTitle.ActualHeight / 2), window);
        var lightStart = window.InputLight.TranslatePoint(new Point(0, window.InputLight.ActualHeight / 2), window);
        var pinCenter = pin.TranslatePoint(new Point(pin.ActualWidth / 2, 0), window).X;
        var speakerCenter = mute[0].TranslatePoint(new Point(mute[0].ActualWidth / 2, 0), window).X;
        Check(Math.Abs(pinCenter - speakerCenter) < 1, "The pin did not align with the speaker buttons.");
        var switchCenter = separation.TranslatePoint(new Point(0, separation.ActualHeight / 2), window).Y;
        Check(lightStart.X > titleEnd.X && Math.Abs(lightStart.Y - titleEnd.Y) < 1 &&
            Math.Abs(switchCenter - titleEnd.Y) < 1 && window.FindName("InputMeter") is null &&
            window.InputLight.ActualHeight == 6 && window.InputLight.ActualWidth == 6 &&
            window.InputLight.Lit == window.BrushFor("Accent"),
            "The green volume light should sit beside System Audio.");
        var light = new VolumeLight();
        Check(light.Opacity == 0, "The volume light must start off.");
        light.Update(.00029f);
        Check(light.Opacity == 0, "Noise below the threshold should leave the volume light off.");
        light.Update(.0003f);
        Check(light.Opacity == .35, "Quiet audio should immediately light the dot at low opacity.");
        light.Update(1);
        Check(light.Opacity == .35, "Loud audio should leave the dot at the same low opacity.");
        light.Update(0);
        Check(light.Opacity == 0, "Silence should immediately turn the dot off.");
        light.Update(float.PositiveInfinity);
        Check(light.Opacity == 0, "Invalid peaks should leave the volume light off.");
        Key[] drumKeys = [Key.Q, Key.W, Key.E, Key.R, Key.T, Key.A, Key.S, Key.D, Key.F, Key.G];
        int?[] drumNotes = [45, 47, 50, 49, 36, 51, 46, 42, 38, 39];
        Check(drumKeys.Select(Typing.DrumNote).SequenceEqual(drumNotes) && Typing.DrumNote(Key.Y) is null,
            "The drum layout must use QWERT and ASDFG with the assigned sounds.");
        Picture(window, Path.Combine(output, "mixer-dark-zh.png"));
        window.Close();
        Check(!window.IsVisible && window.IsLoaded, "Closing with the tray enabled must keep the main window alive.");
        window.ToggleTrayPanel();
        var tray = Application.Current.Windows.Cast<Window>().Single(w => w != window && w.IsVisible);
        var smallSlider = Children<Slider>(tray).First();
        Check(smallSlider.Value == 72, "Tray fader did not inherit the mix.");
        smallSlider.Value = 83;
        Check(mainSlider.Value == 83, "Tray fader did not update the main mixer.");
        Check(Master(tray).Value == 38, "The tray did not inherit the master volume.");
        Master(tray).Value = 24;
        Click(MuteMaster(tray));
        Check(mainMaster.Value == 24 && mainMaster.Tag is true && mainSlider.Value == 83, "Tray master or mute changed the stem balance.");
        Click(MuteMaster(window));
        Check(Master(tray).Tag is false && Master(tray).Value == 24, "Main master unmute lost the previous tray gain.");
        Picture(tray, Path.Combine(output, "tray-panel.png"));
        Click(Children<Button>(tray).Single(b => Equals(b.Content, window.Text("openMixer"))));
        Check(window.IsVisible && !tray.IsVisible, "Opening the mixer did not dismiss the tray panel.");

        foreach (bool confirm in new[] { false, true })
        {
            window.Dispatcher.BeginInvoke(DispatcherPriority.ApplicationIdle, () =>
            {
                var prompt = window.OwnedWindows.Cast<Window>().Single(w => w.IsVisible);
                var ok = Children<Button>(prompt).Single();
                Check(Equals(ok.Content, window.Text("headphonesConnected")), "Headphone acknowledgement was not localized.");
                if (confirm)
                {
                    var shot = Picture(prompt, Path.Combine(output, "microphone-zh.png"));
                    var pixels = new byte[shot.PixelWidth * shot.PixelHeight * 4];
                    shot.CopyPixels(pixels, shot.PixelWidth * 4, 0);
                    int accent = 0;
                    for (int i = 0; i < pixels.Length; i += 4)
                        if (pixels[i + 1] > 145 && pixels[i + 1] > pixels[i + 2] * 1.5 && pixels[i + 1] > pixels[i] * 1.25) accent++;
                    Check(accent > 200, "The headphone confirmation lost its accent contrast.");
                    Click(ok);
                }
                else prompt.Close();
            });
            Check(window.ConfirmHeadphones() == confirm, "Closing the microphone prompt must not consent to monitor.");
        }
        Check(SpinWait.SpinUntil(() =>
        {
            window.Dispatcher.Invoke(() => { }, DispatcherPriority.ApplicationIdle);
            using var saved = System.Text.Json.JsonDocument.Parse(File.ReadAllText(settings));
            return saved.RootElement.GetProperty("MasterVolume").GetInt32() == 24;
        }, 3000), "The tray master was not saved after its debounce.");
        pinToggle.Toggle();
        using (var old = System.Text.Json.JsonDocument.Parse(File.ReadAllText(settings)))
        {
            var legacy = System.Text.Json.Nodes.JsonNode.Parse(old.RootElement.GetRawText())!.AsObject();
            legacy.Remove("Engine");
            legacy["PreferCpu"] = true;
            File.WriteAllText(settings, legacy.ToJsonString());
        }
        var restored = new MixerWindow(settings);
        bool closed = false;
        restored.Closed += (_, _) => closed = true;
        try
        {
            restored.Show();
            restored.Dispatcher.Invoke(() => { }, DispatcherPriority.ApplicationIdle);
            Check(!restored.TourLayer.IsVisible && restored.Text("tour.show") == window.Text("tour.show"), "First-run and language preferences were lost.");
            Check(restored.Engine == EngineMode.Cpu, "A saved CPU preference was lost during migration.");
            Check(Master(restored).Value == 24, "Master volume did not survive reopening.");
            Check(restored.Topmost && restored.PinButton.IsChecked == true, "The saved pin was not restored.");
            restored.PinButton.IsChecked = false;
            var dialog = new SettingsDialog(restored, "System", "en", false);
            dialog.Show();
            var engine = Children<ComboBox>(dialog).Single(c => AutomationProperties.GetAutomationId(c) == "engineMode");
            Check(engine.Items.Count == 3 && (string)engine.Items[2] == "GPU (Vulkan)" && engine.SelectedIndex == 1, "Engine choices or migration failed.");
            var performance = Children<StackPanel>(dialog).Single(c => AutomationProperties.GetAutomationId(c) == "performance");
            Check(!performance.IsEnabled && performance.Children.OfType<RadioButton>().Count() == 4,
                "The three latency presets and Automatic must appear, disabled for SCNet.");
            Check(Children<TextBlock>(dialog).SelectMany(text => text.Inlines.OfType<System.Windows.Documents.Hyperlink>())
                .Any(link => link.NavigateUri.AbsolutePath.EndsWith("/download")), "The About section did not link to website updates.");
            _ = restored.SetTier(SeparationTier.Standard);
            engine.SelectedIndex = 2;
            Picture(dialog, Path.Combine(output, "gpu-settings.png"));
            dialog.Close();
            Check(restored.Engine == EngineMode.Gpu, "Selecting GPU in the settings did not reach the mixer.");
            restored.SetTray(false);
            restored.Close();
            Check(closed, "Closing with the tray disabled must exit the window.");
        }
        finally { if (!closed) restored.RequestQuit(); }
        var reopened = new MixerWindow(settings);
        Check(reopened.Engine == EngineMode.Gpu && reopened.Tier == SeparationTier.Standard,
            "GPU and performance preferences did not survive reopening.");
        Check(!reopened.Topmost && reopened.PinButton.IsChecked == false, "Unpinning was not saved.");
        reopened.RequestQuit();
        window.SetLanguage("de");
        var source = (TextBlock)window.FindName("SourceTitle");
        var outputPicker = (Button)window.FindName("OutputButton");
        var chevron = Children<System.Windows.Shapes.Path>(outputPicker).Single(path => path.Name == "PickerChevron");
        var center = chevron.TranslatePoint(new Point(0, chevron.ActualHeight / 2), outputPicker).Y;
        Check(Math.Abs(center - outputPicker.ActualHeight / 2) < 1, "Dropdown chevron is off center.");
        var settingsButton = (Button)window.FindName("SettingsButton");
        Check(settingsButton.Content is System.Windows.Shapes.Path { Fill: not null, Data: not null },
            "Settings must use a visible gear path.");
        source.Text = "A very long translated input title to exercise the compact mixer at its fixed width";
        window.UpdateLayout();
        double right = source.TranslatePoint(new Point(source.ActualWidth, 0), window).X;
        Check(right <= separation.TranslatePoint(new Point(), window).X, "Long input title covered the separation switch.");
        window.SetLanguage("en");
        window.SetAppearance("Light");
        window.ResetMix();
        Check(mainSlider.Value == 100 && window.SourceTitle.Text == "System Audio" &&
            ((SolidColorBrush)window.BrushFor("Surface")).Color == Colors.White, "Reset or live appearance/language change was not applied.");
    }
}
