using System.Collections.Concurrent;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using NAudio.CoreAudioApi;
using NAudio.Dsp;
using NAudio.Midi;
using NAudio.Wave;
using NAudio.Wave.SampleProviders;

namespace Separatit;

internal record Route(uint Process, string? IsolationEndpoint, string? Output, bool Separate,
    bool Jam, string? Input, int InputChannel, int MidiDevice, bool ComputerKeys, VstInstrument? Instrument, bool SendToCable,
    bool SynthDrums = false, EngineMode Engine = EngineMode.Automatic, bool RedirectPlayer = false,
    SeparationTier Tier = SeparationTier.Automatic, bool RecordInputOnly = false)
{
    internal bool HardwareMonitoredInput => RecordInputOnly && Jam && Input is not null && !SendToCable;
    internal bool HasMonitor => IsolationEndpoint is not null || SendToCable;
    internal bool RendersAudio => Separate || HasMonitor ||
        (Jam && (Input is not null || ComputerKeys || MidiDevice >= 0));
    internal bool CaptureEndpoint(bool processLoopback) =>
        IsolationEndpoint is not null && (Process == 0 || !processLoopback);
}

internal sealed class SeparationOverload(string device, double missingMs, double p95, double budget) : IOException
{
    internal string Describe(Labels labels) => labels.Get("separationOverload", device, missingMs, p95, budget);
}

internal sealed class SeparationHealth
{
    internal long NextCheck { get; private set; } = AudioMixer.Rate * 3;
    internal long MissingFrames { get; private set; }
    private long? previousTotal;
    private long previousGap;

    // Establish a baseline after startup. A single stall gets a full interval to recover.
    internal bool Overloaded(long total)
    {
        long gap = previousTotal.HasValue ? total - previousTotal.Value : 0;
        bool sustained = gap > AudioMixer.Rate / 2 && previousGap > AudioMixer.Rate / 2;
        MissingFrames = previousGap + gap;
        previousGap = gap;
        previousTotal = total;
        NextCheck += AudioMixer.Rate;
        return sustained;
    }
}

internal sealed class AudioMixer(PlayerRouting playerRouting) : IDisposable
{
    internal const int Rate = 48000;
    internal static readonly WaveFormat MixFormat = WaveFormat.CreateIeeeFloatWaveFormat(Rate, 2);
    internal static readonly string[] Names = ["Vocals", "Bass", "Drums", "Other", "Sing/Jam"];
    internal const int FramesPerBlock = 256;
    private const int Block = FramesPerBlock;
    private readonly int[] volumes = [100, 100, 100, 100, 100];
    private readonly int[] muted = new int[5];
    private int masterVolume = 100;
    private readonly float[] peaks = new float[5];
    private float inputPeak;
    private long missedFrames;
    private double stepP95, stepBudget;
    internal DiagnosticLog Diagnostics { get; } = new();
    internal string DiagnosticPlayback => !SeparationRunning ? "Separation: off" :
        FormattableString.Invariant($"Playback: separating, missed_frames={Volatile.Read(ref missedFrames)}, p95_ms={Volatile.Read(ref stepP95):F1}, budget_ms={Volatile.Read(ref stepBudget):F1}");
    private readonly ConcurrentQueue<uint> midi = new();
    private readonly SemaphoreSlim changes = new(1);
    private CancellationTokenSource? cancellation;
    private Task? worker;
    private Route? applied;
    private OutputRecording? recording;
    private TaskCompletionSource? monitorFadeOut;

    private readonly PreparedSeparator models = new();
    internal volatile bool SeparationRunning;
    private long lastInputTick = long.MinValue;
    internal bool ReceivingSound => Volatile.Read(ref lastInputTick) >= Environment.TickCount64 - 1400;
    internal Task Preload(EngineMode mode, SeparationTier tier) => models.Preload(mode, tier);

