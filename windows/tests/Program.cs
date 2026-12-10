using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Runtime.InteropServices;
using System.Text.Json;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using NAudio.CoreAudioApi;
using NAudio.Wave;
using NAudio.Wave.SampleProviders;

namespace Separatit;

internal static partial class Program
{
    private const string Library = "separatit_native.dll";
    private const int Step = 3840;
    private const int Rate = AudioMixer.Rate;

    [STAThread]
    private static int Main(string[] args)
    {
        RenderOptions.ProcessRenderMode = RenderMode.SoftwareOnly;
        if (args is ["--tone"]) return PlayTone();
        if (args is ["--routed-tone"]) return RoutedTone();
        if (args is ["--ui", var evidence])
        {
            Directory.CreateDirectory(evidence);
            Console.WriteLine(JsonSerializer.Serialize(VerifyWindow(evidence)));
            return 0;
        }
        if (args.Length is not (3 or 4)) return 2;
        Directory.CreateDirectory(args[1]);
        var report = new Dictionary<string, object>
        {
            ["os"] = RuntimeInformation.OSDescription,
            ["architecture"] = RuntimeInformation.ProcessArchitecture.ToString(),
            ["logicalCpus"] = Environment.ProcessorCount
        };
        int exit = 0;
        void Stage(string name, Func<object> verify)
        {
            try { report[name] = verify(); }
            catch (Exception error)
            {
                report[name] = new { status = "failed", error = error.ToString() };
                exit = 1;
            }
            Console.WriteLine($"{name}: {JsonSerializer.Serialize(report[name])}");
        }

        Stage("gpu", () => new { status = "passed", discreteGpu = NativeAudio.DiscreteGpu() });
        Stage("gpuProfileSelection", VerifyGpuProfiles);
        Stage("vbCable", () => VerifyCable(args[2]));
        Stage("systemPlayback", () => VerifySystemPlayback(args[1]));
        Stage("playerRouting", () => VerifyPlayerRouting(args[1]));
        Stage("masterPlayback", () => VerifyMasterPlayback(args[1]));
        Stage("scnetSelection", () =>
        {
            string? gpu = NativeAudio.DiscreteGpu();
            foreach (var mode in Enum.GetValues<EngineMode>())
            {
                if (mode == EngineMode.Gpu && gpu is null)
                {
                    try
                    {
                        var unexpected = NativeAudio.OpenSelectedSeparator(mode);
                        NativeAudio.sep_split_close(unexpected);
                        throw new InvalidOperationException("Forced GPU succeeded on a PC without a discrete GPU.");
                    }
                    catch (GpuUnavailableException) { }
                    continue;
                }
                var stream = NativeAudio.OpenSelectedSeparator(mode, out var tuning);
                try
                {
                    bool cpu = mode == EngineMode.Cpu || gpu is null;
                    var chosen = tuning?.Adapters.FirstOrDefault(a => a.Key == tuning.Selected?.AdapterKey);
                    Check(NativeAudio.DeviceLabel(stream) == (cpu ? "CPU · SCNet" : $"GPU · {chosen?.Name} (Vulkan)")
                          && (!cpu || mode != EngineMode.Gpu),
                        "The device of the opened model does not match the selection.");
                    double budget = NativeAudio.sep_split_step_audio_ms(stream);
                    Check(cpu ? budget > 740 && budget < 746 : budget is 80 or 160 or 240, "Wrong model or GPU step size.");
                }
                finally { NativeAudio.sep_split_close(stream); }
            }
            return new { status = "passed", autoSelectsCpu = gpu is null, forcedGpu = gpu ?? "unavailable" };
        });
        Stage("separationHealth", () =>
        {
            var health = new SeparationHealth();
            long total = Rate * 2;
            Check(health.NextCheck == Rate * 3 && !health.Overloaded(total), "Startup starvation leaked into the first check.");
            Check(!health.Overloaded(total += Rate) && !health.Overloaded(total), "An isolated stall stopped playback.");
            Check(!health.Overloaded(total += Rate / 2), "A half-window gap stopped playback.");
            Check(!health.Overloaded(total += Rate) && health.Overloaded(total += Rate), "A sustained underrun was missed.");
            Check(health.MissingFrames == Rate * 2 && health.NextCheck == Rate * 9, "The underrun report is misaligned.");
            return new { status = "passed", recoveredSingleStall = true, caughtSustainedOverload = true };
        });
        Stage("preparedModel", VerifyPreparedModel);
        Stage("outputChannels", VerifyOutputChannels);
        Stage("practiceRecording", () => VerifyPracticeRecording(args[1]));
        Stage("recordingTimeline", VerifyRecordingTimeline);
        Stage("balanced", () => VerifyBalanced(args[0]));
        Stage("endpoints", VerifyLoopback);
        Stage("window", () => VerifyWindow(args[1]));
        if (args.Length == 4)
        {
            Stage("packagedStartup", () => VerifyStartup(args[3]));
            Stage("packagedGpuTest", () => VerifyGpuTest(args[3], args[1]));
        }
        File.WriteAllText(Path.Combine(args[1], "windows-smoke.json"),
            JsonSerializer.Serialize(report, new JsonSerializerOptions { WriteIndented = true }));
        return exit;
    }

