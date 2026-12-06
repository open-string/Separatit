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
    bool Record, bool Jam, string? Input, int InputChannel, int MidiDevice, bool ComputerKeys, VstInstrument? Instrument, bool SendToCable)
{
    internal bool HasBacking => Record || HasMonitor;
    internal bool HasMonitor => IsolationEndpoint is not null || SendToCable;
}

internal sealed class AudioMixer : IDisposable
{
    internal const int Rate = 48000;
    internal static readonly WaveFormat MixFormat = WaveFormat.CreateIeeeFloatWaveFormat(Rate, 2);
    internal static readonly string[] Names = ["Vocals", "Bass", "Drums", "Other", "Jam Track"];
    internal const int FramesPerBlock = 256;
    private const int Block = FramesPerBlock;
    private readonly int[] volumes = [100, 100, 100, 100, 100];
    private readonly int[] muted = new int[5];
    private readonly float[] peaks = new float[5];
    private readonly ConcurrentQueue<uint> midi = new();
    private readonly SemaphoreSlim changes = new(1);
    private readonly object recordingGate = new();
    private CancellationTokenSource? cancellation;
    private Task? worker;
    private Route? applied;
    private Recording? take;

    internal event Action<string>? Failed;
    internal int LatencyMilliseconds { get; private set; }

    internal void SetTrack(int index, int volume, bool mute)
    {
        Volatile.Write(ref volumes[index], Math.Clamp(volume, 0, 150));
        Volatile.Write(ref muted[index], mute ? 1 : 0);
    }

    internal float Peak(int index) => Volatile.Read(ref peaks[index]);
    internal void Note(int note, int velocity) =>
        midi.Enqueue(((uint)(velocity == 0 ? 0x80 : 0x90) << 16) | ((uint)note << 8) | (uint)velocity);
    internal void Midi(uint message) => midi.Enqueue(message);

    internal async Task Configure(Route route)
    {
        await changes.WaitAsync();
        try
        {
            if (route == applied && worker is { IsCompleted: false }) return;
            await StopRoute();
            applied = route;
            if (!route.Separate && !route.HasBacking && !route.Jam) return;
            cancellation = new CancellationTokenSource();
            var ready = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
            var token = cancellation.Token;
            worker = Task.Factory.StartNew(() => Run(route, token, ready), token, TaskCreationOptions.LongRunning, TaskScheduler.Default);
            await ready.Task;
        }
        finally { changes.Release(); }
    }

    internal void BeginTake(bool mono)
    {
        lock (recordingGate) take ??= new Recording(mono);
    }

    internal Recording? EndTake()
    {
        lock (recordingGate)
        {
            var result = take;
            take = null;
            result?.Close();
            return result;
        }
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
        Array.Clear(peaks);
    }