    internal event Action<Route, Exception>? Failed;
    internal event Action<OutputRecording>? RecordingInterrupted;
    internal string? ActiveDevice { get; private set; }
    internal int LatencyMilliseconds { get; private set; }

    internal void SetTrack(int index, int volume, bool mute)
    {
        Volatile.Write(ref volumes[index], Math.Clamp(volume, 0, 150));
        Volatile.Write(ref muted[index], mute ? 1 : 0);
    }

    internal float Peak(int index) => Volatile.Read(ref peaks[index]);
    internal float TakeInputPeak() => Interlocked.Exchange(ref inputPeak, 0);
    internal void SetMaster(int volume, bool muted) => Volatile.Write(ref masterVolume, muted ? 0 : Math.Clamp(volume, 0, 100));
    internal void Note(int note, int velocity) =>
        midi.Enqueue(((uint)(velocity == 0 ? 0x80 : 0x90) << 16) | ((uint)note << 8) | (uint)velocity);
    internal void Midi(uint message) => midi.Enqueue(message);

    // Keep the highest block peak until the light samples it, including short transients between UI ticks.
    private void RecordInputPeak(float peak)
    {
        if (!float.IsFinite(peak)) return;
        float previous = Volatile.Read(ref inputPeak);
        while (peak > previous)
        {
            float observed = Interlocked.CompareExchange(ref inputPeak, peak, previous);
            if (observed == previous) return;
            previous = observed;
        }
    }

    internal async Task<OutputRecording> StartRecording(Route route)
    {
        if (Volatile.Read(ref recording) is not null)
            throw new InvalidOperationException("A practice recording is already active.");
        var take = new OutputRecording();
        Volatile.Write(ref recording, take);
        try
        {
            await Configure(route);
            return take;
        }
        catch
        {
            try
            {
                if (await FinishRecording(take) is { } failed) RecordingTake.TryDelete(failed.Path);
            }
            catch (Exception error) { Debug.WriteLine(error); }
            throw;
        }
    }

    internal Task<RecordingTake?> FinishRecording(OutputRecording take)
    {
        Interlocked.CompareExchange(ref recording, null, take);
        return take.Finish();
    }

    private void InterruptRecording(OutputRecording? take)
    {
        if (take?.Stop() == true) RecordingInterrupted?.Invoke(take);
    }

    private void RecordSamples(ReadOnlySpan<float> samples, bool splitVirtualTracks)
    {
        if (Volatile.Read(ref recording) is { } take && !take.Append(samples, splitVirtualTracks))
            InterruptRecording(take);
    }

    internal async Task Configure(Route route)
    {
        await changes.WaitAsync();
        try
        {
            if (route.RendersAudio && worker is { IsCompleted: false } && applied is not null &&
                route == (applied with { Engine = route.Engine, Tier = route.Tier }) &&
                (!route.Separate ||
                 await Task.Run(() => SameSeparator(route, applied))))
            {
                applied = route;
                return;
            }
            bool reconnecting = route.Separate && SeparationRunning;
            bool changingModel = reconnecting && (route.Engine != applied?.Engine || route.Tier != applied?.Tier);
            if (changingModel && applied?.SendToCable == false)
            {
                var fade = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
                Volatile.Write(ref monitorFadeOut, fade);
                await Task.WhenAny(fade.Task, Task.Delay(65));
            }
            await StopRoute();
            Volatile.Write(ref monitorFadeOut, null);
            applied = route;
            var idleTake = route.RendersAudio ? null : Volatile.Read(ref recording);
            if (!route.RendersAudio && idleTake is null) return;
            cancellation = new CancellationTokenSource();
            var ready = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
            var token = cancellation.Token;
            worker = Task.Factory.StartNew(() =>
            {
                if (idleTake is null) Run(route, !reconnecting || changingModel, token, ready);
                else RunSilentRecording(idleTake, token, ready);
            }, token, TaskCreationOptions.LongRunning, TaskScheduler.Default);
            await ready.Task;
        }
        finally { changes.Release(); }
    }