    private static object VerifyGpuTest(string app, string evidence)
    {
        string report = Path.Combine(Path.GetFullPath(evidence), "GPU-report.json");
        var start = new ProcessStartInfo(Path.GetFullPath(app)) { UseShellExecute = false };
        start.ArgumentList.Add("--test-gpu");
        start.ArgumentList.Add(report);
        using var process = Process.Start(start)!;
        if (!process.WaitForExit(600000)) { process.Kill(entireProcessTree: true); throw new TimeoutException("GPU test timed out."); }
        using var json = JsonDocument.Parse(File.ReadAllText(report));
        var root = json.RootElement;
        string? gpu = NativeAudio.DiscreteGpu();
        Check(process.ExitCode == (gpu is null ? 2 : 0), $"Unexpected GPU test exit {process.ExitCode}: {root}");
        Check(gpu is null
            ? root.GetProperty("status").GetString() == "no-discrete-gpu" && !root.TryGetProperty("computeRtf", out _)
            : NativeAudio.GpuAdapters().Any(a => root.GetProperty("device").GetString() == $"GPU · {a.Name} (Vulkan)") && root.GetProperty("allFourStemsProducedAudio").GetBoolean()
              && root.GetProperty("p95WithinBudget").GetBoolean() && root.GetProperty("p95StepBreakdownMs").GetProperty("vulkanGraphAndWait").GetDouble() > 0
              && !string.IsNullOrEmpty(root.GetProperty("vulkanCapabilities").GetString()),
            "The packaged GPU diagnostic did not identify the device it ran on.");
        return new { status = "passed", diagnostic = root.Clone() };
    }

    private static object VerifyCable(string path)
    {
        var manifest = VBCable.OfficialPackage();
        var bytes = File.ReadAllBytes(path);
        Check(VBCable.VerifyArchive(bytes, manifest), "The bundled VB-CABLE archive is not the official package.");
        using (var zip = new ZipArchive(new MemoryStream(bytes)))
        {
            Check(zip.GetEntry(manifest.Installer) is not null && zip.GetEntry("vbaudio_cable64arm_win10.sys") is not null,
                "The original installer or ARM64 driver is missing.");
        }
        bytes[0] ^= 1;
        Check(!VBCable.VerifyArchive(bytes, manifest), "The installer accepted a changed package.");
        Check(VBCable.MatchesBasicAdapter("VBAudioVACMME", "ROOT\\VBAudioVACWDM\0Other ID\0\0") &&
            !VBCable.MatchesBasicAdapter("OtherDriver", "VBAudioVACWDM") &&
            !VBCable.MatchesBasicAdapter("VBAudioVACMME", "CABLE Input"), "VB-CABLE identity matching failed.");
        const string adapter = "VB-Audio Virtual Cable";
        Check(VBCable.HasFactoryPlaybackName("CABLE Input", "CABLE Input", adapter) &&
            VBCable.HasFactoryPlaybackName("CABLE Input", $"CABLE Input ({adapter})", adapter) &&
            !VBCable.HasFactoryPlaybackName("CABLE In 16 Ch", $"CABLE In 16 Ch ({adapter})", adapter) &&
            !VBCable.HasFactoryPlaybackName("CABLE Input", "Studio audio", adapter) &&
            !VBCable.HasFactoryPlaybackName("Studio audio", $"CABLE Input ({adapter})", adapter) &&
            !VBCable.HasFactoryPlaybackName("Separatit Audio", $"Separatit Audio ({adapter})", adapter),
            "Only the standard playback endpoint with its factory name should be renamed.");
        var output = new Route(0, null, "cable", false, false, null, 0, -1, false, null, true);
        Check(output.HasMonitor, "Explicit cable output must send dry audio before separation.");
        return new { status = "passed", archiveSha256 = manifest.Sha256, verifiesAdapterIdentity = true, dryOutputEnabled = true };
    }

