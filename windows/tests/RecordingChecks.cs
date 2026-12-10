using System.Runtime.InteropServices;
using NAudio.Wave;
using NAudio.Wave.SampleProviders;

namespace Separatit;

internal static partial class Program
{
    private static object VerifyRecordingTimeline()
    {
        CheckAlignedTake();
        CheckBlockPump();
        CheckCaptureTimestamps();
        CheckCaptureFormats();
        CheckExclusiveFormats();
        double liveDelay = CheckMonitoringBudget(128), shortRenderDelay = CheckMonitoringBudget(64);
        Check(shortRenderDelay < liveDelay, "A one-block render period did not reduce monitoring delay.");
        var steady = SimulateCapture(48000, 1, jitterMs: 0);
        var jittered = SimulateCapture(48000, 1, jitterMs: 3);
        var fast = SimulateCapture(48000, 1.002, jitterMs: 1);
        var slow = SimulateCapture(48000, .998, jitterMs: 1);
        var resampled = SimulateCapture(44100, 1, jitterMs: 1);
        var gap = SimulateCapture(48000, 1, jitterMs: 0, gap: true);
        foreach (var run in new[] { steady, jittered, fast, slow, resampled, gap })
            Check(run.WorstStep < .05f, $"Capture output jumped by {run.WorstStep} ({run.Name}).");
        foreach (var run in new[] { steady, jittered, fast, slow, resampled, gap })
            Check(run.LateUnderruns == 0, $"Capture underran after settling ({run.Name}).");
        foreach (var run in new[] { steady, jittered, fast, slow, resampled, gap })
            Check(run.MaxDelayMs < 45, $"Capture delay grew to {run.MaxDelayMs:F1} ms ({run.Name}).");
        Check(steady.RateCorrections == 0, "A steady input must not be rate-adjusted.");
        Check(fast.RateCorrections > 0 && slow.RateCorrections > 0, "Clock drift was not corrected.");
        Check(gap.Underruns > 0 && gap.Recovered, "The input did not recover after a gap.");
        return new
        {
            status = "passed",
            recordedAttackAligned = true,
            writesOnlySubmittedFrames = true,
            simulatedPeakMonitoringMs = liveDelay,
            simulatedPeakShortRenderMs = shortRenderDelay,
            captureDelayMs = new { steady = steady.MaxDelayMs, jittered = jittered.MaxDelayMs, fast = fast.MaxDelayMs, slow = slow.MaxDelayMs },
            worstStep = new[] { steady, jittered, fast, slow, resampled, gap }.Max(run => run.WorstStep)
        };
    }

    private static double CheckMonitoringBudget(int renderPeriod)
    {
        const int rate = AudioMixer.Rate, packet = 128, block = MonitoringBuffer.MixerFrames;
        Check(MonitoringBuffer.SelectPeriod(rate, 48, 48, 480) == 96 &&
              MonitoringBuffer.SelectPeriod(rate, 48, 48, 480, render: true) == 96 &&
              MonitoringBuffer.SelectPeriod(rate, 16, 16, 512, render: true) == block &&
              MonitoringBuffer.SelectPeriod(44100, 4, 48, 448) == 92 &&
              MonitoringBuffer.SelectPeriod(rate, 128, 128, 512, render: true) == packet &&
              MonitoringBuffer.SelectPeriod(rate, 48, 192, 100) == 0, "Invalid WASAPI period negotiation.");
        int size = renderPeriod * 2;
        int target = MonitoringBuffer.OutputTarget(renderPeriod, size);
        int ceiling = MonitoringBuffer.OutputCeiling(renderPeriod, size);
        Check(target == renderPeriod * 5 / 4 && ceiling == renderPeriod * 3 / 2 &&
              MonitoringBuffer.OutputTarget(renderPeriod, renderPeriod) == renderPeriod,
            "Monitoring queued more than the allowed render lead.");

        double worst = 0;
        foreach (int captureRate in new[] { 48000, 44100 })
        foreach (double ratio in new[] { .998, 1, 1.002 })
        {
            var queue = new CaptureQueue(WaveFormat.CreateIeeeFloatWaveFormat(captureRate, 2), -1,
                MonitoringBuffer.CaptureMarginMs, MonitoringBuffer.MaxCaptureMarginMs, live: true);
            ISampleProvider source = captureRate == rate ? queue : new WdlResamplingSampleProvider(queue, rate);
            int capturePacket = captureRate == rate ? packet : 116;
            var read = new float[block * 2];
            var packetBytes = new byte[capturePacket * 8];
            var random = new Random(11);
            double packetDuration = capturePacket / (captureRate * ratio);
            double firstCaptured = 0;
            double nextArrival = packetDuration;
            for (int played = 0; played < 12 * rate; played += renderPeriod)
            {
                double now = played / (double)rate + .0013;
                while (nextArrival <= now)
                {
                    queue.Write(packetBytes, capturePacket, false, (long)(firstCaptured * AudioClock.Second));
                    firstCaptured += packetDuration;
                    nextArrival = firstCaptured + packetDuration + random.NextDouble() * .0004;
                }
                for (int offset = 0; offset < renderPeriod; offset += block)
                {
                    source.Read(read, 0, read.Length);
                    if (now <= 1 || queue.LastFrameTime == long.MinValue) continue;
                    // Include one engine period behind the padding to model the output device.
                    double lastHeard = now + (ceiling + offset + block - 1) / (double)rate;
                    worst = Math.Max(worst, (lastHeard - queue.LastFrameTime / (double)AudioClock.Second) * 1000);
                }
            }
            Check(queue.LastFrameTime != long.MinValue && queue.Underruns <= 1,
                $"Monitoring did not keep up at {captureRate} Hz and clock ratio {ratio}.");
        }
        Check(worst <= 12, $"The simulated microphone monitoring path used {worst:F2} ms.");
        return worst;
    }