    private static bool SameSeparator(Route next, Route current)
    {
        if (next.Engine == current.Engine && next.Tier == current.Tier) return true;
        var mode = NativeAudio.RoutingMode(next.Engine);
        return mode == NativeAudio.RoutingMode(current.Engine) &&
            (mode == EngineMode.Cpu || next.Tier == current.Tier);
    }

    private void RunSilentRecording(OutputRecording take, CancellationToken token, TaskCompletionSource ready)
    {
        var silence = new float[Block * 2];
        var clock = Stopwatch.StartNew();
        long elapsedFrames = 0;
        while (!token.IsCancellationRequested && ReferenceEquals(Volatile.Read(ref recording), take))
        {
            if (elapsedFrames > clock.Elapsed.TotalSeconds * Rate)
            {
                token.WaitHandle.WaitOne(3);
                continue;
            }
            if (!take.Append(silence, splitVirtualTracks: false)) { InterruptRecording(take); break; }
            elapsedFrames += Block;
            ready.TrySetResult();
        }
        ready.TrySetResult();
    }

    private async Task StopRoute()
    {
        cancellation?.Cancel();
        if (worker is not null)
        {
            try { await worker; } catch (OperationCanceledException) { }
        }
        cancellation?.Dispose();
        cancellation = null;
        worker = null;
        midi.Clear();
        Volatile.Write(ref lastInputTick, long.MinValue);
        Array.Clear(peaks);
    }

