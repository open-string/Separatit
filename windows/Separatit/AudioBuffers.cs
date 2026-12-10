using System.Diagnostics;
using NAudio.Wave;

namespace Separatit;

// WASAPI device timestamps use QueryPerformanceCounter in 100 ns units. So does this clock.
internal static class AudioClock
{
    internal const long Second = 10_000_000;

    internal static long Now
    {
        get
        {
            long ticks = Stopwatch.GetTimestamp(), frequency = Stopwatch.Frequency;
            return ticks / frequency * Second + ticks % frequency * Second / frequency;
        }
    }

    internal static bool IsRecent(long timestamp, long now) =>
        timestamp > 0 && timestamp >= now - Second && timestamp <= now + Second;
}

// One capture endpoint reduced to stereo float at its own rate. The capture thread
// writes packets and the render thread reads them. The reader keeps a small cushion
// for late packets. A small continuous rate adjustment limits clock drift without
// inserting another copy of an instrument attack.
internal sealed class CaptureQueue : ISampleProvider
{
    private enum SampleType { Float32, Pcm8, Pcm16, Pcm24, Pcm32 }

    private readonly object gate = new();
    private readonly SampleType type;
    private readonly int frameBytes, leftOffset, rightOffset, rate;
    private readonly int capacity, windowFrames, marginStep, marginLimit;
    private readonly float[] ring;
    private readonly long[] frameTimes;
    private readonly StereoContinuity continuity;
    private int margin, packetFrames;
    private long written, read, requested;
    private long lowest = long.MaxValue;
    private int windowRead, target = -1;
    private double phase, ratio = 1;
    private long underrunAt = -1;
    private bool primed, jumped;

    public WaveFormat WaveFormat { get; }
    internal int Underruns { get; private set; }
    internal int RateCorrections { get; private set; }
    internal int QueuedFrames { get { lock (gate) return (int)(written - read); } }
    // Capture time of the newest frame the last Read returned, or long.MinValue during silence.
    internal long LastFrameTime { get; private set; } = long.MinValue;

    // channel < 0 takes the first two channels, otherwise one channel on both sides.
    internal CaptureQueue(WaveFormat format, int channel, int marginMs, int marginLimitMs)
    {
        var standard = format is WaveFormatExtensible extensible ? extensible.ToStandardWaveFormat() : format;
        type = (standard.Encoding, standard.BitsPerSample) switch
        {
            (WaveFormatEncoding.IeeeFloat, 32) => SampleType.Float32,
            (WaveFormatEncoding.Pcm, 8) => SampleType.Pcm8,
            (WaveFormatEncoding.Pcm, 16) => SampleType.Pcm16,
            (WaveFormatEncoding.Pcm, 24) => SampleType.Pcm24,
            (WaveFormatEncoding.Pcm, 32) => SampleType.Pcm32,
            _ => throw new NotSupportedException($"Unsupported capture format: {format}.")
        };
        int channels = Math.Max(1, format.Channels);
        frameBytes = format.BlockAlign;
        int sampleBytes = frameBytes / channels;
        int left = Math.Clamp(channel, 0, channels - 1);
        int right = channel < 0 && channels > 1 ? 1 : left;
        leftOffset = left * sampleBytes;
        rightOffset = right * sampleBytes;
        rate = format.SampleRate;
        WaveFormat = WaveFormat.CreateIeeeFloatWaveFormat(rate, 2);
        capacity = rate;
        ring = new float[capacity * 2];
        frameTimes = new long[capacity];
        continuity = new StereoContinuity(rate);
        windowFrames = rate / 2;
        marginStep = rate * 3 / 1000;
        margin = rate * marginMs / 1000;
        marginLimit = rate * marginLimitMs / 1000;
    }

    // `time` is the capture time of the packet's first frame, or long.MinValue.
    internal void Write(byte[] data, int frames, bool silent, long time, bool discontinuity = false)
    {
        if (frames <= 0) return;
        lock (gate)
        {
            if (discontinuity)
            {
                read = written;
                primed = false;
                jumped = true;
            }
            packetFrames = Math.Max(packetFrames - rate / 1000, frames);
            for (int frame = 0; frame < frames; frame++)
            {
                int slot = Slot(written + frame);
                frameTimes[slot / 2] = time == long.MinValue ? time : time + frame * AudioClock.Second / rate;
                if (silent)
                {
                    ring[slot] = ring[slot + 1] = 0;
                    continue;
                }
                int at = frame * frameBytes;
                ring[slot] = Sample(data, at + leftOffset);
                ring[slot + 1] = Sample(data, at + rightOffset);
            }
            written += frames;
            if (written - read > capacity)
            {
                // The reader stalled. Keep the newest input and ramp into it.
                read = written - capacity;
                primed = false;
                jumped = true;
            }
        }
    }

