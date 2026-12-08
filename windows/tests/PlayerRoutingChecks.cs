using System.Diagnostics;
using System.IO;
using NAudio.CoreAudioApi;
using NAudio.Wave;
using NAudio.Wave.SampleProviders;

namespace Separatit;

internal static partial class Program
{
    private sealed class TestPolicy : IPlayerAudioPolicy
    {
        internal readonly Dictionary<Role, string?> Values = new();
        internal bool FailNextConsole;
        public string? Get(uint pid, Role role) => Values.GetValueOrDefault(role);
        public void Set(uint pid, Role role, string? endpoint)
        {
            if (role == Role.Console && FailNextConsole) { FailNextConsole = false; throw new IOException("Fixture"); }
            Values[role] = endpoint;
        }
    }

    private static void VerifyMicMaster()
    {
        const int frames = 256;
        var mic = Enumerable.Repeat(.25f, frames * 2).ToArray();
        var mix = Enumerable.Repeat(.75f, frames * 2).ToArray();
        var envelope = Enumerable.Range(0, frames).Select(i => i / (float)(frames - 1)).ToArray();
        float gain = 1;
        var afc = NativeAudio.sep_afc_open(Rate, 1);
        Check(afc != IntPtr.Zero, "The microphone mixer did not open.");
        try { NativeAudio.sep_afc_mix_master(afc, mic, frames, mix, frames, ref gain, 1, envelope); }
        finally { NativeAudio.sep_afc_close(afc); }
        for (int i = 0; i < frames; i++)
            Check(Math.Abs(mix[2 * i] - envelope[i]) < .00001f && mix[2 * i] == mix[2 * i + 1], "Incorrect post-mix microphone gain.");
    }