    private void Run(Route route, bool playConnectionCue, CancellationToken cancellationToken, TaskCompletionSource ready)
    {
        IntPtr split = IntPtr.Zero;
        IntPtr cue = IntPtr.Zero;
        IntPtr afc = IntPtr.Zero;
        IntPtr drums = IntPtr.Zero;
        var initialized = CoInitializeEx(IntPtr.Zero, 0) >= 0;
        try
        {
            using var devices = new MMDeviceEnumerator();
            if (route.SendToCable && route.Output is { } cable && VBCable.SendConflicts(devices, cable, route.IsolationEndpoint))
                throw new InvalidOperationException("Use speakers as the Windows default and free VB-CABLE from Audio routing before sending the mix to it.");
            bool processLoopback = ProcessAudio.IsSupported;
            if (route.Separate)
            {
                string capture = route.CaptureEndpoint(processLoopback) ? "virtual_audio" : "process_loopback";
                string destination = route.SendToCable ? "virtual_audio" : route.Output is null ? "default" : "selected";
                Diagnostics.Record($"route requested, engine={route.Engine}, tier={route.Tier}, capture={capture}, output={destination}");
                Volatile.Write(ref missedFrames, 0);
                Volatile.Write(ref stepP95, 0);
                Volatile.Write(ref stepBudget, 0);
            }
            if (!processLoopback && route.Separate && route.IsolationEndpoint is null)
                throw new PlayerRoutingException("olderWindowsCapture");
            using var virtualSource = route.CaptureEndpoint(processLoopback)
                ? new CapturedInput(devices.GetDevice(route.IsolationEndpoint!), true, -1) : null;
            using var input = route.Jam && route.Input is not null
                ? new CapturedInput(devices.GetDevice(route.Input), false, route.InputChannel) : null;
            using var keyboard = route.Jam && route.MidiDevice >= 0 ? new MidiIn(route.MidiDevice) : null;
            if (route.Jam && (route.ComputerKeys || keyboard is not null) && route.SynthDrums)
            {
                drums = NativeAudio.sep_drums_open(Rate);
                if (drums == IntPtr.Zero) throw new InvalidOperationException("Could not open the synth drum kit.");
            }
            if (keyboard is not null)
            {
                keyboard.MessageReceived += (_, e) =>
                {
                    uint message = (uint)e.RawMessage;
                    uint status = message & 0xFF;
                    if (status >= 0x80 && status < 0xF0)
                        midi.Enqueue(status << 16 | (message & 0xFF00) | ((message >> 16) & 0xFF));
                };
                keyboard.Start();
            }
            if (route.Separate)
            {
                split = models.Acquire(route.Engine, route.Tier);
                ActiveDevice = NativeAudio.DeviceLabel(split);
                LatencyMilliseconds = (int)Math.Round(NativeAudio.sep_split_delay(split) * 1000d / Rate);
            }
            if (cancellationToken.IsCancellationRequested) { ready.TrySetCanceled(cancellationToken); return; }
            using var device = route.Jam || route.HasMonitor
                ? route.Output is null ? devices.GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia) : devices.GetDevice(route.Output)
                : null;
            if (device is not null && (device.ID == route.IsolationEndpoint || VBCable.IsSameCable(devices, device, route.IsolationEndpoint)))
                throw new InvalidOperationException("Choose a different monitor output to prevent an audio loop.");
            using var output = device is null ? null : new WasapiOut(device, AudioClientShareMode.Shared, true, 25);
            if (playConnectionCue && split != IntPtr.Zero && device is not null && !route.SendToCable && !VBCable.IsBasicAdapter(device))
                cue = NativeAudio.sep_connection_cue_open(NativeAudio.sep_split_delay(split));
            bool twoTrack = false;
            RenderBuffer? playback = null;
            if (output is not null && device is not null)
            {
                bool monoEndpoint = device.AudioClient.MixFormat.Channels == 1;
                twoTrack = route.SendToCable && !monoEndpoint;
                playback = new RenderBuffer(route.HardwareMonitoredInput,
                    (samples, offset, count) => RecordSamples(samples.AsSpan(offset, count), twoTrack));
                ISampleProvider provider = playback;
                if (monoEndpoint)
                    provider = new StereoToMonoSampleProvider(playback) { LeftVolume = .5f, RightVolume = .5f };
                output.Init(new SampleToWaveProvider(provider));
                if (input is { UsesVirtualCable: false } && !route.ComputerKeys && route.MidiDevice < 0 &&
                    !route.HardwareMonitoredInput && !route.SendToCable && !VBCable.IsBasicAdapter(device))
                    afc = NativeAudio.sep_afc_open(Rate, monoEndpoint ? 0 : 1);
            }
            using var player = route.Process != 0 && route.IsolationEndpoint is { } isolated && !route.SendToCable
                ? new PlayerRouting.MonitorRoute(playerRouting, route.Process, isolated, route.RedirectPlayer) : null;
            player?.WaitUntilReady(cancellationToken);
            using var process = processLoopback && route.HasMonitor && virtualSource is null
                ? new ProcessAudio(route.Process) : null;
            ISampleProvider? backing = process is null ? virtualSource?.Source : AtMixRate(process);
            Exception? playbackError = null;
            void OutputStopped(object? sender, StoppedEventArgs e) =>
                Volatile.Write(ref playbackError, e.Exception ?? new PlayerRoutingException("noOutput"));
            if (output is not null) output.PlaybackStopped += OutputStopped;
            try
            {
                output?.Play();
                if (split != IntPtr.Zero)
                {
                    var model = ActiveDevice == "CPU · SCNet" ? "SCNet" : "SPrime-v2";
                    Diagnostics.Record($"route started, model={model}, device={ActiveDevice}, latency_ms={LatencyMilliseconds}");
                }
                SeparationRunning = split != IntPtr.Zero;
                ready.TrySetResult();
                Mix(route, split, cue, afc, drums, backing, input?.Source, playback, twoTrack, player,
                    () => Volatile.Read(ref playbackError), cancellationToken);
            }
            finally
            {
                if (output is not null) { output.PlaybackStopped -= OutputStopped; output.Stop(); }
            }
        }
        catch (Exception error)
        {
            if (!cancellationToken.IsCancellationRequested)
                Diagnostics.Record($"route failed, reason={error.GetType().Name}, code=0x{error.HResult:X8}");
            if (!ready.TrySetException(error) && !cancellationToken.IsCancellationRequested)
                Failed?.Invoke(route, error);
        }
        finally
        {
            Volatile.Write(ref inputPeak, 0);
            SeparationRunning = false;
            if (!cancellationToken.IsCancellationRequested) InterruptRecording(Volatile.Read(ref recording));
            ActiveDevice = null;
            if (cue != IntPtr.Zero) NativeAudio.sep_connection_cue_close(cue);
            if (afc != IntPtr.Zero) NativeAudio.sep_afc_close(afc);
            if (drums != IntPtr.Zero) NativeAudio.sep_drums_close(drums);
            if (split != IntPtr.Zero)
            {
                Diagnostics.Record(FormattableString.Invariant(
                    $"route stopped, missed_frames={Volatile.Read(ref missedFrames)}, p95_ms={Volatile.Read(ref stepP95):F1}, budget_ms={Volatile.Read(ref stepBudget):F1}"));
                models.Release();
            }
            if (initialized) CoUninitialize();
        }
    }

    private static readonly float StemTrim = MathF.Pow(10, -2f / 20);

    private void Mix(Route route, IntPtr split, IntPtr cue, IntPtr afc, IntPtr drums, ISampleProvider? backing,
        ISampleProvider? input, RenderBuffer? playback, bool twoTrack, PlayerRouting.MonitorRoute? player,
        Func<Exception?> playbackError, CancellationToken token)
    {
        var dry = new float[Block * 2];
        var left = new float[Block];
        var right = new float[Block];
        var stems = new float[Block * 8];
        var cueOutput = cue == IntPtr.Zero ? [] : new float[Block * 2];
        bool cueRunning = cue != IntPtr.Zero;
        const int fadeLength = Rate * 12 / 1000;
        int fadeRemaining = fadeLength;
        var jam = new float[Block * 2];
        var mix = new float[Block * 2];
        var recordMix = route.HardwareMonitoredInput ? new float[Block * 2] : null;
        var gain = new float[5];
        var masterEnvelope = new float[Block];
        float master = Volatile.Read(ref masterVolume) / 100f;
        var target = new float[5];
        var peak = new float[5];
        var voice = new Piano();
        var messages = new uint[256];
        var instrumentLeft = new float[Block];
        var instrumentRight = new float[Block];
        var instrument = route.Jam && (route.ComputerKeys || route.MidiDevice >= 0) ? route.Instrument : null;
        bool bufferedInstrument = instrument is not null || drums != IntPtr.Zero;
        var bassLeft = BiQuadFilter.LowPassFilter(Rate, 700, .7071f);
        var bassRight = BiQuadFilter.LowPassFilter(Rate, 700, .7071f);
        var clock = Stopwatch.StartNew();
        long elapsedFrames = 0;
        var health = new SeparationHealth();
        while (!token.IsCancellationRequested)
        {
            player?.Check();
            if (playbackError() is { } error) throw error;
            bool bufferReady = playback is not null
                ? playback.QueuedFrames < Block * 4
                : elapsedFrames < clock.Elapsed.TotalSeconds * Rate;
            if (!bufferReady) { token.WaitHandle.WaitOne(2); continue; }
            elapsedFrames += Block;
            Array.Clear(mix);
            Array.Clear(jam);
            for (var i = 0; i < target.Length; i++)
                target[i] = Volatile.Read(ref muted[i]) == 1 ? 0 : Volatile.Read(ref volumes[i]) / 100f;
            if (backing is not null) backing.Read(dry, 0, dry.Length);
            if (player is { CanPlay: false }) Array.Clear(dry);
            float masterTarget = Volatile.Read(ref masterVolume) / 100f;
            bool useCue = false;
            if (split != IntPtr.Zero)
            {
                float signal = 0;
                for (var frame = 0; frame < Block; frame++)
                {
                    left[frame] = dry[frame * 2];
                    right[frame] = dry[frame * 2 + 1];
                    signal = Math.Max(signal, Math.Max(Math.Abs(left[frame]), Math.Abs(right[frame])));
                }
                if (signal > .0001f) Volatile.Write(ref lastInputTick, Environment.TickCount64);
                RecordInputPeak(signal);
                if (NativeAudio.sep_split_process(split, left, right, Block, stems) < 0)
                    throw new IOException($"{ActiveDevice} — {NativeAudio.StreamError(split)}");
                if (cueRunning)
                {
                    int result = NativeAudio.sep_connection_cue_render(cue, Block, 1, cueOutput);
                    useCue = result > 0;
                    cueRunning = result >= 0;
                }
                if (elapsedFrames >= health.NextCheck)
                {
                    long missed = NativeAudio.sep_split_starved(split);
                    double p95 = NativeAudio.sep_split_p95_ms(split);
                    double budget = NativeAudio.sep_split_step_audio_ms(split);
                    Volatile.Write(ref missedFrames, missed);
                    Volatile.Write(ref stepP95, p95);
                    Volatile.Write(ref stepBudget, budget);
                    if (health.Overloaded(missed))
                        throw new SeparationOverload(ActiveDevice!, health.MissingFrames * 1000d / Rate, p95, budget);
                }
            }
            if (split == IntPtr.Zero && route.HasMonitor) Array.Copy(dry, mix, dry.Length);
            Array.Clear(peak);
            int micFrames = (input?.Read(jam, 0, jam.Length) ?? 0) / 2;
            int eventCount = 0;
            while (eventCount < messages.Length && midi.TryDequeue(out var message)) messages[eventCount++] = message;
            if (instrument is not null) instrument.Process(messages, eventCount, instrumentLeft, instrumentRight, Block);
            else if (drums != IntPtr.Zero) NativeAudio.sep_drums_render(drums, messages, eventCount, instrumentLeft, instrumentRight, Block);
            else if (route.Jam && (route.ComputerKeys || route.MidiDevice >= 0))
                for (var i = 0; i < eventCount; i++)
                {
                    var command = (messages[i] >> 16) & 0xF0;
                    voice.Midi(command, (int)((messages[i] >> 8) & 127), (int)(messages[i] & 127));
                }
            for (var frame = 0; frame < Block; frame++)
            {
                var index = frame * 2;
                masterEnvelope[frame] = Ramp(ref master, masterTarget);
                if (split != IntPtr.Zero)
                {
                    for (var track = 0; track < 4; track++)
                    {
                        var channel = track * 2 * Block + frame;
                        var l = stems[channel];
                        var r = stems[channel + Block];
                        if (track == 1) { l = bassLeft.Transform(l); r = bassRight.Transform(r); }
                        var level = Ramp(ref gain[track], target[track]) * StemTrim;
                        mix[index] += l * level;
                        mix[index + 1] += r * level;
                        peak[track] = Math.Max(peak[track], Math.Max(Math.Abs(l), Math.Abs(r)) * level);
                    }
                }
                if (useCue)
                {
                    mix[index] = mix[index] * cueOutput[frame] + cueOutput[Block + frame];
                    mix[index + 1] = mix[index + 1] * cueOutput[frame] + cueOutput[Block + frame];
                }

                if (afc != IntPtr.Zero) continue; // The native mixer adds the mic, clips, and saves the speaker reference.
                float jamLeft = 0, jamRight = 0;
                if (route.Jam)
                {
                    var note = bufferedInstrument ? 0 : voice.Sample();
                    var level = Ramp(ref gain[4], target[4]);
                    jamLeft = (jam[index] + (bufferedInstrument ? instrumentLeft[frame] : note)) * level;
                    jamRight = (jam[index + 1] + (bufferedInstrument ? instrumentRight[frame] : note)) * level;
                    peak[4] = Math.Max(peak[4], Math.Max(Math.Abs(jamLeft), Math.Abs(jamRight)));
                }
                if (recordMix is not null)
                {
                    recordMix[index] = mix[index];
                    recordMix[index + 1] = mix[index + 1];
                    MixOutputFrame(ref recordMix[index], ref recordMix[index + 1], jamLeft, jamRight, false, true, master);
                    jamLeft = jamRight = 0;
                }
                MixOutputFrame(ref mix[index], ref mix[index + 1], jamLeft, jamRight, twoTrack, input is not null, master);
            }
            if (afc != IntPtr.Zero)
                peak[4] = NativeAudio.sep_afc_mix_master(afc, jam, micFrames, mix, Block, ref gain[4], target[4], masterEnvelope);
            for (var i = 0; i < peak.Length; i++)
                Volatile.Write(ref peaks[i], Math.Max(peak[i], Volatile.Read(ref peaks[i]) * .90f));

            if (playback is not null)
            {
                var fade = Volatile.Read(ref monitorFadeOut);
                if (fade is not null)
                {
                    for (int frame = 0; frame < Block; frame++)
                    {
                        fadeRemaining = Math.Max(0, fadeRemaining - 1);
                        float scale = (float)fadeRemaining / fadeLength;
                        mix[2 * frame] *= scale;
                        mix[2 * frame + 1] *= scale;
                        if (recordMix is not null)
                        {
                            recordMix[2 * frame] *= scale;
                            recordMix[2 * frame + 1] *= scale;
                        }
                    }
                }
                playback.Write(mix, recordMix);
                if (fadeRemaining == 0) fade?.TrySetResult();
            }
            else RecordSamples(recordMix ?? mix, twoTrack);
        }
    }

    internal static void MixOutputFrame(ref float left, ref float right, float jamLeft, float jamRight, bool twoTrack, bool microphone, float master = 1)
    {
        if (twoTrack)
        {
            float backing = (left + right) * .5f;
            float live = (jamLeft + jamRight) * .5f;
            left = Math.Clamp((microphone ? backing : backing + live) * master, -1, 1);
            right = microphone ? Math.Clamp(live * master, -1, 1) : 0;
            return;
        }
        left = Math.Clamp((left + jamLeft) * master, -1, 1);
        right = Math.Clamp((right + jamRight) * master, -1, 1);
    }

    private static float Ramp(ref float current, float target) =>
        current += Math.Clamp(target - current, -1f / (Rate * .004f), 1f / (Rate * .004f));

    internal static ISampleProvider AtMixRate(ISampleProvider source) =>
        source.WaveFormat.SampleRate == Rate ? source : new WdlResamplingSampleProvider(source, Rate);

    public void Dispose()
    {
        var abandoned = Interlocked.Exchange(ref recording, null);
        cancellation?.Cancel();
        try { worker?.GetAwaiter().GetResult(); } catch (OperationCanceledException) { }
        cancellation?.Dispose();
        if (abandoned is not null)
        {
            try
            {
                if (abandoned.Finish().GetAwaiter().GetResult() is { } take) RecordingTake.TryDelete(take.Path);
            }
            catch (Exception error) { Debug.WriteLine(error); }
        }
        changes.Dispose();
        models.Dispose();
    }

    [DllImport("ole32.dll")] private static extern int CoInitializeEx(IntPtr reserved, int mode);
    [DllImport("ole32.dll")] private static extern void CoUninitialize();
}

