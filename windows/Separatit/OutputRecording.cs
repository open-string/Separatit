using System.Buffers;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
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
    private readonly record struct Block(byte[] Bytes, int Length);
    private readonly Channel<Block> blocks = Channel.CreateBounded<Block>(new BoundedChannelOptions(512)
    {
        SingleReader = true,
        FullMode = BoundedChannelFullMode.Wait
    });
    private readonly Task<RecordingTake?> completed;
    private int stopRequested;

    internal OutputRecording()
    {
        string path = Path.Combine(Path.GetTempPath(), $"Separatit-{Guid.NewGuid():N}.wav");
        WaveFileWriter writer;
        try { writer = new WaveFileWriter(path, AudioMixer.MixFormat); }
        catch { RecordingTake.TryDelete(path); throw; }
        completed = Task.Run(() => WriteTake(writer, path));
    }

    // No disk access on the mixer thread. Stop the take if storage cannot keep up.
    internal bool Append(ReadOnlySpan<float> mix, bool splitVirtualTracks)
    {
        if (Volatile.Read(ref stopRequested) != 0) return false;
        if (mix.IsEmpty) return true;
        int length = mix.Length * sizeof(float);
        var bytes = ArrayPool<byte>.Shared.Rent(length);
        if (splitVirtualTracks)
        {
            // The virtual output can carry the mic and backing on separate channels.
            var stereo = MemoryMarshal.Cast<byte, float>(bytes.AsSpan(0, length));
            for (int i = 0; i < mix.Length; i += 2)
                stereo[i] = stereo[i + 1] = Math.Clamp(mix[i] + mix[i + 1], -1, 1);
        }
        else MemoryMarshal.AsBytes(mix).CopyTo(bytes);
        if (blocks.Writer.TryWrite(new Block(bytes, length))) return true;
        ArrayPool<byte>.Shared.Return(bytes);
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
                        writer.Write(block.Bytes, 0, block.Length);
                        wroteAudio = true;
                    }
                    finally { ArrayPool<byte>.Shared.Return(block.Bytes); }
                }
            }
            keep = wroteAudio;
            return keep ? new RecordingTake(path) : null;
        }
        finally
        {
            blocks.Writer.TryComplete();
            while (blocks.Reader.TryRead(out var block)) ArrayPool<byte>.Shared.Return(block.Bytes);
            if (!keep) RecordingTake.TryDelete(path);
        }
    }
}
