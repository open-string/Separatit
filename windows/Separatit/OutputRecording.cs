using System.Buffers;
using System.Diagnostics;
using System.IO;
using System.Threading.Channels;
using NAudio.Wave;

namespace Separatit;

internal sealed class RecordingTake(string path)
{
    internal string Path { get; } = path;

    internal void Save(string destination)
    {
        string stage = System.IO.Path.Combine(System.IO.Path.GetDirectoryName(destination)!, $".Separatit-{Guid.NewGuid():N}.wav");
        try
        {
            File.Copy(Path, stage);
            // The save dialog confirms replacements. Keep the take until the copy is in place.
            File.Move(stage, destination, overwrite: true);
            TryDelete(Path);
        }
        finally { TryDelete(stage); }
    }

    internal void Discard() => File.Delete(Path);

    internal static void TryDelete(string file)
    {
        try { File.Delete(file); }
        catch (IOException error) { Debug.WriteLine(error); }
        catch (UnauthorizedAccessException error) { Debug.WriteLine(error); }
    }
}

internal sealed class OutputRecording
{
    private readonly int samplesPerBlock;
    private readonly Channel<float[]> blocks = Channel.CreateBounded<float[]>(new BoundedChannelOptions(512)
    {
        SingleReader = true,
        FullMode = BoundedChannelFullMode.Wait
    });
    private readonly Task<RecordingTake?> completed;
    private int stopRequested;

    internal OutputRecording(int samplesPerBlock)
    {
        this.samplesPerBlock = samplesPerBlock;
        string path = Path.Combine(Path.GetTempPath(), $"Separatit-{Guid.NewGuid():N}.wav");
        WaveFileWriter writer;
        try { writer = new WaveFileWriter(path, AudioMixer.MixFormat); }
        catch { RecordingTake.TryDelete(path); throw; }
        completed = Task.Run(() => WriteTake(writer, path));
    }

    // No disk access on the mixer thread. Stop the take if storage cannot keep up.
    internal bool Append(float[] mix, bool splitVirtualTracks)
    {
        if (Volatile.Read(ref stopRequested) != 0) return false;
        var block = ArrayPool<float>.Shared.Rent(samplesPerBlock);
        if (splitVirtualTracks)
        {
            // The virtual output can carry the mic and backing on separate channels.
            for (int i = 0; i < samplesPerBlock; i += 2)
                block[i] = block[i + 1] = Math.Clamp(mix[i] + mix[i + 1], -1, 1);
        }
        else mix.AsSpan().CopyTo(block);
        if (blocks.Writer.TryWrite(block)) return true;
        ArrayPool<float>.Shared.Return(block);
        return false;
    }

    internal bool Stop()
    {
        if (Interlocked.Exchange(ref stopRequested, 1) != 0) return false;
        blocks.Writer.TryComplete();
        return true;
    }

    internal Task<RecordingTake?> Finish()
    {
        Stop();
        return completed;
    }

    private async Task<RecordingTake?> WriteTake(WaveFileWriter writer, string path)
    {
        bool wroteAudio = false;
        bool keep = false;
        try
        {
            using (writer)
            {
                await foreach (var block in blocks.Reader.ReadAllAsync())
                {
                    try
                    {
                        writer.WriteSamples(block, 0, samplesPerBlock);
                        wroteAudio = true;
                    }
                    finally { ArrayPool<float>.Shared.Return(block); }
                }
            }
            keep = wroteAudio;
            return keep ? new RecordingTake(path) : null;
        }
        finally
        {
            blocks.Writer.TryComplete();
            while (blocks.Reader.TryRead(out var block)) ArrayPool<float>.Shared.Return(block);
            if (!keep) RecordingTake.TryDelete(path);
        }
    }
}
