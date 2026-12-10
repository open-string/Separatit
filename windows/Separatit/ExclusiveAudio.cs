using System.Buffers.Binary;
using System.Diagnostics;
using System.Runtime.InteropServices;
using NAudio.CoreAudioApi;
using NAudio.Wave;

namespace Separatit;

// Exclusive mode gives one app the device's own buffer. The Windows audio engine does not
// mix, convert or queue the stream, so its format must be one the driver takes as it is,
// and no other app can use the device meanwhile.
internal sealed class ExclusiveAudio
{
    private const long Millisecond = AudioClock.Second / 1000;
    private const int MaxPeriodFrames = 1024;
    private const int UnsupportedFormat = unchecked((int)0x88890008);
    private const int BufferSizeNotAligned = unchecked((int)0x88890019);
    private static readonly Guid PcmSamples = new("00000001-0000-0010-8000-00AA00389B71");
    private static readonly Guid FloatSamples = new("00000003-0000-0010-8000-00AA00389B71");

    internal readonly record struct SampleType(int Bits, int ValidBits, bool Floating);

    // Most precise first. Many drivers take 24 bits only in a 32-bit container, or only packed.
    internal static readonly SampleType[] SampleTypes =
        [new(32, 32, true), new(32, 32, false), new(32, 24, false), new(24, 24, false), new(16, 16, false)];

    private readonly byte[] encoded;

    internal AudioClient Client { get; }
    internal WaveFormat Format { get; }
    internal SampleType Samples { get; }
    internal int PeriodFrames { get; }

    private ExclusiveAudio(AudioClient client, WaveFormat format, SampleType samples)
    {
        Client = client;
        Format = format;
        Samples = samples;
        PeriodFrames = client.BufferSize;
        encoded = new byte[PeriodFrames * format.BlockAlign];
    }

    // Null when the device, its driver or another app does not allow an exclusive stream.
    internal static ExclusiveAudio? TryOpen(MMDevice device, bool capture)
    {
        try
        {
            var supported = new List<(WaveFormat Format, SampleType Samples)>();
            long period;
            using (var probe = device.AudioClient)
            {
                var mix = probe.MixFormat;
                // Three milliseconds leaves the callback room on drivers that offer less.
                period = Math.Max(probe.MinimumDevicePeriod, 3 * Millisecond);
                int mask = ChannelMask(mix);
                // A microphone may only run at its own rate. Playback has to match the mixer.
                int[] rates = capture ? [AudioMixer.Rate, mix.SampleRate] : [AudioMixer.Rate];
                (int Channels, int Mask)[] layouts = capture || mix.Channels <= 2
                    ? [(mix.Channels, mask)] : [(mix.Channels, mask), (2, 3)];
                foreach (int rate in rates.Distinct())
                foreach (var layout in layouts)
                foreach (var samples in SampleTypes)
                {
                    var format = Describe(rate, layout.Channels, layout.Mask, samples);
                    if (probe.IsFormatSupported(AudioClientShareMode.Exclusive, format)) supported.Add((format, samples));
                }
            }
            foreach (var (format, samples) in supported)
            {
                var client = Initialize(device, format, period);
                if (client is null) continue;
                if (client.BufferSize is > 0 and <= MaxPeriodFrames) return new ExclusiveAudio(client, format, samples);
                client.Dispose();
            }
        }
        catch (Exception error) when (error is COMException or ArgumentException or NotSupportedException or InvalidCastException)
        {
            Debug.WriteLine(error);
        }
        return null;
    }