    // A note played against a backing attack arrives a round trip later. The take puts them together.
    private static void CheckAlignedTake()
    {
        const int block = MonitoringBuffer.MixerFrames, delay = 500;
        var aligner = new RecordAligner();
        const long captureEnd = 1_000_000;
        long hearStart = captureEnd + (delay - block + 1) * AudioClock.Second / AudioMixer.Rate;
        aligner.MeasureDelay(captureEnd, hearStart, block);
        Check(aligner.Delay == delay, "Capture and render timestamps produced the wrong delay.");
        var bed = new float[block * 2];
        var live = new float[block * 2];
        var output = new float[block * 2];
        for (int start = 0; start < 1200; start += block)
        {
            Array.Clear(bed);
            Array.Clear(live);
            if (start <= 300 && 300 < start + block) bed[(300 - start) * 2] = bed[(300 - start) * 2 + 1] = .5f;
            if (start <= 300 + delay && 300 + delay < start + block) live[(300 + delay - start) * 2] = .25f;
            aligner.Mix(bed, live, output);
            for (int frame = 0; frame < block; frame++)
            {
                bool attack = start + frame == 300 + delay;
                Check(output[frame * 2] == (attack ? .75f : 0) && output[frame * 2 + 1] == (attack ? .5f : 0),
                    "The take did not line up the live note with the backing that was heard.");
            }
        }

        // A changed round trip crossfades the backing instead of jumping.
        var moving = new RecordAligner();
        moving.SetDelay(400);
        float previous = 0, worst = 0;
        long frameIndex = 0;
        for (int round = 0; round < 40; round++)
        {
            for (int frame = 0; frame < block; frame++, frameIndex++)
                bed[frame * 2] = bed[frame * 2 + 1] = .5f * MathF.Sin(2 * MathF.PI * 220 * frameIndex / AudioMixer.Rate);
            Array.Clear(live);
            if (round == 20) moving.SetDelay(700);
            moving.Mix(bed, live, output);
            for (int frame = 0; frame < block; frame++)
            {
                if (round > 4) worst = Math.Max(worst, Math.Abs(output[frame * 2] - previous));
                previous = output[frame * 2];
            }
        }
        Check(moving.Delay == 700 && worst < .04f, $"Changing the take delay jumped by {worst}.");
    }

