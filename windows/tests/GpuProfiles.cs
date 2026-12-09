namespace Separatit;

internal static partial class Program
{
    // Run policy regressions on the GPU-less Windows runner, independent of vendor timing.
    private static object VerifyGpuProfiles()
    {
        var a = new GpuAdapter("Vulkan0", "Card A", "a-driver", 8, 8);
        var b = new GpuAdapter("Vulkan1", "Card B", "b-driver", 4, 4);
        int cases = 0;
        void Verify(GpuAdapter[] cards, Func<GpuAdapter, int, double> timing, GpuChoice? expected,
            GpuChoice? cached = null, bool cacheHit = false, bool sweep = false, int? tier = null)
        {
            int live = 0, calls = 0;
            var policy = new GpuTuning(cards);
            (IntPtr, double) Probe(GpuAdapter card, int tier)
            {
                Check(live == 0, "Two test models were resident at the same time.");
                ++calls;
                double ms = timing(card, tier);
                if (ms < 0) throw new InvalidOperationException("Driver failed to allocate.");
                ++live;
                return (new IntPtr(calls), ms);
            }
            void Close(IntPtr h) { Check(h != IntPtr.Zero && --live == 0, "Invalid probe release."); }
            try
            {
                var result = policy.Select(cached, sweep, Probe, Close, tier);
                Close(result);
                Check(expected != null && policy.Selected == expected, "Incorrect adapter or tier.");
                Check(policy.UsedCache == cacheHit && (!cacheHit || calls == 1), "Invalid cache hit.");
            }
            catch (InvalidOperationException) when (expected == null && policy.Selected == null && policy.Attempts.Count == 3) { }
            Check(live == 0 && (!sweep || calls >= cards.Length * 3), "Incomplete sweep or leaked model.");
            ++cases;
        }
        Verify([a], (_, _) => 39, new(a.Key, 2));
        Verify([a], (_, t) => t == 2 ? 90 : 105, new(a.Key, 1));
        Verify([a], (_, t) => t == 0 ? 170 : 230, new(a.Key, 0));
        Verify([a, b], (g, _) => g == b ? 40 : 61, new(b.Key, 2), sweep: true);
        Verify([a, b], (g, _) => g == b ? 50 : -1, new(b.Key, 2));
        Verify([a], (_, _) => 510, new(a.Key, 0));
        Verify([a], (_, t) => t == 1 ? 148 : 300, new(a.Key, 1));
        Verify([a], (_, _) => double.NaN, null);
        Verify([a], (_, _) => 100, new(a.Key, 1), cached: new(a.Key, 1), cacheHit: true);
        Verify([a], (_, t) => t == 0 ? 130 : 250, new(a.Key, 0), cached: new(a.Key, 2));
        Verify([a], (_, _) => 45, new(a.Key, 2), cached: new("old-driver", 0));
        foreach (int requested in new[] { 0, 1, 2 })
            Verify([a], (_, t) => t == requested ? 160 : throw new Exception("Probed a tier the user did not select."),
                new(a.Key, requested), cached: new(a.Key, (requested + 1) % 3), tier: requested);
        Check(NativeAudio.ResolveEngine(EngineMode.Automatic, true) == EngineMode.Gpu,
            "Automatic mode ignored the discrete GPU.");
        Check(NativeAudio.ResolveEngine(EngineMode.Automatic, false) == EngineMode.Cpu,
            "Automatic mode should run SCNet without a discrete GPU.");
        Check(NativeAudio.ResolveEngine(EngineMode.Cpu, true) == EngineMode.Cpu,
            "An explicit CPU selection was overridden.");
        Check(NativeAudio.ResolveEngine(EngineMode.Gpu, false) == EngineMode.Gpu,
            "An explicit GPU selection was overridden.");
        cases += 4;
        return new { status = "passed", scenarios = cases };
    }
}