internal sealed class CapturedInput : IDisposable
{
    private readonly MMDevice device;
    private readonly WasapiCapture capture;
    internal ISampleProvider Source { get; }
    internal bool UsesVirtualCable { get; }

    internal CapturedInput(MMDevice device, bool loopback, int channel)
    {
        this.device = device;
        capture = loopback ? new WasapiLoopbackCapture(device) : new WasapiCapture(device, true, 18);
        try
        {
            UsesVirtualCable = !loopback && VBCable.IsBasicAdapter(device);
            var format = capture.WaveFormat;
            // Capture and render clocks can drift. Keep recent data and refill
            // after starvation so the same gap is not repeated once per packet.
            var buffer = new CaptureBuffer(format, capacityMs: loopback ? 120 : 60, refillMs: loopback ? 24 : 12);
            capture.DataAvailable += (_, e) => buffer.Write(e.Buffer, e.BytesRecorded);
            var stereo = new SelectChannels(buffer.ToSampleProvider(), channel);
            var continuous = new ContinuousCapture(buffer, stereo, format.SampleRate != AudioMixer.Rate);
            Source = AudioMixer.AtMixRate(continuous);
            capture.StartRecording();
        }
        catch
        {
            capture.Dispose();
            device.Dispose();
            throw;
        }
    }