    private static object VerifyMasterPlayback(string outputFolder)
    {
        using var devices = new MMDeviceEnumerator();
        if (!devices.HasDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia))
            return new { status = "unavailable", reason = "No render endpoint" };
        using var endpoint = devices.GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia);
        using var mixer = new AudioMixer(new PlayerRouting(Path.Combine(outputFolder, "master-route.json")));
        using var capture = new ProcessAudio((uint)Environment.ProcessId);
        var route = new Route(0, null, endpoint.ID, false, true, null, 0, -1, true, null, false);
        Task.Run(() => mixer.Configure(route)).GetAwaiter().GetResult();
        float Measure(int volume, bool muted)
        {
            mixer.SetMaster(volume, muted);
            var block = new float[4096];
            var peaks = new List<float>();
            for (int i = 0; i < 35; ++i)
            {
                mixer.Note(69, 100);
                Thread.Sleep(16);
                capture.Read(block, 0, block.Length);
                if (i >= 12) peaks.Add(block.Max(s => Math.Abs(s)));
            }
            peaks.Sort();
            return peaks[peaks.Count / 2];
        }
        float full = Measure(100, false), quarter = Measure(25, false), silence = Measure(25, true), restored = Measure(25, false);
        Check(full > .02 && Math.Abs(quarter / full - .25) < .025 && silence < .0001 && Math.Abs(restored / full - .25) < .025,
            $"Unexpected captured master levels: {full}, {quarter}, {silence}, {restored}");
        return new { status = "passed", full, quarter, muted = silence, unmuted = restored };
    }

    private static object VerifyPlayerRouting(string output)
    {
        string path = Path.Combine(Path.GetFullPath(output), "routing-check", "route.json");
        var app = new PlayerIdentity(@"C:\Music\Example.exe", "");
        var policy = new TestPolicy();
        policy.Set(10, Role.Multimedia, "headset");
        policy.Set(10, Role.Communications, "calls");
        var transaction = new PlayerRouteJournal(path);
        policy.FailNextConsole = true;
        try { transaction.Redirect(policy, 10, app, "cable", false); throw new InvalidOperationException("Expected partial failure."); }
        catch (IOException) { }
        new PlayerRouteJournal(path).Restore(policy, _ => 10);
        Check(policy.Get(10, Role.Console) is null && policy.Get(10, Role.Multimedia) == "headset", "Partial switch was not rolled back.");
        transaction = new PlayerRouteJournal(path);
        transaction.Redirect(policy, 10, app, "cable", false);
        policy.Set(10, Role.Console, "user-selected");
        new PlayerRouteJournal(path).Restore(policy, _ => null);
        Check(File.Exists(path), "Lost a closed player's recovery data.");
        new PlayerRouteJournal(path).Restore(policy, _ => 25);
        Check(!File.Exists(path) && policy.Get(25, Role.Console) == "user-selected" && policy.Get(25, Role.Multimedia) == "headset" &&
            policy.Get(25, Role.Communications) == "calls", "Recovery overwrote the user's device or communications role.");
        using var native = new PlayerAudioPolicy();
        return new { status = "passed", rollback = true, crashRecovery = true, preservesUserChange = true, live = VerifyLivePlayer(path, native) };
    }

    private static object VerifyLivePlayer(string path, PlayerAudioPolicy policy)
    {
        using var devices = new MMDeviceEnumerator();
        var endpoints = new List<(string Id, string Name, bool Cable, int Channels)>();
        foreach (var device in devices.EnumerateAudioEndPoints(DataFlow.Render, DeviceState.Active))
            using (device) endpoints.Add((device.ID, device.FriendlyName, VBCable.IsBasicAdapter(device), device.AudioClient.MixFormat.Channels));
        using var system = devices.HasDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia)
            ? devices.GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia) : null;
        var target = endpoints.Where(e => e.Cable && e.Id != system?.ID).OrderBy(e => VBCable.IsExtendedInput(e.Name)).ThenBy(e => e.Channels).FirstOrDefault();
        if (system is null || target.Id is null)
        {
            Check(Environment.GetEnvironmentVariable("SEPARATIT_REQUIRE_ROUTE_TEST") != "1", "The routing test needs VB-CABLE and a second render endpoint: " + string.Join(", ", endpoints));
            return new { status = "unavailable", endpoints = endpoints.Select(e => e.Name) };
        }

        var fixture = Directory.CreateTempSubdirectory("Separatit-Player-");
        string edge = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86), "Microsoft", "Edge", "Application", "msedge.exe");
        bool useBrowser = Environment.GetEnvironmentVariable("RUNNER_ENVIRONMENT") == "github-hosted" && File.Exists(edge);
        var start = new ProcessStartInfo(useBrowser ? edge : Environment.ProcessPath!) { UseShellExecute = false, RedirectStandardInput = !useBrowser };
        if (useBrowser)
        {
            string song = Path.Combine(fixture.FullName, "tone.html");
            File.WriteAllText(song, "<script>let ctx=new AudioContext(),osc=ctx.createOscillator(),gain=ctx.createGain();gain.gain.value=.15;osc.connect(gain).connect(ctx.destination);osc.start();ctx.resume()</script>");
            foreach (string argument in new[] { "--user-data-dir=" + fixture.FullName, "--no-first-run", "--no-default-browser-check",
                "--disable-background-mode", "--disable-gpu", "--autoplay-policy=no-user-gesture-required", new Uri(song).AbsoluteUri })
                start.ArgumentList.Add(argument);
        }
        else start.ArgumentList.Add("--routed-tone");

        using var child = Process.Start(start)!;
        uint pid = (uint)child.Id;
        var saved = new Dictionary<uint, (string? Console, string? Multimedia)>();
        List<PlayerSession> Sessions() => PlayerSessions.Read(devices, pid, target.Id);
        bool ExclusivelyOn(string id)
        {
            var active = Sessions().Where(s => s.Active).ToArray();
            return active.Length > 0 && active.All(s => s.Endpoint == id);
        }
        try
        {
            if (!useBrowser) child.StandardInput.WriteLine("play");
            Check(SpinWait.SpinUntil(() => ExclusivelyOn(system.ID), 15000), "The test player did not open its default audio session.");
            var owners = Sessions().Where(s => s.Active).Select(s => s.Pid).Distinct().ToArray();
            foreach (uint owner in owners) saved[owner] = (policy.Get(owner, Role.Console), policy.Get(owner, Role.Multimedia));
            string? calls = policy.Get(owners[0], Role.Communications);
            string originalId = PlayerAudioPolicy.RenderId(system.ID);
            foreach (string? original in new string?[] { null, originalId })
            {
                foreach (uint owner in owners)
                {
                    policy.Set(owner, Role.Console, original);
                    policy.Set(owner, Role.Multimedia, original);
                }
                Check(SpinWait.SpinUntil(() => ExclusivelyOn(system.ID), 7000), "Test player did not start on its previous output.");
                using (var redirect = new PlayerRouting.MonitorRoute(new PlayerRouting(path), pid, target.Id, true))
                {
                    redirect.WaitUntilReady();
                    Check(SpinWait.SpinUntil(() => redirect.CanPlay && ExclusivelyOn(target.Id), 7000), "The live player did not move exclusively to VB-CABLE.");
                    using var capture = new ProcessAudio(pid);
                    var signal = new float[2048];
                    Check(SpinWait.SpinUntil(() => { capture.Read(signal, 0, signal.Length); return signal.Any(s => Math.Abs(s) > .02); }, 3000),
                        "The selected player produced no captured audio on the cable.");
                }
                Check(SpinWait.SpinUntil(() => ExclusivelyOn(system.ID), 7000), "Original playback did not resume on stop.");
                foreach (uint owner in owners)
                    Check(PlayerRouteJournal.Same(policy.Get(owner, Role.Console), original) && PlayerRouteJournal.Same(policy.Get(owner, Role.Multimedia), original),
                        "The Windows output preferences were not restored.");
                Check(!File.Exists(path), "The completed route was still pending recovery.");
            }
            using var after = devices.GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia);
            Check(after.ID == system.ID && PlayerRouteJournal.Same(calls, policy.Get(owners[0], Role.Communications)), "System or communications output changed.");
            return new { status = "passed", player = useBrowser ? "Microsoft Edge / Web Audio" : "DirectSound", original = system.FriendlyName,
                cable = target.Name, capturedTone = true, restoredDefault = true, restoredExplicit = true };
        }
        finally
        {
            try
            {
                foreach (var (owner, previous) in saved)
                {
                    policy.Set(owner, Role.Console, previous.Console);
                    policy.Set(owner, Role.Multimedia, previous.Multimedia);
                }
            }
            finally
            {
                if (!child.HasExited) { if (!useBrowser) child.StandardInput.Close(); if (!child.WaitForExit(1000)) child.Kill(entireProcessTree: true); }
                try { fixture.Delete(recursive: true); } catch (IOException) { }
            }
        }
    }

    private static int RoutedTone()
    {
        if (Console.ReadLine() != "play") return 1;
        using var output = new DirectSoundOut();
        output.Init(new SignalGenerator(48000, 2) { Frequency = 440, Gain = .2 }.ToWaveProvider());
        output.Play();
        Console.ReadLine();
        return 0;
    }
}