    // Device requests of any size become whole mixer blocks with their stream positions.
    private static void CheckBlockPump()
    {
        const int block = AudioMixer.FramesPerBlock;
        long rendered = 0;
        var starts = new List<long>();
        var pump = new BlockPump(2, (samples, recording, streamFrame) =>
        {
            starts.Add(streamFrame);
            for (int frame = 0; frame < block; frame++)
            {
                int i = frame * 2;
                samples[i] = samples[i + 1] = rendered++;
                recording[i] = samples[i];
                recording[i + 1] = -samples[i + 1];
            }
        });
        long position = 5000;
        long expected = 0;
        foreach (int frames in new[] { 480, 100, 7, 1000, 256, 300, 1 })
        {
            var output = new float[frames * 2];
            var recording = new float[frames * 2];
            pump.Fill(output, recording, frames, position);
            for (int frame = 0; frame < frames; frame++, expected++)
            {
                Check(output[frame * 2] == expected && output[frame * 2 + 1] == expected, "The output skipped or repeated mixer frames.");
                Check(recording[frame * 2] == expected && recording[frame * 2 + 1] == -expected,
                    "The recording skipped or repeated a portion of the device request.");
            }
            position += frames;
        }
        Check(starts.Select((start, index) => start == 5000 + index * block).All(match => match),
            "A mixer block was told the wrong stream position.");

        var mono = new BlockPump(1, (samples, recording, _) =>
        {
            for (int frame = 0; frame < block; frame++) { samples[frame * 2] = .5f; samples[frame * 2 + 1] = .25f; }
            Array.Fill(recording, .375f);
            recording[7 * 2] = .75f;
        });
        var single = new float[10];
        var takeSamples = new float[20];
        mono.Fill(single, takeSamples, 10, 0);
        Check(single.All(value => value == .375f), "A mono output must average both channels.");
        var recorder = new OutputRecording();
        Check(recorder.Append(takeSamples, false), "Could not write the device packet to the WAV.");
        var take = recorder.Finish().GetAwaiter().GetResult() ?? throw new InvalidOperationException("A submitted packet produced no take.");
        try
        {
            using var wave = new WaveFileReader(take.Path);
            Check(wave.SampleCount == 10, "The WAV included frames from a block that had not been submitted.");
            for (int frame = 0; frame < wave.SampleCount; frame++)
            {
                var recorded = wave.ReadNextSampleFrame();
                Check(recorded[0] == (frame == 7 ? .75f : .375f) && recorded[1] == .375f,
                    "The instrument must appear once in the take while the output remains backing only in direct-monitor mode.");
            }
        }
        finally { take.Discard(); }
    }

    private static void CheckCaptureTimestamps()
    {
        const long now = 40 * AudioClock.Second;
        Check(AudioClock.IsRecent(now - 5000, now) && !AudioClock.IsRecent(0, now) &&
              !AudioClock.IsRecent(long.MinValue, now) && !AudioClock.IsRecent(now - 2 * AudioClock.Second, now),
            "Device clocks must be close to the same performance counter used by the mixer.");
        var queue = new CaptureQueue(WaveFormat.CreateIeeeFloatWaveFormat(48000, 2), -1, 4, 40);
        var packet = new byte[480 * 8];
        for (int i = 0; i < 3; i++) queue.Write(packet, 480, false, i * 100_000L);
        var read = new float[256 * 2];
        queue.Read(read, 0, read.Length);
        // Only a read, the 4 ms margin and one packet stay queued: frames 512–767 of 1440.
        long expected = 100_000 + (767 - 480) * AudioClock.Second / 48000;
        Check(Math.Abs(queue.LastFrameTime - expected) <= 1 && queue.QueuedFrames == 1440 - 768,
            $"Capture time {queue.LastFrameTime} does not match the frame read ({expected}).");

        // Current packets must not shift older queued frames onto a new clock anchor.
        queue.Write(packet, 480, false, 340_000);
        queue.Read(read, 0, read.Length);
        expected = 200_000 + (1023 - 960) * AudioClock.Second / 48000;
        Check(queue.LastFrameTime == expected, "A later packet changed the timestamps of earlier audio.");

        queue.Write(packet, 480, false, 800_000, discontinuity: true);
        queue.Read(read, 0, read.Length);
        Check(queue.LastFrameTime == long.MinValue, "A device discontinuity replayed audio from before the gap.");
        queue.Write(packet, 480, false, 900_000);
        queue.Read(read, 0, read.Length);
        Check(queue.LastFrameTime >= 800_000, "The first audio after a device discontinuity kept an old timestamp.");
    }