    public int Read(float[] buffer, int offset, int count)
    {
        int frames = count / 2;
        if (frames == 0) return 0;
        var output = buffer.AsSpan(offset, frames * 2);
        lock (gate)
        {
            requested += frames;
            long level = written - read;
            if (primed && level > frames + margin + 3L * packetFrames)
            {
                primed = false;
                jumped = true;
            }
            if (!primed)
            {
                // Wait for a whole packet beyond the cushion, so the next packet is not already late.
                long keep = frames + margin + packetFrames;
                if (packetFrames == 0 || level < keep)
                {
                    continuity.Fill(output, 0);
                    LastFrameTime = long.MinValue;
                    return count;
                }
                // Input that kept arriving right after a gap means the cushion was too small.
                if (underrunAt >= 0 && requested - underrunAt < rate / 10)
                    margin = Math.Min(marginLimit, margin + marginStep);
                underrunAt = -1;
                // Older input would only add delay.
                level = Math.Min(level, frames + margin + packetFrames);
                read = written - level;
                primed = true;
                lowest = long.MaxValue;
                windowRead = 0;
                target = -1;
                phase = 0;
                ratio = 1;
            }

            lowest = Math.Min(lowest, level - frames);
            if ((windowRead += frames) >= windowFrames)
            {
                if (target < 0) target = (int)Math.Clamp(lowest, margin, (long)margin + packetFrames);
                long error = lowest - target;
                // Account for normal variation in how capture packets and render reads overlap.
                ratio = Math.Abs(error) <= rate / 1000 ? 1 : 1 + Math.Clamp(error / (double)rate, -.005, .005);
                if (ratio != 1) RateCorrections++;
                lowest = long.MaxValue;
                windowRead = 0;
            }

            int valid = level == 0 ? 0 : (int)Math.Clamp(Math.Floor((level - 1 - phase) / ratio) + 1, 0, frames);
            for (int frame = 0; frame < valid; frame++)
            {
                double position = phase + frame * ratio;
                int whole = (int)position;
                float fraction = (float)(position - whole);
                int slot = Slot(read + whole);
                float left = ring[slot], right = ring[slot + 1];
                if (fraction > 0)
                {
                    int next = Slot(read + whole + 1);
                    left += (ring[next] - left) * fraction;
                    right += (ring[next + 1] - right) * fraction;
                }
                output[2 * frame] = left;
                output[2 * frame + 1] = right;
            }
            continuity.Fill(output, valid * 2, jumped);
            jumped = false;
            if (valid < frames)
            {
                read = written;
                primed = false;
                underrunAt = requested;
                Underruns++;
                LastFrameTime = long.MinValue;
            }
            else
            {
                double last = phase + (frames - 1) * ratio;
                int whole = (int)last;
                long time = frameTimes[Slot(read + whole) / 2];
                LastFrameTime = time == long.MinValue ? time : time + (long)((last - whole) * AudioClock.Second / rate);
                double advance = phase + frames * ratio;
                int consumed = (int)advance;
                read += consumed;
                phase = advance - consumed;
            }
            return count;
        }
    }

    private int Slot(long frame) => (int)(frame % capacity) * 2;

    private float Sample(byte[] data, int at)
    {
        float value = type switch
        {
            SampleType.Float32 => BitConverter.ToSingle(data, at),
            SampleType.Pcm8 => (data[at] - 128) / 128f,
            SampleType.Pcm16 => BitConverter.ToInt16(data, at) / 32768f,
            SampleType.Pcm24 => (data[at] | data[at + 1] << 8 | (sbyte)data[at + 2] << 16) / 8388608f,
            _ => BitConverter.ToInt32(data, at) / 2147483648f
        };
        return float.IsFinite(value) ? value : 0;
    }
}

// Splits each device request into fixed mixer blocks. The renderer gets the stream
// frame where its block starts, so it can ask the device when that frame is heard.
internal sealed class BlockPump(int channels, Action<float[], float[], long> render)
{
    private const int Block = AudioMixer.FramesPerBlock;
    private readonly float[] block = new float[Block * 2];
    private readonly float[] take = new float[Block * 2];
    private int used = Block;

