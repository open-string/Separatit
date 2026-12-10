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

// Event-driven shared-mode playback. Each device period pulls audio straight from the
// mixer, with no queue in between, and the device clock tells when every frame is heard.
internal sealed class RenderStream : IDisposable
{
    private const long Millisecond = AudioClock.Second / 1000;
    private readonly AudioClient client;
    private readonly AudioRenderClient renderClient;
    private readonly AudioClockClient? clock;
    private readonly ulong clockFrequency;
    private readonly AutoResetEvent wake = new(false);
    private readonly int bufferFrames, periodFrames;
    private readonly long fallbackLatency;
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
    internal Exception? Error => Volatile.Read(ref failure);

    internal RenderStream(MMDevice device)
    {
        client = device.AudioClient;
        try
        {
            Channels = client.MixFormat.Channels == 1 ? 1 : 2;
            long period = Math.Max(client.DefaultDevicePeriod, 3 * Millisecond);
            client.Initialize(AudioClientShareMode.Shared,
                AudioClientStreamFlags.EventCallback | AudioClientStreamFlags.AutoConvertPcm | AudioClientStreamFlags.SrcDefaultQuality,
                Math.Max(60 * Millisecond, 6 * period), 0, WaveFormat.CreateIeeeFloatWaveFormat(AudioMixer.Rate, Channels), Guid.Empty);
            client.SetEventHandle(wake.SafeWaitHandle.DangerousGetHandle());
            bufferFrames = client.BufferSize;
            periodFrames = (int)Math.Clamp(period * AudioMixer.Rate / AudioClock.Second, 64, Math.Max(64, bufferFrames / 3));
            // Two periods: one playing, one being prepared. A device that runs dry earns one more.
            targetFrames = Math.Min(bufferFrames, 2 * periodFrames);
            fallbackLatency = Math.Min(client.StreamLatency, period);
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
                wake.WaitOne(100);
                if (stopping) break;
                int padding = client.CurrentPadding;
                if (padding == 0 && targetFrames + periodFrames <= bufferFrames) targetFrames += periodFrames;
                int frames = targetFrames - padding;
                if (frames <= 0) continue;
                ReadClock(padding);
                int length = frames * Channels;
                mixer.Fill(samples, recording, frames, written);
                IntPtr buffer = renderClient.GetBuffer(frames);
                Marshal.Copy(samples, 0, buffer, length);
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
                    if (Math.Abs(played - (written - padding)) <= bufferFrames)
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

// Shared-mode capture that keeps each packet's device timestamp. Poll loopback
// endpoints because some drivers do not signal capture events for loopback.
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
    internal bool UsesVirtualCable { get; }
    internal Exception? Error => Volatile.Read(ref failure);

    internal CaptureStream(MMDevice device, bool loopback, int channel)
    {
        this.device = device;
        client = device.AudioClient;
        try
        {
            UsesVirtualCable = !loopback && VBCable.IsBasicAdapter(device);
            var format = client.MixFormat;
            frameBytes = format.BlockAlign;
            rate = format.SampleRate;
            wait = loopback ? 10 : 100;
            // Backing latency does not affect timing because the backing is what the player hears.
            Queue = loopback ? new CaptureQueue(format, channel, 15, 120) : new CaptureQueue(format, channel, 4, 40);
            Source = AudioMixer.AtMixRate(Queue);
            var flags = loopback ? AudioClientStreamFlags.Loopback : AudioClientStreamFlags.EventCallback;
            client.Initialize(AudioClientShareMode.Shared, flags, 100 * Millisecond, 0, format, Guid.Empty);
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
                for (int size = captureClient.GetNextPacketSize(); size > 0 && !stopping; size = captureClient.GetNextPacketSize())
                {
                    IntPtr data = captureClient.GetBuffer(out int frames, out var flags, out _, out long time);
                    long arrived = AudioClock.Now;
                    int bytes = frames * frameBytes;
                    bool silent = (flags & AudioClientBufferFlags.Silent) != 0;
                    try
                    {
                        if (!silent) Marshal.Copy(data, packet, 0, bytes);
                    }
                    finally { captureClient.ReleaseBuffer(frames); }
                    // A missing device timestamp is approximated from the packet's arrival.
                    long first = (flags & AudioClientBufferFlags.TimestampError) == 0 && AudioClock.IsRecent(time, arrived)
                        ? time : arrived - frames * AudioClock.Second / rate;
                    Queue.Write(packet, frames, silent, first, (flags & AudioClientBufferFlags.DataDiscontinuity) != 0);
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