    private static object VerifyBalanced(string path)
    {
        var left = new float[Step];
        var right = new float[Step];
        var output = new float[Step * 8];
        var energy = new double[4];
        int latencyFrames;
        double pacedP95;
        long pacedStarved;
        // Keep exercising the S′ reference path on runners without a GPU.
        string backend = NativeAudio.DiscreteGpu() is null ? "cpu" : "gpu";
        IntPtr Open() => NativeAudio.OpenSeparator(path, backend);
        IntPtr engine = Open();
        try
        {
            latencyFrames = NativeAudio.sep_split_delay(engine);
            Check(latencyFrames is > 14000 and < 20000, "The expected Balanced latency is outside tolerance.");
            for (int block = 0; block < 20; ++block)
            {
                FillTone(left, right, block * Step);
                Check(NativeAudio.sep_split_process(engine, left, right, Step, output) == 0, "The Balanced engine returned an error.");
                WaitForOfflineStep(engine, block + 1);
                for (int i = 0; i < output.Length; ++i)
                {
                    Check(float.IsFinite(output[i]), "The model generated a non-finite sample.");
                    energy[i / (Step * 2)] += Math.Abs(output[i]);
                }
            }
            Check(energy.Sum() > .01, "The engine did not produce any separated audio.");
            pacedP95 = sep_split_p95_ms(engine);
            Check(NativeAudio.sep_split_p95_profile(engine, out var p) == 20, "Warm-up leaked into the live S′ profile.");
            double[] phases = [p.AnalysisMs, p.PrepareMs, p.ComputeMs, p.ReadbackMs, p.MasksMs, p.SynthesisMs, p.PublishMs];
            Check(phases.All(x => double.IsFinite(x) && x >= 0) && p.ComputeMs > 0 && p.SynthesisMs > 0 &&
                  Math.Abs(phases.Sum() - pacedP95) < .001 && p.TotalMs == pacedP95, "The S′ profile does not explain the measured P95 step.");
            pacedStarved = NativeAudio.sep_split_starved(engine);
            Check(NativeAudio.sep_split_reset(engine) == 0 && NativeAudio.sep_split_p95_profile(engine, out _) == 0,
                  "A stream reset retained the previous S′ timing profile.");
        }
        finally { NativeAudio.sep_split_close(engine); }

        engine = Open();
        try
        {
            var clock = Stopwatch.StartNew();
            for (int block = 0; block < 60; ++block)
            {
                FillTone(left, right, block * Step);
                Check(NativeAudio.sep_split_process(engine, left, right, Step, output) == 0, "Inference failed during the real-time trial.");
                var deadline = TimeSpan.FromSeconds((block + 1) * (double)Step / Rate);
                if (deadline > clock.Elapsed) Thread.Sleep(deadline - clock.Elapsed);
            }
            long realTimeStarved = NativeAudio.sep_split_starved(engine);
            long expectedFrames = 60 * Step - latencyFrames;
            return new
            {
                status = "passed", backend, latencyFrames, offlineP95Ms = Math.Round(pacedP95, 2), offlineStarvedFrames = pacedStarved,
                perStemSignal = energy, realTimeStarvedFrames = realTimeStarved,
                realTimeStarvedFraction = Math.Round((double)realTimeStarved / expectedFrames, 4),
                realTimeP95Ms = Math.Round(sep_split_p95_ms(engine), 2),
                realTimeStepsCompleted = sep_split_steps(engine),
                stepBudgetMs = 1000d * Step / Rate
            };
        }
        finally { NativeAudio.sep_split_close(engine); }
    }

    private static void WaitForOfflineStep(IntPtr engine, int expectedSteps)
    {
        var clock = Stopwatch.StartNew();
        while (sep_split_steps(engine) < expectedSteps)
        {
            if (clock.Elapsed >= TimeSpan.FromSeconds(45))
                throw new TimeoutException($"The offline inference worker did not complete step {expectedSteps} within 45 seconds.");
            Thread.Sleep(10);
        }
    }

    private static void FillTone(float[] left, float[] right, int start)
    {
        for (int i = 0; i < left.Length; ++i)
        {
            double time = (start + i) / (double)Rate;
            left[i] = (float)(.22 * Math.Sin(2 * Math.PI * 131 * time) + .10 * Math.Sin(2 * Math.PI * 440 * time));
            right[i] = (float)(.18 * Math.Sin(2 * Math.PI * 131 * time) + .12 * Math.Sin(2 * Math.PI * 554 * time));
        }
    }

