using System.Diagnostics;
using System.IO;
using NAudio.CoreAudioApi;

namespace Separatit;

internal sealed class PlayerRouting(string journalPath)
{
    private readonly object gate = new();
    private sealed record Original(uint Pid, string? Cable);
    private volatile Original? original;
    internal string? OriginalCable(uint pid) => original is { } value && value.Pid == pid ? value.Cable : null;
    internal bool Pending => File.Exists(journalPath);

    internal void Recover()
    {
        if (!Pending || !Monitor.TryEnter(gate)) return;
        try
        {
            using var policy = new PlayerAudioPolicy();
            new PlayerRouteJournal(journalPath).Restore(policy, FindPlayer);
        }
        finally { Monitor.Exit(gate); }
    }

    private static uint? FindPlayer(PlayerRouteJournal.Entry e) => e.Player.FindRunning(e.Pid);

    internal sealed class MonitorRoute : IDisposable
    {
        private readonly CancellationTokenSource stop;
        private readonly Task worker;
        private readonly TaskCompletionSource ready = new(TaskCreationOptions.RunContinuationsAsynchronously);
        internal volatile bool CanPlay;

        internal MonitorRoute(PlayerRouting owner, uint pid, string cable, bool redirect)
        {
            stop = new CancellationTokenSource();
            worker = Task.Factory.StartNew(() =>
            {
                try
                {
                    if (redirect) { lock (owner.gate) owner.Watch(this, pid, cable, true, stop.Token); }
                    else owner.Watch(this, pid, cable, false, stop.Token);
                }
                catch (System.Runtime.InteropServices.COMException ex)
                {
                    var failure = new PlayerRoutingException("playerRouteFailed", ex);
                    ready.TrySetException(failure);
                    throw failure;
                }
                catch (Exception ex) { ready.TrySetException(ex); throw; }
                finally { ready.TrySetCanceled(); }
            }, CancellationToken.None, TaskCreationOptions.LongRunning, TaskScheduler.Default);
        }

        internal void Connected() => ready.TrySetResult();
        internal void WaitUntilReady(CancellationToken token = default) => ready.Task.WaitAsync(token).GetAwaiter().GetResult();
        internal void Check() { if (worker.IsFaulted) worker.GetAwaiter().GetResult(); }
        public void Dispose()
        {
            stop.Cancel();
            try { worker.GetAwaiter().GetResult(); }
            finally { stop.Dispose(); }
        }
    }

    private void Watch(MonitorRoute route, uint pid, string cable, bool redirect, CancellationToken token)
    {
        using var root = Process.GetProcessById(checked((int)pid));
        _ = root.SafeHandle; // Keep this process identity alive while observing its tree.
        using var devices = new MMDeviceEnumerator();
        using var policy = redirect ? new PlayerAudioPolicy() : null;
        var journal = policy is null ? null : new PlayerRouteJournal(journalPath);
        var bound = new HashSet<uint>();
        string target = PlayerAudioPolicy.RenderId(cable);
        long offCableSince = 0;
        try
        {
            if (policy is not null)
            {
                journal!.Restore(policy, FindPlayer);
                var before = PlayerSessions.Read(devices, pid, cable);
                var audible = before.Where(s => s.Active).ToArray();
                string? prior = null;
                if (audible.Length > 0)
                {
                    if (audible.All(s => s.Endpoint == audible[0].Endpoint))
                    {
                        using var device = devices.GetDevice(audible[0].Endpoint);
                        if (VBCable.IsBasicAdapter(device)) prior = device.ID;
                    }
                }
                else
                {
                    using var system = devices.HasDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia)
                        ? devices.GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia) : null;
                    try
                    {
                        var preferred = policy.Get(pid, Role.Multimedia);
                        if (PlayerRouteJournal.Same(preferred, target) || (preferred is null && system?.ID == cable)) prior = cable;
                    }
                    catch (ArgumentException ex) when (ex.HResult == unchecked((int)0x80070057)) { } // Player has not registered an audio session yet.
                }
                original = new(pid, prior);
            }
            while (!token.IsCancellationRequested)
            {
                if (root.HasExited) throw new PlayerRoutingException("sourceLost");
                var sessions = PlayerSessions.Read(devices, pid, cable);
                bool outside = sessions.Any(s => s.Active && s.Endpoint != cable);
                route.CanPlay = !outside && sessions.Any(s => s.Active && s.Endpoint == cable);
                if (policy is not null)
                {
                    foreach (uint owner in sessions.Select(s => s.Pid).Prepend(pid).Distinct())
                    {
                        if (bound.Contains(owner)) continue;
                        PlayerIdentity identity;
                        try { identity = PlayerIdentity.Read(owner); }
                        catch (System.ComponentModel.Win32Exception) when (owner != pid && !IsRunning(owner)) { continue; }
                        try
                        {
                            journal!.Redirect(policy, owner, identity, target, sessions.Any(s => s.Pid == owner && s.Active && s.Endpoint != cable));
                            bound.Add(owner);
                        }
                        catch (ArgumentException ex) when (ex.HResult == unchecked((int)0x80070057) && !sessions.Any(s => s.Pid == owner))
                        { /* Windows can first identify a new player when it creates a stream. */ }
                    }
                    if (outside)
                    {
                        if (offCableSince == 0) offCableSince = Environment.TickCount64;
                        if (Environment.TickCount64 - offCableSince >= 4000) throw new PlayerRoutingException("playerFixedOutput");
                    }
                    else offCableSince = 0;
                }
                // A paused player may have no sessions yet. Only forward its loopback after
                // Windows reports an active session on the cable, including late audio helpers.
                if (!redirect || !outside) route.Connected();
                token.WaitHandle.WaitOne(outside ? 150 : route.CanPlay ? 750 : 250);
            }
        }
        finally
        {
            route.CanPlay = false;
            if (policy is not null) journal!.Restore(policy, FindPlayer);
        }
    }

    private static bool IsRunning(uint pid)
    {
        try { using var process = Process.GetProcessById((int)pid); return !process.HasExited; }
        catch (ArgumentException) { return false; }
    }
}
