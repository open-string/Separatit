using System.Diagnostics;
using System.Runtime.InteropServices;
using NAudio.CoreAudioApi;
using NAudio.Wave;

namespace Separatit;

// Audio threads join the Multimedia Class Scheduler like other Windows audio apps,
// so separation, plug-ins and the UI cannot delay them.
internal static class ProAudioThread
{
    internal static IntPtr Enter()
    {
        try
        {
            uint task = 0;
            return AvSetMmThreadCharacteristicsW("Pro Audio", ref task);
        }
        catch (Exception error) when (error is DllNotFoundException or EntryPointNotFoundException)
        {
            return IntPtr.Zero;
        }
    }

    internal static void Leave(IntPtr task)
    {
        if (task != IntPtr.Zero) AvRevertMmThreadCharacteristics(task);
    }

    [DllImport("avrt.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr AvSetMmThreadCharacteristicsW(string taskName, ref uint taskIndex);

    [DllImport("avrt.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool AvRevertMmThreadCharacteristics(IntPtr task);
}

// Event-driven playback, shared with other apps unless exclusive mode is asked for and
// available. Each device period pulls audio straight from the mixer, with no queue in
// between, and the device clock tells when every frame is heard.
internal sealed class RenderStream : IDisposable
{
    private const long Millisecond = AudioClock.Second / 1000;
    private readonly AudioClient client;
    private readonly ExclusiveAudio? direct;
    private readonly AudioRenderClient renderClient;
    private readonly AudioClockClient? clock;
    private readonly ulong clockFrequency;
    private readonly AutoResetEvent wake = new(false);
    private readonly int bufferFrames, periodFrames, targetCeiling, waitMilliseconds, clockTolerance;
    private readonly long fallbackLatency;
    private readonly AudioEndpointVolume? endpointVolume;
    private readonly bool softwareVolume, softwareMute;
    private readonly float silentDecibels;
    private float endpointGain = 1, appliedGain = 1;
    private int targetFrames;
    private readonly float[] samples;
    private readonly float[] recording;
    private long written;
    private double clockFrame;
    private long clockTime;
    private Thread? thread;
    private volatile bool stopping;
    private Exception? failure;

    internal int Channels { get; }
    internal bool Exclusive => direct is not null;
    // Frames the device takes each time it asks for audio.
    internal int PeriodFrames => periodFrames;
    internal Exception? Error => Volatile.Read(ref failure);

    internal RenderStream(MMDevice device, bool preferLowLatency = false, bool exclusive = false)
    {
        client = device.AudioClient;
        try
        {
            var mix = client.MixFormat;
            Channels = mix.Channels == 1 ? 1 : 2;
            var format = WaveFormat.CreateIeeeFloatWaveFormat(AudioMixer.Rate, Channels);
            var standard = mix is WaveFormatExtensible extensible ? extensible.ToStandardWaveFormat() : mix;
            bool nativeFormat = standard.Encoding == WaveFormatEncoding.IeeeFloat && standard.BitsPerSample == 32 &&
                mix.SampleRate == AudioMixer.Rate && mix.Channels == Channels;
            direct = exclusive ? ExclusiveAudio.TryOpen(device, capture: false) : null;
            if (direct is not null)
            {
                try
                {
                    // Windows applies the endpoint volume in its audio engine unless the device has a
                    // hardware control. Exclusive mode bypasses the engine, so this stream applies it.
                    var volume = device.AudioEndpointVolume;
                    var hardware = volume.HardwareSupport;
                    softwareVolume = (hardware & EEndpointHardwareSupport.Volume) == 0;
                    softwareMute = (hardware & EEndpointHardwareSupport.Mute) == 0;
                    if (softwareVolume || softwareMute)
                    {
                        endpointVolume = volume;
                        silentDecibels = volume.VolumeRange.MinDecibels;
                        appliedGain = endpointGain = ReadEndpointGain();
                    }
                }
                catch (COMException error)
                {
                    // Without the volume, an exclusive stream could play at full level.
                    Debug.WriteLine(error);
                    direct.Client.Dispose();
                    direct = null;
                    endpointVolume = null;
                }
            }
            int sharedPeriod = 0;
            var lowLatency = preferLowLatency && direct is null
                ? SharedAudioPeriod.TryOpen(device.ID, nativeFormat ? mix : format, out sharedPeriod, render: true) : null;
            long period;
            if (direct is not null)
            {
                client.Dispose();
                client = direct.Client;
                period = (long)direct.PeriodFrames * AudioClock.Second / AudioMixer.Rate;
            }
            else if (lowLatency is not null)
            {
                client.Dispose();
                client = lowLatency;
                period = (long)sharedPeriod * AudioClock.Second / AudioMixer.Rate;
            }
            else
            {
                period = Math.Max(client.DefaultDevicePeriod, 3 * Millisecond);
                long duration = preferLowLatency ? 2 * period : Math.Max(60 * Millisecond, 6 * period);
                client.Initialize(AudioClientShareMode.Shared,
                    AudioClientStreamFlags.EventCallback | AudioClientStreamFlags.AutoConvertPcm | AudioClientStreamFlags.SrcDefaultQuality,
                    duration, 0, format, Guid.Empty);
            }
            client.SetEventHandle(wake.SafeWaitHandle.DangerousGetHandle());
            bufferFrames = client.BufferSize;
            int reportedFrames = sharedPeriod > 0 ? sharedPeriod : (int)(period * AudioMixer.Rate / AudioClock.Second);
            if (direct is not null)
            {
                // The device plays one buffer while the app fills the other. Each event takes a whole buffer.
                periodFrames = targetFrames = targetCeiling = bufferFrames;
                waitMilliseconds = 100;
                // Its clock also counts the delay inside the hardware.
                clockTolerance = Math.Max(bufferFrames, AudioMixer.Rate / 20);
            }
            else
            {
                periodFrames = preferLowLatency
                    ? Math.Clamp(reportedFrames, 1, bufferFrames)
                    : Math.Clamp(reportedFrames, 64, Math.Max(64, bufferFrames / 3));
                targetFrames = preferLowLatency
                    ? MonitoringBuffer.OutputTarget(periodFrames, bufferFrames)
                    : Math.Min(bufferFrames, 2 * periodFrames);
                targetCeiling = preferLowLatency ? MonitoringBuffer.OutputCeiling(periodFrames, bufferFrames) : bufferFrames;
                waitMilliseconds = preferLowLatency ? Math.Max(2, (int)(2 * period / Millisecond)) : 100;
                fallbackLatency = Math.Min(client.StreamLatency, period);
                clockTolerance = bufferFrames;
            }
            samples = new float[bufferFrames * Channels];
            recording = new float[bufferFrames * 2];
            renderClient = client.AudioRenderClient;
            try
            {
                clock = client.AudioClockClient;
                clockFrequency = clock.Frequency;
            }
            catch (Exception error) when (error is COMException or NotImplementedException) { clock = null; }
        }
        catch
        {
            client.Dispose();
            wake.Dispose();
            throw;
        }
    }

    internal void Start(BlockPump mixer, Action<float[], int> submitted)
    {
        // Begin with silence. The first period already asks the mixer for audio.
        renderClient.GetBuffer(targetFrames);
        renderClient.ReleaseBuffer(targetFrames, AudioClientBufferFlags.Silent);
        written = targetFrames;
        client.Start();
        thread = new Thread(() => Pump(mixer, submitted)) { IsBackground = true, Name = "Separatit output" };
        thread.SetApartmentState(ApartmentState.MTA);
        thread.Start();
    }

    // When the device plays a stream frame, in QueryPerformanceCounter 100 ns units.
    // Valid on the render thread during a callback.
    internal long HearTime(long streamFrame) =>
        clockTime + (long)((streamFrame - clockFrame) * AudioClock.Second / AudioMixer.Rate);

    private void Pump(BlockPump mixer, Action<float[], int> submitted)
    {
        IntPtr task = ProAudioThread.Enter();
        try
        {
            while (!stopping)
            {
                // The timeout also covers drivers that skip an event.
                bool signaled = wake.WaitOne(waitMilliseconds);
                if (stopping) break;
                int padding = client.CurrentPadding;
                int frames;
                if (direct is not null)
                {
                    // An exclusive buffer is free only after its event. The padding read above still reports a lost device.
                    if (!signaled) continue;
                    frames = padding = bufferFrames;
                }
                else
                {
                    if (padding == 0)
                        targetFrames = Math.Min(targetCeiling, targetFrames + periodFrames);
                    frames = targetFrames - padding;
                    if (frames <= 0) continue;
                }
                ReadClock(padding);
                int length = frames * Channels;
                mixer.Fill(samples, recording, frames, written);
                IntPtr buffer = renderClient.GetBuffer(frames);
                if (direct is null) Marshal.Copy(samples, 0, buffer, length);
                else
                {
                    ApplyEndpointGain(frames);
                    direct.Write(samples, Channels, frames, buffer);
                }
                renderClient.ReleaseBuffer(frames, AudioClientBufferFlags.None);
                written += frames;
                submitted(recording, frames * 2);
            }
        }
        catch (Exception error) { Volatile.Write(ref failure, error); }
        finally { ProAudioThread.Leave(task); }
    }

    private void ReadClock(int padding)
    {
        long now = AudioClock.Now;
        if (clock is not null && clockFrequency > 0)
        {
            try
            {
                if (clock.GetPosition(out ulong position, out ulong time) && AudioClock.IsRecent(unchecked((long)time), now))
                {
                    double played = position * (double)AudioMixer.Rate / clockFrequency;
                    if (Math.Abs(played - (written - padding)) <= clockTolerance)
                    {
                        clockFrame = played;
                        clockTime = (long)time;
                        return;
                    }
                }
            }
            catch (Exception error) when (error is COMException or NotImplementedException) { }
        }
        // Padding accounts for the queued frames. Allow up to one device period
        // for the shared engine when its clock is unavailable.
        clockFrame = written - padding;
        clockTime = now + fallbackLatency;
    }

    // Call from the thread that opened the device, not from the audio callback.
    internal void FollowEndpointVolume()
    {
        if (endpointVolume is null) return;
        try { Volatile.Write(ref endpointGain, ReadEndpointGain()); }
        catch (COMException error) { Debug.WriteLine(error); }
    }

    private float ReadEndpointGain()
    {
        if (endpointVolume is null) return 1;
        if (softwareMute && endpointVolume.Mute) return 0;
        if (!softwareVolume) return 1;
        float decibels = endpointVolume.MasterVolumeLevel;
        return decibels <= silentDecibels ? 0 : MathF.Min(1, MathF.Pow(10, decibels / 20));
    }

    private void ApplyEndpointGain(int frames)
    {
        float target = Volatile.Read(ref endpointGain);
        if (target == 1 && appliedGain == 1) return;
        const float step = 1f / (AudioMixer.Rate * .01f);
        for (int frame = 0; frame < frames; frame++)
        {
            appliedGain += Math.Clamp(target - appliedGain, -step, step);
            for (int sample = frame * Channels; sample < (frame + 1) * Channels; sample++) samples[sample] *= appliedGain;
        }
    }

    public void Dispose()
    {
        stopping = true;
        wake.Set();
        thread?.Join();
        try { client.Stop(); }
        catch (COMException error) { Debug.WriteLine(error); }
        client.Dispose();
        wake.Dispose();
    }
}

// Capture that keeps each packet's device timestamp, shared with other apps unless
// exclusive mode is asked for and available. Poll loopback endpoints because some
// drivers do not signal capture events for loopback.
internal sealed class CaptureStream : IDisposable
{
    private const long Millisecond = AudioClock.Second / 1000;
    private readonly MMDevice device;
    private readonly AudioClient client;
    private readonly AudioCaptureClient captureClient;
    private readonly AutoResetEvent wake = new(false);
    private readonly Thread thread;
    private readonly int frameBytes, rate, wait;
    private readonly byte[] packet;
    private volatile bool stopping;
    private Exception? failure;

    internal CaptureQueue Queue { get; }
    internal ISampleProvider Source { get; }
    internal bool Exclusive { get; }
    internal Exception? Error => Volatile.Read(ref failure);

    internal CaptureStream(MMDevice device, bool loopback, int channel, bool exclusive = false)
    {
        this.device = device;
        int sharedPeriod = 0;
        var direct = exclusive && !loopback ? ExclusiveAudio.TryOpen(device, capture: true) : null;
        var lowLatency = loopback || direct is not null ? null : SharedAudioPeriod.TryOpen(device.ID, null, out sharedPeriod);
        client = direct?.Client ?? lowLatency ?? device.AudioClient;
        Exclusive = direct is not null;
        try
        {
            var format = direct?.Format ?? client.MixFormat;
            frameBytes = format.BlockAlign;
            rate = format.SampleRate;
            if (direct is not null) sharedPeriod = direct.PeriodFrames;
            wait = loopback ? 10 : sharedPeriod > 0 ? Math.Max(2, 2000 * sharedPeriod / rate) : 20;
            // Backing latency does not affect timing because the backing is what the player hears.
            Queue = loopback ? new CaptureQueue(format, channel, 15, 120)
                : new CaptureQueue(format, channel, MonitoringBuffer.CaptureMarginMs, MonitoringBuffer.MaxCaptureMarginMs, live: true);
            Source = AudioMixer.AtMixRate(Queue);
            if (lowLatency is null && direct is null)
            {
                var flags = loopback ? AudioClientStreamFlags.Loopback : AudioClientStreamFlags.EventCallback;
                client.Initialize(AudioClientShareMode.Shared, flags, (loopback ? 100 : 20) * Millisecond, 0, format, Guid.Empty);
            }
            if (!loopback) client.SetEventHandle(wake.SafeWaitHandle.DangerousGetHandle());
            captureClient = client.AudioCaptureClient;
            packet = new byte[client.BufferSize * frameBytes];
            client.Start();
            thread = new Thread(Pump) { IsBackground = true, Name = "Separatit capture" };
            thread.SetApartmentState(ApartmentState.MTA);
            thread.Start();
        }
        catch
        {
            client.Dispose();
            wake.Dispose();
            device.Dispose();
            throw;
        }
    }

    private void Pump()
    {
        IntPtr task = ProAudioThread.Enter();
        try
        {
            while (!stopping)
            {
                wake.WaitOne(wait);
                // An exclusive stream has no packet size to ask for. Its buffer comes back empty instead.
                while (!stopping && (Exclusive || captureClient.GetNextPacketSize() > 0))
                {
                    IntPtr data = captureClient.GetBuffer(out int frames, out var flags, out _, out long time);
                    if (frames == 0) break;
                    long arrived = AudioClock.Now;
                    int bytes = frames * frameBytes;
                    bool silent = (flags & AudioClientBufferFlags.Silent) != 0;
                    try
                    {
                        if (!silent) Marshal.Copy(data, packet, 0, bytes);
                    }
                    finally { captureClient.ReleaseBuffer(frames); }
                    // A missing device timestamp is approximated from the packet's arrival.
                    bool reliableTime = (flags & AudioClientBufferFlags.TimestampError) == 0 && AudioClock.IsRecent(time, arrived);
                    long first = reliableTime ? time : arrived - frames * AudioClock.Second / rate;
                    Queue.Write(packet, frames, silent, first, (flags & AudioClientBufferFlags.DataDiscontinuity) != 0, reliableTime);
                }
            }
        }
        catch (Exception error) { Volatile.Write(ref failure, error); }
        finally { ProAudioThread.Leave(task); }
    }

    public void Dispose()
    {
        stopping = true;
        wake.Set();
        thread.Join();
        try { client.Stop(); }
        catch (COMException error) { Debug.WriteLine(error); }
        client.Dispose();
        wake.Dispose();
        device.Dispose();
    }
}
