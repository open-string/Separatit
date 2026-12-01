using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Seperatit;

internal record Instrument(string Path, string Id, string Name)
{
    internal string Display => $"{Name} · {(Id == "legacy" ? "VST2" : "VST3")}";
}

internal sealed class VstInstrument : IDisposable
{
    private readonly IntPtr handle;
    internal Instrument Instrument { get; }

    internal VstInstrument(Instrument instrument)
    {
        Instrument = instrument;
        var error = new byte[512];
        handle = sm_vst_open(instrument.Path, instrument.Id, AudioMixer.Rate, error, error.Length);
        if (handle == IntPtr.Zero)
        {
            int end = Array.IndexOf(error, (byte)0);
            throw new InvalidOperationException(Encoding.UTF8.GetString(error, 0, end < 0 ? error.Length : end));
        }
    }

    internal void Process(uint[] messages, int count, float[] left, float[] right, int frames) =>
        sm_vst_process(handle, messages, count, left, right, frames);

    internal bool AttachEditor(IntPtr parent) => sm_vst_editor_window(handle, parent) != IntPtr.Zero;
    internal void RemoveEditor() => sm_vst_remove_editor(handle);
    public void Dispose() => sm_vst_close(handle);

    private const string Library = "seperatit_native.dll";
    [DllImport(Library, CallingConvention = CallingConvention.Cdecl)]
    private static extern IntPtr sm_vst_open([MarshalAs(UnmanagedType.LPUTF8Str)] string path,
        [MarshalAs(UnmanagedType.LPUTF8Str)] string id, double rate, byte[] error, int errorSize);
    [DllImport(Library, CallingConvention = CallingConvention.Cdecl)]
    private static extern void sm_vst_close(IntPtr plugin);
    [DllImport(Library, CallingConvention = CallingConvention.Cdecl)]
    private static extern void sm_vst_process(IntPtr plugin, [In] uint[] midi, int count,
        [In, Out] float[] left, [In, Out] float[] right, int frames);
    [DllImport(Library, CallingConvention = CallingConvention.Cdecl)]
    private static extern IntPtr sm_vst_editor_window(IntPtr plugin, IntPtr parent);
    [DllImport(Library, CallingConvention = CallingConvention.Cdecl)]
    private static extern void sm_vst_remove_editor(IntPtr plugin);

    [DllImport(Library, CallingConvention = CallingConvention.Cdecl)]
    internal static extern int sm_vst_probe([MarshalAs(UnmanagedType.LPUTF8Str)] string path,
        [MarshalAs(UnmanagedType.LPUTF8Str)] string resultPath);
}

internal static class InstrumentScan
{
    private record Class([property: JsonPropertyName("id")] string Id, [property: JsonPropertyName("name")] string Name);

    internal static IEnumerable<string> Paths()
    {
        var common = Environment.GetFolderPath(Environment.SpecialFolder.CommonProgramFiles);
        var programs = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles);
        var user = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        var roots = new[]
        {
            (Path.Combine(common, "VST3"), "*.vst3"),
            (Path.Combine(user, "Programs", "Common", "VST3"), "*.vst3"),
            (Path.Combine(programs, "VstPlugins"), "*.dll"),
            (Path.Combine(programs, "Steinberg", "VstPlugins"), "*.dll")
        };
        var options = new EnumerationOptions { RecurseSubdirectories = true, IgnoreInaccessible = true, MaxRecursionDepth = 8 };
        foreach (var (root, pattern) in roots)
        {
            if (!Directory.Exists(root)) continue;
            foreach (var path in Directory.EnumerateFileSystemEntries(root, pattern, options))
            {
                if (pattern == "*.vst3" && path.Contains($"{Path.DirectorySeparatorChar}Contents{Path.DirectorySeparatorChar}", StringComparison.OrdinalIgnoreCase)) continue;
                yield return path;
            }
        }
    }

    internal static async Task<Instrument[]> Probe(string path)
    {
        var result = Path.Combine(Path.GetTempPath(), $"Seperatit-plugin-{Guid.NewGuid():N}.json");
        try
        {
            var start = new ProcessStartInfo(Environment.ProcessPath!)
            {
                UseShellExecute = false,
                CreateNoWindow = true
            };
            start.ArgumentList.Add("--probe");
            start.ArgumentList.Add(path);
            start.ArgumentList.Add(result);
            using var child = Process.Start(start);
            if (child is null) return [];
            using var deadline = new CancellationTokenSource(TimeSpan.FromSeconds(8));
            try { await child.WaitForExitAsync(deadline.Token); }
            catch (OperationCanceledException)
            {
                if (!child.HasExited) child.Kill();
                await child.WaitForExitAsync();
                return [];
            }
            if (child.ExitCode != 0 || !File.Exists(result)) return [];
            var data = JsonSerializer.Deserialize<Class[]>(await File.ReadAllTextAsync(result)) ?? [];
            return data.Where(item => !string.IsNullOrWhiteSpace(item.Name)).Select(item => new Instrument(path, item.Id, item.Name)).ToArray();
        }
        catch (IOException) { return []; }
        catch (JsonException) { return []; }
        finally { if (File.Exists(result)) File.Delete(result); }
    }
}
