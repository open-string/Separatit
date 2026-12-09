using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using NAudio.Wave;

namespace Separatit;

internal enum EngineMode { Automatic, Cpu, Gpu }
internal enum SeparationTier { Automatic = -1, PowerSaving = 0, Standard = 1, LowLatency = 2 }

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
    private static extern int sep_gpu_adapter(int ordinal, [Out] byte[] id, [Out] byte[] name, [Out] byte[] key, int size,
        out ulong availableBytes, out ulong totalBytes);
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    private static extern IntPtr sep_gpu_probe([MarshalAs(UnmanagedType.LPUTF8Str)] string path,
        [MarshalAs(UnmanagedType.LPUTF8Str)] string device, int tier, out double p95, [Out] byte[] error, int length);
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern ulong sep_split_peak_model_bytes(IntPtr stream);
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
    internal static extern IntPtr sep_connection_cue_open(int delay);

    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern void sep_connection_cue_close(IntPtr cue);

    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern int sep_connection_cue_render(IntPtr cue, int frames, int enabled, [Out] float[] output);

    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    private static extern IntPtr sep_capture_open(uint pid, int include, byte[] error, int length);
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern void sep_capture_close(IntPtr capture);
    [DllImport(Dll, CallingConvention = CallingConvention.Cdecl)]
    internal static extern int sep_capture_read(IntPtr capture, [Out] float[] destination, int frames);

    internal const string BalancedModel = "sprime_v2_f16.gguf";
    internal const string ScnetModel = "scnet_plain_t80_f32.gguf";

    internal static EngineMode ResolveEngine(EngineMode requested, bool hasDiscreteGpu) =>
        requested == EngineMode.Automatic ? (hasDiscreteGpu ? EngineMode.Gpu : EngineMode.Cpu) : requested;

    internal static EngineMode RoutingMode(EngineMode mode) =>
        ResolveEngine(mode, mode == EngineMode.Automatic && GpuAdapters().Count > 0);

    internal static IntPtr OpenSelectedSeparator(EngineMode requested, SeparationTier tier = SeparationTier.Automatic) =>
        OpenSelectedSeparator(requested, out _, tier: tier);

    internal static IntPtr OpenSelectedSeparator(EngineMode requested, out GpuTuning? tuning, bool exhaustive = false,
        SeparationTier tier = SeparationTier.Automatic)
    {
        CheckCpu();
        string models = Path.Combine(AppContext.BaseDirectory, "models");
        tuning = null;
        if (requested == EngineMode.Cpu) return OpenSeparator(Path.Combine(models, ScnetModel), "scnet");

        var adapters = GpuAdapters();
        tuning = new GpuTuning(adapters);
        if (ResolveEngine(requested, adapters.Count > 0) == EngineMode.Cpu)
            return OpenSeparator(Path.Combine(models, ScnetModel), "scnet");
        if (adapters.Count == 0) throw new GpuUnavailableException();

        string path = Path.Combine(models, BalancedModel);
        string signature = tuning.Signature(path);
        (IntPtr, double) Probe(GpuAdapter adapter, int preset)
        {
            double ms = 0;
            var stream = Open(error => sep_gpu_probe(path, "dev:" + adapter.Id, preset, out ms, error, error.Length));
            return (stream, ms);
        }
        var handle = tuning.Select(exhaustive ? null : GpuTuning.Read(signature), exhaustive, Probe, sep_split_close, tier == SeparationTier.Automatic ? null : (int)tier);
        tuning.Save(signature);
        return handle;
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

    internal static List<GpuAdapter> GpuAdapters()
    {
        CheckCpu();
        var adapters = new List<GpuAdapter>();
        var id = new byte[512]; var name = new byte[512]; var key = new byte[512];
        static string Decode(byte[] bytes) => Encoding.UTF8.GetString(bytes.AsSpan(0, Array.IndexOf(bytes, (byte)0)));
        while (sep_gpu_adapter(adapters.Count, id, name, key, id.Length, out var available, out var total) == 1)
            adapters.Add(new(Decode(id), Decode(name), Decode(key), available, total));
        return adapters;
    }

    internal static string? DiscreteGpu()
    {
        var adapters = GpuAdapters();
        return adapters.Count == 0 ? null : string.Join(" / ", adapters.Select(a => a.Name));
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
    internal static bool IsSupported => OperatingSystem.IsWindowsVersionAtLeast(10, 0, 20348);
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
