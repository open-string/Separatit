using System.IO;
using System.Runtime.InteropServices;
using NAudio.Wave;
using NAudio.Wave.SampleProviders;

namespace Separatit;

internal static partial class Program
{
    private static object VerifyRecordingTimeline()
    {
        foreach (bool directMonitor in new[] { false, true })
        {
            var take = new OutputRecording();
            bool recording = false;
            var render = new RenderBuffer(directMonitor, (samples, offset, count) =>
            {
                if (recording) Check(take.Append(samples.AsSpan(offset, count), false), "Could not append rendered samples.");
            });
            const int frames = AudioMixer.FramesPerBlock;
            var monitor = new float[frames * 2];
            var recorded = new float[frames * 2];
            monitor[30 * 2] = recorded[30 * 2] = .5f; // backing attack
            recorded[30 * 2 + 1] = .25f; // live note on the same frame
            if (!directMonitor) monitor[30 * 2 + 1] = .25f;

            var devicePacket = new float[(frames + 20) * 2];
            render.Write(new float[frames * 2], directMonitor ? new float[frames * 2] : null);
            render.Read(devicePacket, 0, frames * 2); // Output delivered before Record was pressed.
            render.Write(monitor, directMonitor ? recorded : null);
            recording = true;
            render.Read(devicePacket, 0, 100);
            render.Read(devicePacket, 100, devicePacket.Length - 100);
            render.Write(monitor, directMonitor ? recorded : null); // Still queued when Stop is pressed.
            recording = false;
            var file = take.Finish().GetAwaiter().GetResult() ?? throw new InvalidOperationException("No rendered take.");
            try
            {
                using var wave = new WaveFileReader(file.Path);
                Check(wave.SampleCount == frames + 20, "A render gap or variable-size packet changed the WAV length.");
                for (int frame = 0; frame < wave.SampleCount; frame++)
                {
                    var stereo = wave.ReadNextSampleFrame();
                    float expectedRight = directMonitor && frame == 30 ? .25f : devicePacket[frame * 2 + 1];
                    Check(stereo[0] == devicePacket[frame * 2] && stereo[1] == expectedRight,
                        "The WAV diverged from the rendered timeline or duplicated the instrument attack.");
                }
                Check(devicePacket[61] == (directMonitor ? 0 : .25f), "Direct monitoring must remove live sound only from the app's playback.");
            }
            finally { file.Discard(); }
        }

        float worstStep = Math.Max(CheckCaptureContinuity(48000), CheckCaptureContinuity(44100));
        return new { status = "passed", wavMatchesRenderTimeline = true, directMonitorSingleAttack = true, worstGapStep = worstStep };
    }

    private static float CheckCaptureContinuity(int rate)
    {
        var format = WaveFormat.CreateIeeeFloatWaveFormat(rate, 2);
        var buffer = new CaptureBuffer(format, 60, 12);
        var samples = Enumerable.Repeat(.5f, rate / 100 * 2).ToArray();
        byte[] packet = MemoryMarshal.AsBytes(samples.AsSpan()).ToArray();
        ISampleProvider capture = new ContinuousCapture(buffer, buffer.ToSampleProvider(), rate != AudioMixer.Rate);
        if (rate != AudioMixer.Rate) capture = new WdlResamplingSampleProvider(capture, AudioMixer.Rate);
        var read = new float[AudioMixer.FramesPerBlock * 2];
        double nextPacket = 0;
        float last = 0, worstStep = 0;
        bool recovered = false;
        for (int block = 0; block < 600; block++)
        {
            double now = block * AudioMixer.FramesPerBlock / (double)AudioMixer.Rate;
            while (nextPacket <= now)
            {
                // A device underrun, followed by a packet burst after capture resumes.
                if (nextPacket is < 1 or > 1.04) buffer.Write(packet, packet.Length);
                nextPacket += .010002;
            }
            if (block == 300)
                for (int i = 0; i < 12; i++) buffer.Write(packet, packet.Length);
            capture.Read(read, 0, read.Length);
            for (int i = 0; i < read.Length; i += 2)
            {
                worstStep = Math.Max(worstStep, Math.Abs(read[i] - last));
                last = read[i];
            }
            recovered |= block > 300 && read[^2] > .49f;
        }
        Check(recovered && buffer.ReadVersion > 0 && worstStep < .015f,
            $"The {rate} Hz capture path failed to recover smoothly after gaps/overflow (step {worstStep}).");

        var latest = new CaptureBuffer(format, 60, 12);
        for (int i = 0; i < 8; i++) latest.Write(packet, packet.Length);
        Array.Fill(samples, -.25f);
        byte[] newest = MemoryMarshal.AsBytes(samples.AsSpan()).ToArray();
        for (int i = 0; i < 6; i++) latest.Write(newest, newest.Length);
        var first = new byte[newest.Length];
        Check(latest.Read(first, 0, first.Length) == first.Length && first.SequenceEqual(newest),
            "Overflow must discard older input rather than replay it before recent input.");
        return worstStep;
    }
}