    public void Dispose()
    {
        capture.StopRecording();
        capture.Dispose();
        device.Dispose();
    }
}

internal sealed class SelectChannels(ISampleProvider source, int channel) : ISampleProvider
{
    private float[] samples = new float[4096];
    public WaveFormat WaveFormat { get; } = WaveFormat.CreateIeeeFloatWaveFormat(source.WaveFormat.SampleRate, 2);

    public int Read(float[] buffer, int offset, int count)
    {
        int channels = source.WaveFormat.Channels;
        int requested = count / 2 * channels;
        if (requested > samples.Length) samples = new float[requested];
        int frames = source.Read(samples, 0, requested) / channels;
        int left = Math.Clamp(channel, 0, channels - 1);
        int right = channel < 0 && channels > 1 ? 1 : left;
        for (var i = 0; i < frames; i++)
        {
            buffer[offset + i * 2] = samples[i * channels + left];
            buffer[offset + i * 2 + 1] = samples[i * channels + right];
        }
        return frames * 2;
    }
}

internal sealed class Piano
{
    private readonly float[] amplitude = new float[128];
    private readonly float[] release = Enumerable.Repeat(1f, 128).ToArray();
    private readonly double[] phase = new double[128];
    private readonly double[] step = Enumerable.Range(0, 128)
        .Select(note => 2 * Math.PI * 440 * Math.Pow(2, (note - 69) / 12d) / AudioMixer.Rate).ToArray();
    private double bend = 1, modulationPhase;
    private int modulation;