    private void Run(Route route, CancellationToken cancellationToken, TaskCompletionSource ready)
    {
        IntPtr split = IntPtr.Zero;
        var initialized = CoInitializeEx(IntPtr.Zero, 0) >= 0;
        try
        {
            using var devices = new MMDeviceEnumerator();
            if (route.SendToCable && route.Output is { } cable && VBCable.SendConflicts(devices, cable, route.IsolationEndpoint))
                throw new InvalidOperationException("Use speakers as the Windows default and free VB-CABLE from Audio routing before sending the mix to it.");
            using var virtualSource = route.IsolationEndpoint is not null && route.Process == 0
                ? new CapturedInput(devices.GetDevice(route.IsolationEndpoint), true, -1) : null;
            using var process = route.HasBacking && virtualSource is null ? new ProcessAudio(route.Process) : null;
            using var input = route.Jam && route.Input is not null
                ? new CapturedInput(devices.GetDevice(route.Input), false, route.InputChannel) : null;
            using var keyboard = route.Jam && route.MidiDevice >= 0 ? new MidiIn(route.MidiDevice) : null;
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
            ISampleProvider? backing = process is null ? virtualSource?.Source : AtMixRate(process);
            if (route.Separate)
            {
                // SEP_BAND=1 selects the band-split model: the smallest engine, pure CPU, no GPU/AVX2 needed.
                split = Environment.GetEnvironmentVariable("SEP_BAND") == "1"
                    ? NativeAudio.OpenBandSeparator(Path.Combine(AppContext.BaseDirectory, "models", "band_soup_v4_f32.gguf"))
                    : NativeAudio.OpenSeparator(Path.Combine(AppContext.BaseDirectory, "models", "sprime_k13000ema_f16.gguf"));
                LatencyMilliseconds = (int)Math.Round(NativeAudio.sep_split_delay(split) * 1000d / Rate);
            }
            if (cancellationToken.IsCancellationRequested) { ready.TrySetCanceled(cancellationToken); return; }
            using var device = route.Jam || route.HasMonitor
                ? route.Output is null ? devices.GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia) : devices.GetDevice(route.Output)
                : null;
            if (device is not null && (device.ID == route.IsolationEndpoint || VBCable.IsSameCable(devices, device, route.IsolationEndpoint)))
                throw new InvalidOperationException("Choose a different monitor output to prevent an audio loop.");
            using var output = device is null ? null : new WasapiOut(device, AudioClientShareMode.Shared, true, 25);
            var playback = new BufferedWaveProvider(MixFormat)
            {
                BufferDuration = TimeSpan.FromMilliseconds(150),
                DiscardOnBufferOverflow = true,
                ReadFully = true
            };
            if (output is not null)
            {
                IWaveProvider provider = playback;
                bool monoEndpoint = device?.AudioClient.MixFormat.Channels == 1;
                if (monoEndpoint || route.SendToCable)
                {
                    var mono = new StereoToMonoSampleProvider(playback.ToSampleProvider()) { LeftVolume = .5f, RightVolume = .5f };
                    provider = new SampleToWaveProvider(monoEndpoint ? mono : new MonoToStereoSampleProvider(mono));
                }
                output.Init(provider);
            }
            output?.Play();
            ready.TrySetResult();
            Mix(route, split, backing, input?.Source, output is null ? null : playback, cancellationToken);
            output?.Stop();
        }
        catch (Exception error)
        {
            if (!ready.TrySetException(error) && !cancellationToken.IsCancellationRequested)
                Failed?.Invoke(error.Message);
        }
        finally
        {
            if (split != IntPtr.Zero) NativeAudio.sep_split_close(split);
            if (initialized) CoUninitialize();
        }
    }

    private void Mix(Route route, IntPtr split, ISampleProvider? backing, ISampleProvider? input,
        BufferedWaveProvider? playback, CancellationToken token)
    {
        var dry = new float[Block * 2];
        var left = new float[Block];
        var right = new float[Block];
        var stems = new float[Block * 8];
        var jam = new float[Block * 2];
        var mix = new float[Block * 2];
        var recording = new float[Block * 2];
        var bytes = new byte[Block * 2 * sizeof(float)];
        var gain = new float[5];
        var target = new float[5];
        var peak = new float[5];
        var voice = new Piano();
        var messages = new uint[256];
        var instrumentLeft = new float[Block];
        var instrumentRight = new float[Block];
        var bassLeft = BiQuadFilter.LowPassFilter(Rate, 700, .7071f);
        var bassRight = BiQuadFilter.LowPassFilter(Rate, 700, .7071f);
        var clock = Stopwatch.StartNew();
        long elapsedFrames = 0;
        long nextHealthCheck = Rate * 3;
        long lastStarved = 0;
        while (!token.IsCancellationRequested)
        {
            bool bufferReady = playback is not null
                ? playback.BufferedBytes < bytes.Length * 4
                : elapsedFrames < clock.Elapsed.TotalSeconds * Rate;
            if (!bufferReady) { token.WaitHandle.WaitOne(2); continue; }
            elapsedFrames += Block;
            Array.Clear(mix);
            Array.Clear(jam);
            for (var i = 0; i < target.Length; i++)
                target[i] = Volatile.Read(ref muted[i]) == 1 ? 0 : Volatile.Read(ref volumes[i]) / 100f;
            if (backing is not null) backing.Read(dry, 0, dry.Length);
            if (split != IntPtr.Zero)
            {
                for (var frame = 0; frame < Block; frame++)
                {
                    left[frame] = dry[frame * 2];
                    right[frame] = dry[frame * 2 + 1];
                }
                if (NativeAudio.sep_split_process(split, left, right, Block, stems) < 0)
                    throw new IOException("The Balanced separation engine stopped.");
                if (elapsedFrames >= nextHealthCheck)
                {
                    long starved = NativeAudio.sep_split_starved(split);
                    if (starved - lastStarved > Rate / 2 && nextHealthCheck > Rate * 3)
                        throw new IOException("Balanced inference fell behind in real time.");
                    lastStarved = starved;
                    nextHealthCheck += Rate;
                }
            }
            bool bypass = split == IntPtr.Zero && route.HasMonitor;
            if (bypass) Array.Copy(dry, mix, dry.Length);
            Array.Clear(peak);
            if (input is not null) input.Read(jam, 0, jam.Length);
            int eventCount = 0;
            while (eventCount < messages.Length && midi.TryDequeue(out var message)) messages[eventCount++] = message;
            var instrument = route.Jam && (route.ComputerKeys || route.MidiDevice >= 0) ? route.Instrument : null;
            if (instrument is not null) instrument.Process(messages, eventCount, instrumentLeft, instrumentRight, Block);
            else if (route.Jam && (route.ComputerKeys || route.MidiDevice >= 0))
                for (var i = 0; i < eventCount; i++)
                {
                    var command = (messages[i] >> 16) & 0xF0;
                    voice.Midi(command, (int)((messages[i] >> 8) & 127), (int)(messages[i] & 127));
                }
            for (var frame = 0; frame < Block; frame++)
            {
                var index = frame * 2;
                if (split != IntPtr.Zero)
                {
                    for (var track = 0; track < 4; track++)
                    {
                        var channel = track * 2 * Block + frame;
                        var l = stems[channel];
                        var r = stems[channel + Block];
                        if (track == 1) { l = bassLeft.Transform(l); r = bassRight.Transform(r); }
                        var level = Ramp(ref gain[track], target[track]);
                        mix[index] += l * level;
                        mix[index + 1] += r * level;
                        peak[track] = Math.Max(peak[track], Math.Max(Math.Abs(l), Math.Abs(r)) * level);
                    }
                }

                if (route.Jam)
                {
                    var note = instrument is null ? voice.Sample() : 0;
                    var level = Ramp(ref gain[4], target[4]);
                    var l = (jam[index] + (instrument is null ? note : instrumentLeft[frame])) * level;
                    var r = (jam[index + 1] + (instrument is null ? note : instrumentRight[frame])) * level;
                    mix[index] += l;
                    mix[index + 1] += r;
                    peak[4] = Math.Max(peak[4], Math.Max(Math.Abs(l), Math.Abs(r)));
                }
                mix[index] = Math.Clamp(mix[index], -1, 1);
                mix[index + 1] = Math.Clamp(mix[index + 1], -1, 1);
            }
            for (var i = 0; i < peak.Length; i++)
                Volatile.Write(ref peaks[i], Math.Max(peak[i], Volatile.Read(ref peaks[i]) * .90f));

            if (playback is not null)
            {
                Buffer.BlockCopy(mix, 0, bytes, 0, bytes.Length);
                playback.AddSamples(bytes, 0, bytes.Length);
            }
            lock (recordingGate)
            {
                if (take is null) continue;
                var raw = split == IntPtr.Zero && backing is not null;
                for (var i = 0; i < mix.Length; ++i)
                    recording[i] = raw && !bypass ? Math.Clamp(dry[i] + mix[i], -1, 1) : mix[i];
                take.Write(recording, raw, target);
            }
        }
    }

    private static float Ramp(ref float current, float target) =>
        current += Math.Clamp(target - current, -1f / (Rate * .004f), 1f / (Rate * .004f));

    internal static ISampleProvider AtMixRate(ISampleProvider source) =>
        source.WaveFormat.SampleRate == Rate ? source : new WdlResamplingSampleProvider(source, Rate);

    public void Dispose()
    {
        cancellation?.Cancel();
        try { worker?.GetAwaiter().GetResult(); } catch (OperationCanceledException) { }
        cancellation?.Dispose();
        EndTake()?.Discard();
        changes.Dispose();
    }

    [DllImport("ole32.dll")] private static extern int CoInitializeEx(IntPtr reserved, int mode);
    [DllImport("ole32.dll")] private static extern void CoUninitialize();
}

