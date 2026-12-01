using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using NAudio.Wave;

namespace Seperatit;

internal static class NativeAudio
{
    private const string Dll = "seperatit_native.dll";

    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    private static extern IntPtr sep_split_open([MarshalAs(UnmanagedType.LPUTF8Str)] string path, byte[] error, int length);
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern void sep_split_close(IntPtr stream);
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern int sep_split_delay(IntPtr stream);
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern long sep_split_starved(IntPtr stream);
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern int sep_split_process(IntPtr stream, [In] float[] left, [In] float[] right, int frames, [Out] float[] output);

    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    private static extern IntPtr sep_capture_open(uint pid, int include, byte[] error, int length);
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern void sep_capture_close(IntPtr capture);
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern int sep_capture_read(IntPtr capture, [Out] float[] destination, int frames);

    internal static IntPtr OpenSeparator(string path)
    {
        if (RuntimeInformation.ProcessArchitecture == Architecture.X64 && !System.Runtime.Intrinsics.X86.Avx2.IsSupported)
            throw new PlatformNotSupportedException("Balanced separation on Windows x64 requires AVX2.");
        return Open(error => sep_split_open(path, error, error.Length));
    }

    internal static IntPtr OpenCapture(uint pid) =>
        Open(error => sep_capture_open(pid == 0 ? (uint)Environment.ProcessId : pid, pid == 0 ? 0 : 1, error, error.Length));

    private static IntPtr Open(Func<byte[], IntPtr> open)
    {
        var error = new byte[1024];
        var handle = open(error);
        if (handle != IntPtr.Zero) return handle;
        var terminator = Array.IndexOf(error, (byte)0);
        throw new InvalidOperationException(Encoding.UTF8.GetString(error, 0, terminator < 0 ? error.Length : terminator));
    }
}

internal sealed class ProcessAudio : ISampleProvider, IDisposable
{
    private readonly IntPtr handle;
    private readonly float[] read = new float[8192];
    public WaveFormat WaveFormat { get; } = WaveFormat.CreateIeeeFloatWaveFormat(44100, 2);

    internal ProcessAudio(uint pid) => handle = NativeAudio.OpenCapture(pid);

    public int Read(float[] buffer, int offset, int count)
    {
        var copied = 0;
        while (copied < count)
        {
            var frames = Math.Min((count - copied) / 2, read.Length / 2);
            if (frames == 0) break;
            var actual = NativeAudio.sep_capture_read(handle, read, frames);
            if (actual < 0) throw new IOException("Windows stopped delivering the selected audio source.");
            Array.Copy(read, 0, buffer, offset + copied, actual * 2);
            copied += actual * 2;
            if (actual < frames) break;
        }
        Array.Clear(buffer, offset + copied, count - copied);
        return count;
    }

    public void Dispose() => NativeAudio.sep_capture_close(handle);
}
