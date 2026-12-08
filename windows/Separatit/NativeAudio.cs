using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using NAudio.Wave;

namespace Separatit;

internal enum EngineMode { Automatic, Cpu, Gpu }

internal sealed class GpuUnavailableException() : Exception("No discrete Vulkan GPU was detected. Check the graphics driver or choose SCNet (CPU).");

internal static class NativeAudio
{
    private const string Dll = "separatit_native.dll";

    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern IntPtr sep_drums_open(double rate);
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern void sep_drums_close(IntPtr kit);
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern void sep_drums_render(IntPtr kit, [In] uint[] messages, int count,
        [Out] float[] left, [Out] float[] right, int frames);

    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern IntPtr sep_afc_open(int rate, int stereo);
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern void sep_afc_close(IntPtr afc);
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern float sep_afc_mix_master(IntPtr afc, [In] float[] mic, int micFrames,
        [In, Out] float[] mix, int frames, ref float gain, float target, [In] float[] master);

    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    private static extern IntPtr sep_split_open_on([MarshalAs(UnmanagedType.LPUTF8Str)] string path,
        [MarshalAs(UnmanagedType.LPUTF8Str)] string backend, byte[] error, int length);
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    private static extern int sep_gpu_name(byte[] name, int length);
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern void sep_split_close(IntPtr stream);
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern int sep_split_reset(IntPtr stream);
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    private static extern IntPtr sep_split_device(IntPtr stream);
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    private static extern IntPtr sep_split_error(IntPtr stream);
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern double sep_split_step_audio_ms(IntPtr stream);
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern double sep_split_p95_ms(IntPtr stream);
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern double sep_split_total_ms(IntPtr stream);
    [StructLayout(LayoutKind.Sequential)]
    internal struct StepProfile
    {
        internal double TotalMs, AnalysisMs, PrepareMs, ComputeMs, ReadbackMs, MasksMs, SynthesisMs, PublishMs;
    }
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern int sep_split_p95_profile(IntPtr stream, out StepProfile profile);
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    private static extern int sep_split_vulkan_info(IntPtr stream, [Out] byte[] info, int length);
    internal static string? VulkanInfo(IntPtr stream)
    {
        var info = new byte[768];
        if (sep_split_vulkan_info(stream, info, info.Length) == 0) return null;
        return Encoding.UTF8.GetString(info, 0, Array.IndexOf(info, (byte)0));
    }
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern long sep_split_steps(IntPtr stream);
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

    internal const string BalancedModel = "sprime_k13000ema_f16.gguf";
    internal const string ScnetModel = "scnet_plain_t80_f32.gguf";

    internal static EngineMode ResolveEngine(EngineMode requested)
    {
        CheckCpu();
        if (requested == EngineMode.Cpu) return EngineMode.Cpu;
        if (DiscreteGpu() is not null) return EngineMode.Gpu;
        if (requested == EngineMode.Gpu) throw new GpuUnavailableException();
        return EngineMode.Cpu;
    }

    internal static IntPtr OpenSelectedSeparator(EngineMode mode) => OpenDevice(ResolveEngine(mode));

    internal static IntPtr OpenDevice(EngineMode resolved)
    {
        string models = Path.Combine(AppContext.BaseDirectory, "models");
        if (resolved == EngineMode.Cpu) return OpenSeparator(Path.Combine(models, ScnetModel), "scnet");
        if (resolved != EngineMode.Gpu) throw new ArgumentOutOfRangeException(nameof(resolved));
        try { return OpenSeparator(Path.Combine(models, BalancedModel), "gpu-standard"); }
        catch (InvalidOperationException error) { throw new InvalidOperationException($"Vulkan · {DiscreteGpu()} — {error.Message}", error); }
    }

    internal static string DeviceLabel(IntPtr stream) =>
        Marshal.PtrToStringUTF8(sep_split_device(stream)) switch
        {
            "CPU" => "CPU · SCNet",
            null => throw new InvalidOperationException("The separation engine did not report its device."),
            var gpu => $"GPU · {gpu} (Vulkan)"
        };

    internal static string StreamError(IntPtr stream) =>
        Marshal.PtrToStringUTF8(sep_split_error(stream)) ?? "The separation engine stopped.";

    private static void CheckCpu()
    {
        if (!System.Runtime.Intrinsics.X86.Avx2.IsSupported || !System.Runtime.Intrinsics.X86.Fma.IsSupported)
            throw new PlatformNotSupportedException("Separation on Windows x64 requires a CPU with AVX2 and FMA.");
    }

    internal static IntPtr OpenSeparator(string path, string backend)
    {
        CheckCpu();
        return Open(error => sep_split_open_on(path, backend, error, error.Length));
    }

    // The name of the discrete GPU the separator will use, or null when this PC has none.
    private static readonly Lazy<string?> Adapter = new(() =>
    {
        CheckCpu();
        var name = new byte[256];
        if (sep_gpu_name(name, name.Length) != 1) return null;
        var terminator = Array.IndexOf(name, (byte)0);
        return Encoding.UTF8.GetString(name, 0, terminator < 0 ? name.Length : terminator);
    });

    internal static string? DiscreteGpu() => Adapter.Value;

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
