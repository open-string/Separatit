using System.IO;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace Separatit;

internal sealed record GpuAdapter(string Id, string Name, string Key, ulong AvailableBytes, ulong TotalBytes);
internal sealed record GpuChoice(string AdapterKey, int Tier);
internal sealed record GpuAttempt(string Device, int BudgetMs, double? P95Ms, string? Error);
internal sealed class GpuTuning
{
    internal const double Headroom = .80;
    // Native S' preset numbers. Each step consumes 40 ms per new token.
    internal static readonly (int Tier, int Budget)[] Presets = [(2, 80), (1, 160), (0, 240)];
    internal List<GpuAttempt> Attempts { get; } = [];
    internal IReadOnlyList<GpuAdapter> Adapters { get; }
    internal GpuChoice? Selected { get; private set; }
    internal bool UsedCache { get; private set; }
    private bool canCache;
    private sealed record Candidate(GpuAdapter Adapter, int Tier, int Budget, double P95)
    {
        internal double Load => P95 / Budget;
    }

    internal GpuTuning(IReadOnlyList<GpuAdapter> adapters) => Adapters = adapters;

    // Keep at most one model resident, including when two GPUs share a laptop's power budget.
    internal IntPtr Select(bool requireGpu, GpuChoice? cached, bool exhaustive,
        Func<GpuAdapter, int, (IntPtr Stream, double Ms)> probe, Action<IntPtr> close)
    {
        if (Adapters.Count == 0)
        {
            if (requireGpu) throw new GpuUnavailableException();
            return IntPtr.Zero;
        }
        var tested = new List<Candidate>();
        IntPtr held = IntPtr.Zero;
        Candidate? current = null;
        void Release()
        {
            if (held != IntPtr.Zero) close(held);
            held = IntPtr.Zero;
            current = null;
        }
        Candidate? Measure(GpuAdapter adapter, int tier, int budget)
        {
            Release();
            try
            {
                var (stream, ms) = probe(adapter, tier);
                held = stream;
                if (stream == IntPtr.Zero || !double.IsFinite(ms) || ms <= 0)
                    throw new InvalidOperationException("Invalid GPU step measurement.");
                Attempts.Add(new(adapter.Name, budget, Math.Round(ms, 2), null));
                return current = new(adapter, tier, budget, ms);
            }
            catch (InvalidOperationException error)
            {
                Attempts.Add(new(adapter.Name, budget, null, error.Message));
                Release();
                return null;
            }
        }
        IntPtr Take(Candidate winner)
        {
            Selected = new(winner.Adapter.Key, winner.Tier);
            canCache = winner.Load <= Headroom;
            var stream = held;
            held = IntPtr.Zero;
            return stream;
        }
        // A cached choice still has to pass on the current power plan and under today's load.
        try
        {
            var ordered = Adapters.OrderByDescending(a => a.AvailableBytes).ThenBy(a => a.Key, StringComparer.Ordinal).ToArray();
            if (!exhaustive && cached != null && ordered.FirstOrDefault(a => a.Key == cached.AdapterKey) is { } remembered &&
                Presets.FirstOrDefault(p => p.Tier == cached.Tier) is { Budget: > 0 } preset)
            {
                var sample = Measure(remembered, preset.Tier, preset.Budget);
                if (sample?.Load <= Headroom) { UsedCache = true; return Take(sample); }
                if (sample != null) tested.Add(sample);
            }
            foreach (var (tier, budget) in Presets)
            {
                foreach (var adapter in ordered)
                {
                    if (tested.Any(c => c.Tier == tier && c.Adapter == adapter)) continue;
                    var sample = Measure(adapter, tier, budget);
                    if (sample != null) tested.Add(sample);
                }
                if (exhaustive) continue;
                foreach (var fit in tested.Where(c => c.Tier == tier && c.Load <= Headroom).OrderBy(c => c.P95).ToArray())
                {
                    var live = fit == current ? current : Measure(fit.Adapter, tier, budget);
                    if (live?.Load <= Headroom) return Take(live);
                    tested.Remove(fit);
                    if (live != null) tested.Add(live);
                }
            }
            // Prefer the shortest tier with headroom. With none, minimize deadline
            // risk. Explicit GPU mode can report the best available over-budget result.
            var ranked = tested.OrderBy(c => c.Load > Headroom)
                .ThenBy(c => c.Load <= Headroom ? c.Budget : int.MaxValue).ThenBy(c => c.Load);
            foreach (var fit in ranked)
            {
                if (!requireGpu && fit.Load > 1) continue;
                var live = fit == current ? current : Measure(fit.Adapter, fit.Tier, fit.Budget);
                if (live != null && (requireGpu || live.Load <= 1)) return Take(live);
            }
            if (!requireGpu) return IntPtr.Zero;
            throw new InvalidOperationException(Attempts.LastOrDefault()?.Error ?? "No Vulkan profile could run the model.");
        }
        finally { Release(); }
    }

    private sealed record Saved(string Signature, GpuChoice Choice);
    private static string CacheFile => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
        "Separatit", "gpu-profile.json");

    [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)]
    private struct PowerStatus
    {
        internal byte AcLine, BatteryFlag, BatteryPercent, BatterySaver;
        internal uint BatteryLife, FullLife;
    }
    [System.Runtime.InteropServices.DllImport("kernel32.dll")]
    private static extern bool GetSystemPowerStatus(out PowerStatus status);

    internal string Signature(string modelPath)
    {
        var model = new FileInfo(modelPath);
        string keys = string.Join("|", Adapters.Select(a => a.Key).Order(StringComparer.Ordinal));
        string power = OperatingSystem.IsWindows() && GetSystemPowerStatus(out var state) ? $"{state.AcLine}/{state.BatterySaver}" : "";
        string version = $"{typeof(GpuTuning).Module.ModuleVersionId}|{model.Length}|{model.LastWriteTimeUtc.Ticks}|{power}|{keys}";
        return Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(version)));
    }

    internal static GpuChoice? Read(string signature)
    {
        try
        {
            var saved = JsonSerializer.Deserialize<Saved>(File.ReadAllText(CacheFile));
            return saved?.Signature == signature ? saved.Choice : null;
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException) { return null; }
    }

    internal void Save(string signature)
    {
        if (Selected == null || !canCache || UsedCache) return;
        string file = CacheFile, temp = file + "." + Guid.NewGuid().ToString("N") + ".tmp";
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(file)!);
            File.WriteAllText(temp, JsonSerializer.Serialize(new Saved(signature, Selected)));
            File.Move(temp, file, true);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        finally
        {
            try { File.Delete(temp); }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        }
    }
}
