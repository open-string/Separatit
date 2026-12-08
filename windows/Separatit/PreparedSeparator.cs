namespace Separatit;

// A route borrows the prepared stream until its audio loop has stopped. Only a
// subsequent route resets the clock and recurrent state; the weights stay loaded.
internal sealed class PreparedSeparator : IDisposable
{
    private readonly object gate = new();
    private IntPtr stream;
    private bool cpu, borrowed, needsReset, disposed;
    private int generation;

    internal Task Preload(bool preferCpu)
    {
        int request = Interlocked.Increment(ref generation);
        return Task.Run(() =>
        {
            lock (gate)
            {
                if (disposed || borrowed || request != Volatile.Read(ref generation)) return;
                try { Prepare(preferCpu); }
                catch (Exception error) { System.Diagnostics.Debug.WriteLine(error); }
            }
        });
    }

    internal IntPtr Acquire(bool preferCpu)
    {
        Interlocked.Increment(ref generation);
        lock (gate)
        {
            ObjectDisposedException.ThrowIf(disposed, this);
            if (borrowed) throw new InvalidOperationException("The previous audio route is still using the separator.");
            Prepare(preferCpu);
            if (needsReset && NativeAudio.sep_split_reset(stream) != 0)
            {
                Clear();
                Prepare(preferCpu);
            }
            borrowed = needsReset = true;
            return stream;
        }
    }

    internal void Release()
    {
        lock (gate) borrowed = false;
    }

    private void Prepare(bool preferCpu)
    {
        if (stream != IntPtr.Zero && cpu == preferCpu) return;
        Clear();
        stream = NativeAudio.OpenSelectedSeparator(preferCpu);
        cpu = preferCpu;
    }

    private void Clear()
    {
        if (stream != IntPtr.Zero) NativeAudio.sep_split_close(stream);
        stream = IntPtr.Zero;
        needsReset = false;
    }

    public void Dispose()
    {
        lock (gate) { disposed = true; Clear(); }
    }
}