    internal void Midi(uint command, int first, int second)
    {
        if (command is 0x80 or 0x90) Note(first, command == 0x90 ? second : 0);
        else if (command == 0xE0) bend = Math.Pow(2, ((second * 128 + first) / 8192d - 1) / 6);
        else if (command == 0xB0 && first == 1) modulation = second;
    }

    internal void Note(int note, int velocity)
    {
        if (note is < 0 or >= 128) return;
        if (velocity == 0) { release[note] = .9977f; return; }
        release[note] = .99995f;
        amplitude[note] = .14f * velocity / 127f;
        phase[note] = 0;
    }

    internal float Sample()
    {
        float sample = 0;
        var shift = bend;
        if (modulation > 0)
        {
            shift *= 1 + Math.Sin(modulationPhase) * (.025 * modulation / 127);
            modulationPhase = (modulationPhase + 2 * Math.PI * 5 / AudioMixer.Rate) % (2 * Math.PI);
        }
        for (int note = 0; note < amplitude.Length; note++)
        {
            if (amplitude[note] < .00015f) continue;
            var tone = phase[note];
            sample += amplitude[note] * (float)(Math.Sin(tone) + .22 * Math.Sin(tone * 2) + .09 * Math.Sin(tone * 3));
            phase[note] = (tone + step[note] * shift) % (2 * Math.PI);
            amplitude[note] *= release[note];
        }
        return sample;
    }
}
