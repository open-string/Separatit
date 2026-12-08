namespace Separatit;

// A route borrows the prepared stream until its audio loop has stopped. Only a
// subsequent route resets the clock and recurrent state; the weights stay loaded.
internal sealed class PreparedSeparator : IDisposable
{
    private readonly object gate = new();
    private IntPtr stream;
    private EngineMode preparedMode;
    private bool borrowed, needsReset, disposed;
    private int generation;

    internal Task Preload(EngineMode mode)
    {
        int request = Interlocked.Increment(ref generation);
        return Task.Run(() =>
        {
            lock (gate)
            {
                if (disposed || borrowed || request != Volatile.Read(ref generation)) return;
                try { Prepare(mode); }
                catch (Exception error) { System.Diagnostics.Debug.WriteLine(error); }
            }
        });
    }

    internal IntPtr Acquire(EngineMode mode)
    {
        Interlocked.Increment(ref generation);
        lock (gate)
        {
            ObjectDisposedException.ThrowIf(disposed, this);
            if (borrowed) throw new InvalidOperationException("The previous audio route is still using the separator.");
            Prepare(mode);
            if (needsReset && NativeAudio.sep_split_reset(stream) != 0)
            {
                Clear();
                Prepare(mode);
            }
            borrowed = needsReset = true;
            return stream;
        }
    }

    internal void Release()
    {
        lock (gate) borrowed = false;
    }

    private void Prepare(EngineMode mode)
    {
        EngineMode device = NativeAudio.ResolveEngine(mode);
        if (stream != IntPtr.Zero && preparedMode == device) return;
        Clear();
        stream = NativeAudio.OpenDevice(device);
        preparedMode = device;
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