    internal void Fill(float[] output, float[] recording, int frames, long streamFrame)
    {
        for (int frame = 0; frame < frames;)
        {
            if (used == Block)
            {
                render(block, take, streamFrame + frame);
                used = 0;
            }
            int count = Math.Min(Block - used, frames - frame);
            if (channels == 2) Array.Copy(block, used * 2, output, frame * 2, count * 2);
            else
                for (int i = 0; i < count; i++)
                    output[frame + i] = (block[(used + i) * 2] + block[(used + i) * 2 + 1]) * .5f;
            Array.Copy(take, used * 2, recording, frame * 2, count * 2);
            used += count;
            frame += count;
        }
    }
}

// Mixes each live input frame with the backing the player heard when they played it.
// The backing is delayed by the measured round trip; delay changes are crossfaded.
internal sealed class RecordAligner
{
    private const int Capacity = AudioMixer.Rate;
    private const int FadeFrames = AudioMixer.Rate / 100;
    internal const int MaxDelay = AudioMixer.Rate / 2;
    private readonly float[] history = new float[Capacity * 2];
    private long written;
    private int previous, fading;
    private bool measured;
    private double estimate = -1;

    internal int Delay { get; private set; }

    internal void SetDelay(int frames)
    {
        frames = Math.Clamp(frames, 0, MaxDelay);
        if (!measured)
        {
            Delay = frames;
            measured = true;
            return;
        }
        if (frames == Delay || fading > 0) return;
        previous = Delay;
        Delay = frames;
        fading = FadeFrames;
    }

    internal void MeasureDelay(long lastCaptured, long firstHeard)
    {
        if (lastCaptured == long.MinValue) return;
        double frames = (firstHeard - lastCaptured) * (double)AudioMixer.Rate / AudioClock.Second + AudioMixer.FramesPerBlock - 1;
        if (frames <= 0 || frames > MaxDelay) return;
        estimate = estimate < 0 ? frames : estimate + (frames - estimate) * .05;
        int delay = (int)Math.Round(estimate);
        if (!measured || Math.Abs(delay - Delay) > AudioMixer.Rate / 500) SetDelay(delay);
    }

    // `bed` is everything the player heard except the live input; all post-master, before clipping.
    internal void Mix(ReadOnlySpan<float> bed, ReadOnlySpan<float> live, Span<float> output)
    {
        int frames = bed.Length / 2;
        long start = written;
        for (int i = 0; i < frames; i++)
        {
            int slot = (int)((start + i) % Capacity) * 2;
            history[slot] = bed[2 * i];
            history[slot + 1] = bed[2 * i + 1];
        }
        written += frames;
        for (int i = 0; i < frames; i++)
        {
            long frame = start + i;
            float left = Bed(frame - Delay, 0), right = Bed(frame - Delay, 1);
            if (fading > 0)
            {
                float weight = 1 - (float)fading-- / FadeFrames;
                left = Bed(frame - previous, 0) + (left - Bed(frame - previous, 0)) * weight;
                right = Bed(frame - previous, 1) + (right - Bed(frame - previous, 1)) * weight;
            }
            output[2 * i] = Math.Clamp(left + live[2 * i], -1, 1);
            output[2 * i + 1] = Math.Clamp(right + live[2 * i + 1], -1, 1);
        }
    }

    private float Bed(long frame, int channel) =>
        frame < 0 || frame < written - Capacity ? 0 : history[(int)(frame % Capacity) * 2 + channel];
}

// A short ramp bridges driver gaps without repeating a whole audio block.
internal sealed class StereoContinuity(int rate = AudioMixer.Rate)
{
    private readonly int rampFrames = rate * 2 / 1000;
    private float lastLeft, lastRight, startLeft, startRight;
    private int remaining;
    private bool inGap;

    internal void Fill(Span<float> samples, int valid, bool discontinuity = false)
    {
        if (valid > 0)
        {
            if (discontinuity || inGap) BeginRamp();
            RenderRamp(samples[..valid]);
            lastLeft = samples[valid - 2];
            lastRight = samples[valid - 1];
            inGap = false;
        }
        if (valid == samples.Length) return;

        if (!inGap) BeginRamp();
        inGap = true;
        var tail = samples[valid..];
        tail.Clear();
        RenderRamp(tail);
        lastLeft = tail[^2];
        lastRight = tail[^1];
    }

    private void BeginRamp()
    {
        startLeft = lastLeft;
        startRight = lastRight;
        remaining = rampFrames;
    }

    private void RenderRamp(Span<float> samples)
    {
        int count = Math.Min(samples.Length / 2, remaining) * 2;
        for (int i = 0; i < count; i += 2)
        {
            float previous = (float)--remaining / rampFrames;
            samples[i] = startLeft * previous + samples[i] * (1 - previous);
            samples[i + 1] = startRight * previous + samples[i + 1] * (1 - previous);
        }
    }
}