    private static object VerifyLoopback()
    {
        var playerRoute = new Route(42, "cable", "speakers", true, false, null, 0, -1, false, null, false);
        Check(playerRoute.CaptureEndpoint(false) && !playerRoute.CaptureEndpoint(true) &&
              (playerRoute with { Process = 0 }).CaptureEndpoint(true) &&
              !(playerRoute with { IsolationEndpoint = null }).CaptureEndpoint(false),
            "Endpoint capture must cover system isolation and the pre-20348 player path.");
        using var enumerator = new MMDeviceEnumerator();
        int outputs = enumerator.EnumerateAudioEndPoints(DataFlow.Render, DeviceState.Active).Count;
        int inputs = enumerator.EnumerateAudioEndPoints(DataFlow.Capture, DeviceState.Active).Count;
        if (outputs == 0) return new { status = "unavailable", outputs, inputs, reason = "No active render endpoint on this VM." };
        var start = new ProcessStartInfo(Environment.ProcessPath!) { UseShellExecute = false };
        start.ArgumentList.Add("--tone");
        using var child = Process.Start(start) ?? throw new InvalidOperationException("Could not launch the tone generator.");
        var sample = new float[2048];
        double squared = 0;
        int reads = 0;
        using var endpoint = new CaptureStream(enumerator.GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia), true, -1);
        using var source = ProcessAudio.IsSupported ? new ProcessAudio((uint)child.Id) : null;
        double endpointSquared = 0;
        while (!child.HasExited && reads < 120)
        {
            endpoint.Source.Read(sample, 0, sample.Length);
            endpointSquared += sample.Sum(value => (double)value * value);
            if (source is not null)
            {
                source.Read(sample, 0, sample.Length);
                squared += sample.Sum(value => (double)value * value);
            }
            reads++;
            Thread.Sleep(28);
        }
        Check(child.WaitForExit(5000) && child.ExitCode == 0, "The tone process could not use the Windows output.");
        double Rms(double energy) => reads == 0 ? 0 : Math.Sqrt(energy / (reads * sample.Length));
        Check(Rms(endpointSquared) > .01, "The endpoint capture did not receive the audible tone.");
        if (source is not null) Check(Rms(squared) > .01, "The process capture did not receive the audible tone.");
        return new { status = "passed", outputs, inputs, endpointToneRms = Math.Round(Rms(endpointSquared), 5),
            processToneRms = source is null ? (double?)null : Math.Round(Rms(squared), 5) };
    }

    private static int PlayTone()
    {
        using var devices = new MMDeviceEnumerator();
        using var endpoint = devices.GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia);
        using var output = new WasapiOut(endpoint, AudioClientShareMode.Shared, true, 60);
        var signal = new SignalGenerator(48000, 2) { Frequency = 440, Gain = .30 };
        output.Init(new SampleToWaveProvider(signal));
        output.Play();
        Thread.Sleep(2500);
        output.Stop();
        return 0;
    }

    private static object VerifyStartup(string exe)
    {
        using var app = Process.Start(new ProcessStartInfo(Path.GetFullPath(exe)) { UseShellExecute = false })
            ?? throw new InvalidOperationException("Could not start packaged Separatit.");
        try
        {
            var timer = Stopwatch.StartNew();
            while (!app.HasExited && timer.Elapsed < TimeSpan.FromSeconds(20))
            {
                app.Refresh();
                var handle = app.MainWindowHandle;
                if (handle != IntPtr.Zero)
                {
                    var windowClass = new System.Text.StringBuilder(256);
                    GetClassName(handle, windowClass, windowClass.Capacity);
                    if (windowClass.ToString().StartsWith("HwndWrapper", StringComparison.Ordinal) &&
                        app.MainWindowTitle.Contains("Separatit", StringComparison.Ordinal))
                    {
                        using var again = Process.Start(new ProcessStartInfo(Path.GetFullPath(exe)) { UseShellExecute = false })
                            ?? throw new InvalidOperationException("Could not reopen the mixer.");
                        try
                        {
                            Check(again.WaitForExit(6000) && again.ExitCode == 0 && !app.HasExited,
                                "Opening Separatit twice must activate the existing mixer.");
                        }
                        finally { if (!again.HasExited) again.Kill(entireProcessTree: true); }
                        return new { status = "passed", title = app.MainWindowTitle, reopensExistingMixer = true };
                    }
                }
                Thread.Sleep(100);
            }
            throw new InvalidOperationException("The packaged mixer did not open its main WPF window.");
        }
        finally
        {
            if (!app.HasExited) { app.Kill(entireProcessTree: true); app.WaitForExit(); }
            if (HasLiveCableFixture)
            {
                var journal = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Separatit", "settings.system-playback.json");
                new SystemPlayback(journal).Restore();
            }
        }
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetClassName(IntPtr hwnd, System.Text.StringBuilder name, int length);

    private static object VerifyWindow(string output)
    {
        _ = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
        string settings = Path.Combine(Path.GetFullPath(output), Guid.NewGuid().ToString("N"), "settings.json");
        var window = new MixerWindow(settings);
        var defaults = HasLiveCableFixture ? ReadPlaybackDefaults() : null;
        bool closed = false;
        window.Closed += (_, _) => closed = true;
        try
        {
            window.Show();
            var separation = window.SeparateButton;
            Check(SpinWait.SpinUntil(() =>
            {
                window.Dispatcher.Invoke(() => { }, DispatcherPriority.ApplicationIdle);
                return separation.IsEnabled;
            }, 5000), "The startup audio route did not finish.");
            window.UpdateLayout();
            Check(window.IsLoaded && window.Title == "Separatit", "The native window did not load.");
            var tracks = window.FindName("Tracks") as StackPanel;
            Check(tracks?.Children.OfType<Grid>().Count(item => item.IsVisible) == 4, "Four stem rows must be visible at startup.");
            var recordButton = (Button)window.FindName("RecordButton");
            var jamButton = (Button)window.FindName("JamButton");
            Check(recordButton is { IsVisible: true, IsEnabled: true, Content: System.Windows.Shapes.Path { Data: not null } } &&
                  AutomationProperties.GetName(recordButton) == window.Text("recordOutput"),
                "Practice recording must have an accessible icon and start without a selected input.");
            var recordEdge = recordButton.TranslatePoint(new Point(recordButton.ActualWidth, recordButton.ActualHeight / 2), window);
            var jamEdge = jamButton.TranslatePoint(new Point(0, jamButton.ActualHeight / 2), window);
            Check(Math.Abs(jamEdge.X - recordEdge.X - 6) < 1 && Math.Abs(jamEdge.Y - recordEdge.Y) < 1,
                "The record icon must sit just to the left of Sing/Jam.");
            Check(window.FindName("SeparateButton") is System.Windows.Controls.Primitives.ToggleButton &&
                  window.FindName("SourceTitle") is TextBlock && window.FindName("SourceButton") is null &&
                  window.FindName("OutputButton") is Button &&
                  window.FindName("JamButton") is Button, "One or more primary controls are missing.");
            if (defaults is not null)
            {
                var connected = ReadPlaybackDefaults();
                Check(connected[0] == connected[1] && connected[0].Cable && connected[2] == defaults[2] &&
                      Equals(window.OutputButton.Content, defaults[1].Name),
                    "Startup must switch Windows to CABLE Input and keep the previous playback device inside Separatit.");
            }
            VerifyMixerInteractions(window, output, settings, !Equals(window.OutputButton.Content, window.Text("defaultOutput")));
            var image = Picture(window, Path.Combine(output, "mixer-window.png"));
            var outputButton = (Button)window.FindName("OutputButton");
            outputButton.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            var routing = outputButton.ContextMenu.Items.OfType<MenuItem>().Single(item => item.HasItems);
            var entries = routing.Items.OfType<MenuItem>().Select(item => item.Header?.ToString()).ToArray();
            outputButton.ContextMenu.IsOpen = false;
            Check(entries.Contains(window.Text("installCable")) ^ entries.Contains(window.Text("cableOutput")),
                "The Output menu must offer either cable installation or cable output.");
            Check(entries.Contains(window.Text("cableSupport")), "The VB-Audio license entry is missing from audio routing.");
            return new { status = "passed", size = new[] { image.PixelWidth, image.PixelHeight }, outputMenu = entries };
        }
        finally
        {
            window.RequestQuit();
            Check(SpinWait.SpinUntil(() =>
            {
                window.Dispatcher.Invoke(() => { }, DispatcherPriority.ApplicationIdle);
                return closed;
            }, 5000), "The mixer did not finish quitting.");
            if (defaults is not null)
                Check(ReadPlaybackDefaults().SequenceEqual(defaults), "Quitting did not restore the previous Windows output.");
        }
    }

    private static void Check(bool passed, string message)
    {
        if (!passed) throw new InvalidOperationException(message);
    }

    [DllImport(Library, CallingConvention = CallingConvention.Cdecl)] private static extern long sep_split_steps(IntPtr stream);
    [DllImport(Library, CallingConvention = CallingConvention.Cdecl)] private static extern double sep_split_p95_ms(IntPtr stream);
}