    private static void CheckCaptureFormats()
    {
        // Four 16-bit channels; the third carries the instrument.
        var format = new WaveFormat(48000, 16, 4);
        var packet = new byte[480 * 8];
        for (int frame = 0; frame < 480; frame++)
        {
            BitConverter.TryWriteBytes(packet.AsSpan(frame * 8 + 4), (short)8192);
            BitConverter.TryWriteBytes(packet.AsSpan(frame * 8), (short)-16384);
        }
        var queue = new CaptureQueue(format, 2, 4, 40);
        for (int i = 0; i < 4; i++) queue.Write(packet, 480, false, long.MinValue);
        var read = new float[256 * 2];
        queue.Read(read, 0, read.Length);
        Check(read[^1] == .25f && read[^2] == .25f, "The selected input channel was not used on both sides.");

        // A stalled reader keeps the newest input.
        var stereo = WaveFormat.CreateIeeeFloatWaveFormat(48000, 2);
        var latest = new CaptureQueue(stereo, -1, 4, 40);
        var samples = new float[480 * 2];
        Array.Fill(samples, .5f);
        byte[] older = MemoryMarshal.AsBytes(samples.AsSpan()).ToArray();
        Array.Fill(samples, -.25f);
        byte[] newer = MemoryMarshal.AsBytes(samples.AsSpan()).ToArray();
        for (int i = 0; i < 100; i++) latest.Write(older, 480, false, long.MinValue);
        for (int i = 0; i < 50; i++) latest.Write(newer, 480, false, long.MinValue);
        latest.Read(read, 0, read.Length);
        Check(read[^1] == -.25f && read[^2] == -.25f, "Overflow must discard older input rather than replay it.");
    }

    // Every sample type an exclusive stream can negotiate must reach the device, and come back from it, unchanged.
    private static void CheckExclusiveFormats()
    {
        const int frames = 480;
        var played = new float[frames * 2];
        for (int frame = 0; frame < frames; frame++)
        {
            played[frame * 2] = .5f;
            played[frame * 2 + 1] = -.25f;
        }
        foreach (var type in ExclusiveAudio.SampleTypes)
        {
            // Four device channels; the mixer only fills the first two.
            var format = ExclusiveAudio.Describe(48000, 4, 0x33, type);
            int frameBytes = type.Bits / 2;
            Check(format is WaveFormatExtensible && format.SampleRate == 48000 && format.Channels == 4 &&
                  format.BitsPerSample == type.Bits && format.BlockAlign == frameBytes &&
                  format.AverageBytesPerSecond == 48000 * frameBytes, $"Wrong exclusive format for {type}.");
            var packet = new byte[frames * frameBytes];
            Array.Fill(packet, (byte)0x55);
            ExclusiveAudio.Encode(played, 2, frames, packet, 4, type);
            for (int frame = 0; frame < frames; frame++)
            for (int index = frameBytes / 2; index < frameBytes; index++)
                Check(packet[frame * frameBytes + index] == 0, $"Unused device channels were not silent ({type}).");

            var queue = new CaptureQueue(format, -1, 4, 40);
            for (int i = 0; i < 4; i++) queue.Write(packet, frames, false, long.MinValue);
            var read = new float[256 * 2];
            queue.Read(read, 0, read.Length);
            float tolerance = 2f / (1L << (type.ValidBits - 1));
            Check(Math.Abs(read[^2] - .5f) <= tolerance && Math.Abs(read[^1] + .25f) <= tolerance,
                $"Exclusive samples changed on the way through ({type}): {read[^2]}, {read[^1]}.");
        }

        // Levels past full scale clip instead of wrapping around.
        var loud = new byte[3 * 2];
        ExclusiveAudio.Encode([2f, -2f, float.NaN], 1, 3, loud, 1, new ExclusiveAudio.SampleType(16, 16, false));
        Check(BitConverter.ToInt16(loud, 0) == short.MaxValue && BitConverter.ToInt16(loud, 2) == short.MinValue &&
              BitConverter.ToInt16(loud, 4) == 0, "Exclusive output did not clip at full scale.");
        var padded = new byte[4];
        ExclusiveAudio.Encode([-1f], 1, 1, padded, 1, new ExclusiveAudio.SampleType(32, 24, false));
        Check(BitConverter.ToInt32(padded, 0) == int.MinValue, "24-bit samples must sit at the top of a 32-bit container.");

        // A played instrument gets a short mixer block and the low-latency output, not the 256-frame default.
        var keys = new Route(0, "cable", "speakers", true, true, null, 0, -1, true, null, false, ExclusiveAudio: true);
        var microphone = keys with { Input = "microphone", ComputerKeys = false };
        Check(keys.PlaysInstrument && keys.ExclusiveOutput && !keys.ExclusiveInput &&
              microphone.ExclusiveOutput && microphone.ExclusiveInput, "Exclusive mode was not requested for live monitoring.");
        // Without the mixer in between, taking the output would silence the music the player hears.
        Check(!(keys with { IsolationEndpoint = null }).ExclusiveOutput && (microphone with { IsolationEndpoint = null }).ExclusiveInput &&
              !(microphone with { SendToCable = true }).ExclusiveInput && !(microphone with { RecordInputOnly = true }).ExclusiveOutput &&
              !(microphone with { ExclusiveAudio = false }).ExclusiveOutput && !(microphone with { Jam = false }).ExclusiveInput,
            "Exclusive mode was requested where it would cut off other audio.");
    }

