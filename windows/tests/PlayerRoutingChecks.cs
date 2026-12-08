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
        internal bool FailNextMultimedia;
        public string? Get(uint pid, Role role) => Values.GetValueOrDefault(role);
        public void Set(uint pid, Role role, string? endpoint)
        {
            if (role == Role.Multimedia && FailNextMultimedia) { FailNextMultimedia = false; throw new IOException("Fixture"); }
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

    private static object VerifyPlayerRouting(string output)
    {
        string path = Path.Combine(Path.GetFullPath(output), "routing-check", "route.json");
        var app = new PlayerIdentity(@"C:\Music\Example.exe", "");
        var policy = new TestPolicy();
        policy.Set(10, Role.Multimedia, "headset");
        policy.Set(10, Role.Communications, "calls");
        var transaction = new PlayerRouteJournal(path);
        policy.FailNextMultimedia = true;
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
        _ = native.Get((uint)Environment.ProcessId, Role.Multimedia);
        return new { status = "passed", rollback = true, crashRecovery = true, preservesUserChange = true, live = VerifyLivePlayer(path, native) };
    }

    private static object VerifyLivePlayer(string path, PlayerAudioPolicy policy)
    {
        using var devices = new MMDeviceEnumerator();
        var endpoints = new List<(string Id, string Name, bool Cable, int Channels)>();
        foreach (var device in devices.EnumerateAudioEndPoints(DataFlow.Render, DeviceState.Active))
            using (device) endpoints.Add((device.ID, device.FriendlyName, VBCable.IsBasicAdapter(device), device.AudioClient.MixFormat.Channels));
        var target = endpoints.Where(e => e.Cable).OrderBy(e => e.Channels).FirstOrDefault();
        var original = endpoints.Where(e => e.Id != target.Id).OrderBy(e => e.Cable).FirstOrDefault();
        if (target.Id is null || original.Id is null)
        {
            Check(Environment.GetEnvironmentVariable("SEPARATIT_REQUIRE_ROUTE_TEST") != "1", "The routing test needs VB-CABLE and a second render endpoint: " + string.Join(", ", endpoints));
            return new { status = "unavailable", endpoints = endpoints.Select(e => e.Name) };
        }
        var start = new ProcessStartInfo(Environment.ProcessPath!) { UseShellExecute = false, RedirectStandardInput = true };
        start.ArgumentList.Add("--routed-tone");
        using var child = Process.Start(start)!;
        uint pid = (uint)child.Id;
        string? console = policy.Get(pid, Role.Console), multimedia = policy.Get(pid, Role.Multimedia);
        string originalId = PlayerAudioPolicy.RenderId(original.Id);
        bool PlayingOn(string id) => PlayerSessions.Read(devices, pid, target.Id).Any(s => s.Active && s.Endpoint == id);
        try
        {
            policy.Set(pid, Role.Console, originalId);
            policy.Set(pid, Role.Multimedia, originalId);
            child.StandardInput.WriteLine("play");
            Check(SpinWait.SpinUntil(() => PlayingOn(original.Id), 7000), "Test player did not start on its previous output.");
            using (var redirect = new PlayerRouting.MonitorRoute(new PlayerRouting(path), pid, target.Id, true, CancellationToken.None))
            {
                redirect.WaitUntilReady();
                Check(SpinWait.SpinUntil(() => redirect.CanPlay, 5000) && PlayingOn(target.Id) && !PlayingOn(original.Id),
                    "The live player did not move exclusively to VB-CABLE.");
                using var capture = new ProcessAudio(pid);
                var signal = new float[2048];
                Check(SpinWait.SpinUntil(() => { capture.Read(signal, 0, signal.Length); return signal.Any(s => Math.Abs(s) > .02); }, 2500),
                    "The selected player produced no captured audio on the cable.");
            }
            Check(SpinWait.SpinUntil(() => PlayingOn(original.Id) && !PlayingOn(target.Id), 7000), "Original playback did not resume on stop.");
            Check(PlayerRouteJournal.Same(policy.Get(pid, Role.Console), originalId) &&
                PlayerRouteJournal.Same(policy.Get(pid, Role.Multimedia), originalId) && !File.Exists(path), "The Windows preferences were not restored.");
            return new { status = "passed", original = original.Name, cable = target.Name, capturedTone = true, restored = true };
        }
        finally
        {
            try { if (!child.HasExited) { policy.Set(pid, Role.Console, console); policy.Set(pid, Role.Multimedia, multimedia); } }
            finally { if (!child.HasExited) { child.StandardInput.Close(); if (!child.WaitForExit(2500)) child.Kill(); } }
        }
    }

    private static int RoutedTone()
    {
        if (Console.ReadLine() != "play") return 1;
        using var output = new WaveOutEvent(); // WAVE_MAPPER follows this process's Windows default.
        output.Init(new SignalGenerator(48000, 2) { Frequency = 440, Gain = .2 }.ToWaveProvider());
        output.Play();
        Console.ReadLine();
        return 0;
    }
}