    private static AudioClient? Initialize(MMDevice device, WaveFormat format, long period)
    {
        var client = device.AudioClient;
        try
        {
            try
            {
                client.Initialize(AudioClientShareMode.Exclusive, AudioClientStreamFlags.EventCallback, period, period, format, Guid.Empty);
            }
            catch (COMException error) when (error.ErrorCode == BufferSizeNotAligned)
            {
                // The driver names the nearest buffer it can use. A stream has to be opened again to ask for it.
                long aligned = (long)(AudioClock.Second * (double)client.BufferSize / format.SampleRate + .5);
                client.Dispose();
                client = device.AudioClient;
                client.Initialize(AudioClientShareMode.Exclusive, AudioClientStreamFlags.EventCallback, aligned, aligned, format, Guid.Empty);
            }
            return client;
        }
        catch (COMException error) when (error.ErrorCode == UnsupportedFormat)
        {
            client.Dispose();
            return null;
        }
        catch
        {
            client.Dispose();
            throw;
        }
    }

    private static int ChannelMask(WaveFormat mix)
    {
        int mask = 0;
        if (mix is WaveFormatExtensible)
        {
            IntPtr memory = Marshal.AllocHGlobal(Marshal.SizeOf(mix));
            try
            {
                Marshal.StructureToPtr(mix, memory, false);
                mask = Marshal.ReadInt32(memory, 20);
            }
            finally { Marshal.FreeHGlobal(memory); }
        }
        return mask != 0 ? mask : mix.Channels switch { 1 => 4, 2 => 3, _ => (1 << mix.Channels) - 1 };
    }

    // WAVEFORMATEXTENSIBLE, which can name the valid bits inside a wider sample.
    internal static WaveFormat Describe(int rate, int channels, int mask, SampleType samples)
    {
        IntPtr memory = Marshal.AllocHGlobal(40);
        try
        {
            int frameBytes = channels * samples.Bits / 8;
            Marshal.WriteInt16(memory, 0, unchecked((short)0xFFFE));
            Marshal.WriteInt16(memory, 2, (short)channels);
            Marshal.WriteInt32(memory, 4, rate);
            Marshal.WriteInt32(memory, 8, rate * frameBytes);
            Marshal.WriteInt16(memory, 12, (short)frameBytes);
            Marshal.WriteInt16(memory, 14, (short)samples.Bits);
            Marshal.WriteInt16(memory, 16, 22);
            Marshal.WriteInt16(memory, 18, (short)samples.ValidBits);
            Marshal.WriteInt32(memory, 20, mask);
            Marshal.Copy((samples.Floating ? FloatSamples : PcmSamples).ToByteArray(), 0, memory + 24, 16);
            return WaveFormat.MarshalFromPtr(memory);
        }
        finally { Marshal.FreeHGlobal(memory); }
    }

    // Sends `frames` of interleaved mono or stereo float audio to the device buffer.
    internal void Write(float[] samples, int channels, int frames, IntPtr buffer)
    {
        int bytes = frames * Format.BlockAlign;
        Encode(samples, channels, frames, encoded, Format.Channels, Samples);
        Marshal.Copy(encoded, 0, buffer, bytes);
    }

    // Channels the mixer does not fill stay silent.
    internal static void Encode(ReadOnlySpan<float> samples, int channels, int frames, Span<byte> output, int outputChannels, SampleType type)
    {
        int sampleBytes = type.Bits / 8, frameBytes = outputChannels * sampleBytes;
        int used = Math.Min(channels, outputChannels);
        output[..(frames * frameBytes)].Clear();
        long limit = 1L << (type.ValidBits - 1);
        for (int frame = 0; frame < frames; frame++)
        for (int channel = 0; channel < used; channel++)
        {
            float sample = samples[frame * channels + channel];
            if (!float.IsFinite(sample)) sample = 0;
            var slot = output.Slice(frame * frameBytes + channel * sampleBytes, sampleBytes);
            if (type.Floating)
            {
                BinaryPrimitives.WriteSingleLittleEndian(slot, Math.Clamp(sample, -1, 1));
                continue;
            }
            long value = Math.Clamp((long)Math.Round(sample * (double)limit), -limit, limit - 1) << (type.Bits - type.ValidBits);
            for (int index = 0; index < sampleBytes; index++) slot[index] = (byte)(value >> (8 * index));
        }
    }
}
