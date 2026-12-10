using System.Diagnostics;
using System.Runtime.InteropServices;
using NAudio.CoreAudioApi;

namespace Separatit;

public partial class MixerWindow
{
    private string? automaticIsolation;
    private Endpoint? systemPlaybackOutput;
    private string? CaptureEndpoint => automaticIsolation ?? isolation;

    private async Task ConnectSystemPlayback()
    {
        VBCable.TryApplyPlaybackName();
        if (!RestoreSystemPlayback())
        {
            ShowNotice(Text("systemPlaybackRestoreFailed"));
            return;
        }
        if (sendToCable)
        {
            await EditRoute(() => { });
            return;
        }

        Endpoint? cable;
        Endpoint? monitor;
        try
        {
            var endpoints = Endpoints(DataFlow.Render);
            cable = PrimaryCable(endpoints.Where(item => !VBCable.IsExtendedInput(item.Name)));
            monitor = cable is null ? null : StartupMonitor(endpoints);
        }
        catch (COMException error)
        {
            Debug.WriteLine(error);
            ShowNotice(Text("systemPlaybackSwitchFailed"));
            return;
        }
        if (cable is null)
        {
            if (isolation is not null) await EditRoute(() => { });
            return;
        }

        if (monitor is null)
        {
            ShowNotice(Text("chooseIndependentMonitor"));
            return;
        }

        // Start monitoring the cable before moving Windows playback onto it.
        await EditRoute(() =>
        {
            automaticIsolation = cable.Id;
            systemPlaybackOutput = monitor;
            UpdateOutputTitle();
        }, () =>
        {
            try { systemPlayback.Connect(cable.Id); }
            catch (Exception error) { throw new InvalidOperationException(Text("systemPlaybackSwitchFailed"), error); }
        });
    }

    private Endpoint? StartupMonitor(Endpoint[] endpoints)
    {
        var speakers = endpoints.Where(item => !item.IsCable).ToArray();
        using var devices = new MMDeviceEnumerator();
        foreach (var role in new[] { Role.Multimedia, Role.Console })
        {
            if (!devices.HasDefaultAudioEndpoint(DataFlow.Render, role)) continue;
            using var current = devices.GetDefaultAudioEndpoint(DataFlow.Render, role);
            if (speakers.FirstOrDefault(item => item.Id == current.ID) is { } monitor) return monitor;
        }
        return speakers.FirstOrDefault(item => item.Id == output) ?? (speakers.Length == 1 ? speakers[0] : null);
    }

    private void ReleaseSystemPlayback()
    {
        try { systemPlayback.Restore(); }
        catch (Exception error) { throw new InvalidOperationException(Text("systemPlaybackRestoreFailed"), error); }
        finally
        {
            automaticIsolation = null;
            systemPlaybackOutput = null;
            UpdateOutputTitle();
        }
    }

    private bool RestoreSystemPlayback()
    {
        try { ReleaseSystemPlayback(); return true; }
        catch (Exception error) { Debug.WriteLine(error); return false; }
    }
}
