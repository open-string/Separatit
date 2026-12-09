using System.Runtime.InteropServices;
using NAudio.Utils;
using NAudio.Wave;

namespace Separatit;

// Both mixes share one FIFO. The WAV follows the frames pulled for playback,
// including any gaps, even when a hardware-monitored input is only in the WAV.
internal sealed class RenderBuffer(bool recordOnlyInput, Action<float[], int, int> record) : ISampleProvider
{
    private const int StereoFrameBytes = 2 * sizeof(float);
    private const int QueueFrames = AudioMixer.Rate * 150 / 1000;
    private readonly CircularBuffer queue = new(QueueFrames * StereoFrameBytes * (recordOnlyInput ? 2 : 1));
    private readonly byte[] writeBuffer = new byte[AudioMixer.FramesPerBlock * StereoFrameBytes * (recordOnlyInput ? 2 : 1)];
    private byte[] readBuffer = [];
    private float[] recordBuffer = [];
    private readonly StereoContinuity monitorContinuity = new();
    private readonly StereoContinuity recordContinuity = new();

    public WaveFormat WaveFormat => AudioMixer.MixFormat;
    internal int QueuedFrames => queue.Count / StereoFrameBytes / (recordOnlyInput ? 2 : 1);

    internal void Write(float[] monitor, float[]? recording)
    {
        var packet = MemoryMarshal.Cast<byte, float>(writeBuffer);
        if (recording is null) monitor.CopyTo(packet);
        else
        {
            for (int i = 0; i < monitor.Length; i += 2)
            {
                packet[2 * i] = monitor[i];
                packet[2 * i + 1] = monitor[i + 1];
                packet[2 * i + 2] = recording[i];
                packet[2 * i + 3] = recording[i + 1];
            }
        }
        // The producer only writes below its queue target (four blocks).
        if (queue.Write(writeBuffer, 0, writeBuffer.Length) != writeBuffer.Length)
            throw new InvalidOperationException("The playback buffer is full.");
    }

    public int Read(float[] buffer, int offset, int count)
    {
        int bytes = count * sizeof(float) * (recordOnlyInput ? 2 : 1);
        if (readBuffer.Length < bytes) readBuffer = new byte[bytes];
        int samples = queue.Read(readBuffer, 0, bytes) / sizeof(float);
        var packet = MemoryMarshal.Cast<byte, float>(readBuffer.AsSpan(0, samples * sizeof(float)));
        var monitor = buffer.AsSpan(offset, count);
        if (recordOnlyInput)
        {
            if (recordBuffer.Length < count) recordBuffer = new float[count];
            samples /= 2;
            for (int i = 0; i < samples; i += 2)
            {
                monitor[i] = packet[2 * i];
                monitor[i + 1] = packet[2 * i + 1];
                recordBuffer[i] = packet[2 * i + 2];
                recordBuffer[i + 1] = packet[2 * i + 3];
            }
            recordContinuity.Fill(recordBuffer.AsSpan(0, count), samples);
            record(recordBuffer, 0, count);
        }
        else packet.CopyTo(monitor);
        monitorContinuity.Fill(monitor, samples);
        if (!recordOnlyInput) record(buffer, offset, count);
        return count;
    }
}

internal sealed class CaptureBuffer(WaveFormat format, int capacityMs, int refillMs) : IWaveProvider
{
    private readonly int refillBytes = format.SampleRate * refillMs / 1000 * format.BlockAlign;
    private readonly CircularBuffer queue = new(format.SampleRate * capacityMs / 1000 * format.BlockAlign);
    private readonly object gate = new();
    private bool primed;
    private int skips;

    public WaveFormat WaveFormat => format;
    internal int ReadVersion { get; private set; }

    internal void Write(byte[] data, int count)
    {
        lock (gate)
        {
            int bytes = Math.Min(count, queue.MaxLength);
            int pending = queue.Count + bytes;
            if (pending > queue.MaxLength || bytes < count)
            {
                // Leave room for the next packet instead of riding the delay limit.
                int keep = Math.Max(bytes, Math.Min(queue.MaxLength, refillBytes * 2));
                queue.Advance(pending - keep);
                skips++;
            }
            queue.Write(data, count - bytes, bytes);
        }
    }

    public int Read(byte[] buffer, int offset, int count)
    {
        lock (gate)
        {
            ReadVersion = skips;
            if (!primed && queue.Count < Math.Max(count, refillBytes)) return 0;
            int read = queue.Read(buffer, offset, count);
            primed = read == count;
            return read;
        }
    }
}

internal sealed class ContinuousCapture(CaptureBuffer buffer, ISampleProvider source, bool feedResampler) : ISampleProvider
{
    private readonly StereoContinuity continuity = new(source.WaveFormat.SampleRate);
    private int lastReadVersion;
    public WaveFormat WaveFormat => source.WaveFormat;

    public int Read(float[] samples, int offset, int count)
    {
        int read = source.Read(samples, offset, count);
        bool dropped = lastReadVersion != buffer.ReadVersion;
        lastReadVersion = buffer.ReadVersion;
        int filled = continuity.Fill(samples.AsSpan(offset, count), read, dropped);
        // Let the resampler see the continuous signal, including our gap fades.
        return feedResampler ? count : filled;
    }
}

// A short ramp bridges driver gaps without repeating a whole audio block.
internal sealed class StereoContinuity(int rate = AudioMixer.Rate)
{
    private readonly int rampFrames = rate * 2 / 1000;
    private float lastLeft, lastRight, startLeft, startRight;
    private int remaining;
    private bool inGap;

    internal int Fill(Span<float> samples, int valid, bool discontinuity = false)
    {
        if (valid > 0)
        {
            if (discontinuity || inGap) BeginRamp();
            RenderRamp(samples[..valid]);
            lastLeft = samples[valid - 2];
            lastRight = samples[valid - 1];
            inGap = false;
        }
        if (valid == samples.Length) return valid;

        if (!inGap) BeginRamp();
        inGap = true;
        var tail = samples[valid..];
        tail.Clear();
        int fading = RenderRamp(tail);
        lastLeft = tail[^2];
        lastRight = tail[^1];
        return valid + fading;
    }

    private void BeginRamp()
    {
        startLeft = lastLeft;
        startRight = lastRight;
        remaining = rampFrames;
    }

    private int RenderRamp(Span<float> samples)
    {
        int count = Math.Min(samples.Length / 2, remaining) * 2;
        for (int i = 0; i < count; i += 2)
        {
            float previous = (float)--remaining / rampFrames;
            samples[i] = startLeft * previous + samples[i] * (1 - previous);
            samples[i + 1] = startRight * previous + samples[i + 1] * (1 - previous);
        }
        return count;
    }
}