internal sealed class CapturedInput : IDisposable
{
    private readonly MMDevice device;
    private readonly WasapiCapture capture;
    internal ISampleProvider Source { get; }

    internal CapturedInput(MMDevice device, bool loopback, int channel)
    {
        this.device = device;
        capture = loopback ? new WasapiLoopbackCapture(device) : new WasapiCapture(device, true, 18);
        try
        {
            var format = capture.WaveFormat;
            var buffer = new BufferedWaveProvider(format) { DiscardOnBufferOverflow = true, ReadFully = true };
            capture.DataAvailable += (_, e) => buffer.AddSamples(e.Buffer, 0, e.BytesRecorded);
            var stereo = new SelectChannels(buffer.ToSampleProvider(), channel);
            Source = AudioMixer.AtMixRate(stereo);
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

internal sealed class Recording
{
    internal string Path { get; } = System.IO.Path.Combine(System.IO.Path.GetTempPath(), $"Separatit-{Guid.NewGuid():N}.wav");
    private readonly DateTime when = DateTime.Now;
    private readonly WaveFileWriter writer;
    private readonly float[]? mono;
    private int mutedForWholeTake = 15;
    internal bool HasFrames { get; private set; }

    internal Recording(bool monoOutput)
    {
        if (monoOutput) mono = new float[AudioMixer.FramesPerBlock];
        writer = new WaveFileWriter(Path, WaveFormat.CreateIeeeFloatWaveFormat(AudioMixer.Rate, monoOutput ? 1 : 2));
    }

    internal void Write(float[] data, bool raw, float[] gains)
    {
        if (mono is null) writer.WriteSamples(data, 0, data.Length);
        else
        {
            for (int frame = 0; frame < mono.Length; frame++) mono[frame] = .5f * (data[2 * frame] + data[2 * frame + 1]);
            writer.WriteSamples(mono, 0, mono.Length);
        }
        HasFrames = true;
        if (raw) mutedForWholeTake = 0;
        else for (var track = 0; track < 4; track++)
            if (gains[track] > 0) mutedForWholeTake &= ~(1 << track);
    }

    internal string FileName
    {
        get
        {
            var absent = AudioMixer.Names.Take(4).Where((_, i) => (mutedForWholeTake & (1 << i)) != 0);
            var suffix = mutedForWholeTake == 0 ? "Full Mix" : "No " + string.Join(" + ", absent);
            return $"{when:yyyy-MM-dd HH-mm-ss} - {suffix}.wav";
        }
    }

    internal void Close() => writer.Dispose();
    internal void Discard() => File.Delete(Path);
}