    private sealed record CaptureRun(string Name, float WorstStep, int Underruns, int LateUnderruns, int RateCorrections, double MaxDelayMs, bool Recovered);

    // Packets arrive every 10 ms with optional jitter and clock drift; the mixer reads 256-frame blocks.
    private static CaptureRun SimulateCapture(int rate, double clockRatio, double jitterMs, bool gap = false)
    {
        string name = $"{rate} Hz, clock ×{clockRatio}, jitter {jitterMs} ms{(gap ? ", gap" : "")}";
        var queue = new CaptureQueue(WaveFormat.CreateIeeeFloatWaveFormat(rate, 2), -1, 4, 40);
        ISampleProvider source = rate == AudioMixer.Rate ? queue : new WdlResamplingSampleProvider(queue, AudioMixer.Rate);
        var random = new Random(7);
        int packetFrames = rate / 100;
        var samples = new float[packetFrames * 2];
        var bytes = new byte[packetFrames * 8];
        long captured = 0;
        double nextPacket = .002;
        var read = new float[AudioMixer.FramesPerBlock * 2];
        float previous = 0, worst = 0;
        int lateUnderruns = 0, settledUnderruns = 0;
        double maxDelay = 0;
        bool recovered = false;
        const double seconds = 12;
        var pending = new PriorityQueue<double, double>();
        for (int block = 0; block * AudioMixer.FramesPerBlock < AudioMixer.Rate * seconds; block++)
        {
            double now = block * AudioMixer.FramesPerBlock / (double)AudioMixer.Rate;
            while (nextPacket <= now + .05)
            {
                double arrival = nextPacket + .01 + random.NextDouble() * jitterMs / 1000;
                pending.Enqueue(nextPacket, arrival);
                nextPacket += .01 / clockRatio;
            }
            while (pending.TryPeek(out double start, out double arrival) && arrival <= now)
            {
                pending.Dequeue();
                bool dropped = gap && start > 6 && start < 6.05;
                for (int frame = 0; frame < packetFrames; frame++, captured++)
                    samples[frame * 2] = samples[frame * 2 + 1] = .5f * MathF.Sin(2 * MathF.PI * 440 * captured / rate);
                if (dropped) continue;
                MemoryMarshal.AsBytes(samples.AsSpan()).CopyTo(bytes);
                queue.Write(bytes, packetFrames, false, (long)(start * AudioClock.Second));
            }
            int before = queue.Underruns;
            source.Read(read, 0, read.Length);
            if (now > 2 && queue.Underruns > before) lateUnderruns++;
            if (now > 7 && queue.Underruns > before) settledUnderruns++;
            for (int i = 0; i < read.Length; i += 2)
            {
                if (now > .5) worst = Math.Max(worst, Math.Abs(read[i] - previous));
                previous = read[i];
            }
            if (now > 1 && queue.LastFrameTime != long.MinValue)
                maxDelay = Math.Max(maxDelay, (now + (double)AudioMixer.FramesPerBlock / AudioMixer.Rate
                    - queue.LastFrameTime / (double)AudioClock.Second) * 1000);
            recovered |= now > 6.2 && Math.Abs(read[^2]) > .1f;
        }
        return new CaptureRun(name, worst, queue.Underruns, gap ? settledUnderruns : lateUnderruns, queue.RateCorrections, maxDelay, recovered);
    }
}
