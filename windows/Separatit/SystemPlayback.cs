using System.IO;
using System.Runtime.InteropServices;
using System.Text.Json;
using NAudio.CoreAudioApi;
using NAudio.CoreAudioApi.Interfaces;

namespace Separatit;

internal sealed class SystemPlayback(string journalPath)
{
    private static readonly Role[] Roles = [Role.Multimedia, Role.Console];
    private sealed record SavedDefaults(string Cable, Dictionary<Role, string> Previous);
    private FileStream? lease;

    internal void Connect(string cable)
    {
        lease ??= AcquireLease();
        try { WithPolicy((get, set) => Connect(cable, get, set)); }
        catch { ReleaseLease(); throw; }
    }

    internal void Restore()
    {
        try
        {
            if (!File.Exists(journalPath)) return;
            lease ??= AcquireLease();
            WithPolicy(Restore);
        }
        finally { ReleaseLease(); }
    }

    internal static void SetEndpointDescription(string id, string name)
    {
        var policy = (IPolicyConfig)new PolicyConfigClient();
        IntPtr text = IntPtr.Zero;
        try
        {
            text = Marshal.StringToCoTaskMemUni(name);
            var value = new PropVariant { vt = (short)VarEnum.VT_LPWSTR, pointerValue = text };
            var key = PropertyKeys.PKEY_Device_DeviceDesc;
            Marshal.ThrowExceptionForHR(policy.SetPropertyValue(id, false, ref key, ref value));
        }
        finally
        {
            Marshal.FreeCoTaskMem(text);
            Marshal.ReleaseComObject(policy);
        }
    }

    private FileStream AcquireLease()
    {
        Directory.CreateDirectory(Path.GetDirectoryName(journalPath)!);
        return new FileStream(journalPath + ".lock", FileMode.OpenOrCreate, FileAccess.Write,
            FileShare.None, 1, FileOptions.DeleteOnClose);
    }

    private void ReleaseLease()
    {
        lease?.Dispose();
        lease = null;
    }

    internal void Connect(string cable, Func<Role, string?> get, Action<Role, string> set)
    {
        Restore(get, set);
        var previous = new Dictionary<Role, string>();
        foreach (Role role in Roles)
        {
            string id = get(role) ?? throw new InvalidOperationException();
            if (!Same(id, cable)) previous.Add(role, id);
        }
        if (previous.Count == 0) return;

        // Keep the original devices on disk before changing Windows so the
        // next launch can recover even if the mixer was terminated.
        Directory.CreateDirectory(Path.GetDirectoryName(journalPath)!);
        string temp = journalPath + ".tmp";
        try
        {
            using (var stream = File.Create(temp))
            {
                JsonSerializer.Serialize(stream, new SavedDefaults(cable, previous));
                stream.Flush(flushToDisk: true);
            }
            File.Move(temp, journalPath, overwrite: true);
        }
        finally { File.Delete(temp); }

        try
        {
            foreach (Role role in previous.Keys) set(role, cable);
            foreach (Role role in Roles) Verify(get, role, cable);
        }
        catch
        {
            Restore(get, set);
            throw;
        }
    }

    internal void Restore(Func<Role, string?> get, Action<Role, string> set)
    {
        if (!File.Exists(journalPath)) return;
        var saved = JsonSerializer.Deserialize<SavedDefaults>(File.ReadAllBytes(journalPath)) ?? throw new InvalidDataException(journalPath);
        Exception? failure = null;
        foreach (Role role in Roles)
        {
            try
            {
                if (!saved.Previous.TryGetValue(role, out string? id) || !Same(get(role), saved.Cable)) continue;
                set(role, id);
                Verify(get, role, id);
            }
            catch (Exception error) { failure ??= error; }
        }
        if (failure is not null) throw new IOException("Could not restore Windows playback defaults.", failure);
        File.Delete(journalPath);
    }

    private static bool Same(string? left, string right) => string.Equals(left, right, StringComparison.OrdinalIgnoreCase);

    private static void Verify(Func<Role, string?> get, Role role, string id)
    {
        if (!Same(get(role), id)) throw new InvalidOperationException("Windows did not apply the playback device.");
    }

    private static void WithPolicy(Action<Func<Role, string?>, Action<Role, string>> action)
    {
        using var devices = new MMDeviceEnumerator();
        string? Get(Role role)
        {
            if (!devices.HasDefaultAudioEndpoint(DataFlow.Render, role)) return null;
            using var endpoint = devices.GetDefaultAudioEndpoint(DataFlow.Render, role);
            return endpoint.ID;
        }
        var policy = (IPolicyConfig)new PolicyConfigClient();
        try { action(Get, (role, id) => Marshal.ThrowExceptionForHR(policy.SetDefaultEndpoint(id, role))); }
        finally { Marshal.ReleaseComObject(policy); }
    }

    [ComImport, Guid("870AF99C-171D-4F9E-AF0D-E63DF40C2BC9")]
    private class PolicyConfigClient { }

    // IPolicyConfig is an undocumented Windows interface. The unused slots
    // keep SetDefaultEndpoint at its native vtable offset.
    [ComImport, Guid("F8679F50-850A-41CF-9C72-430F290290C8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IPolicyConfig
    {
        void GetMixFormat();
        void GetDeviceFormat();
        void ResetDeviceFormat();
        void SetDeviceFormat();
        void GetProcessingPeriod();
        void SetProcessingPeriod();
        void GetShareMode();
        void SetShareMode();
        void GetPropertyValue();

        [PreserveSig]
        int SetPropertyValue([MarshalAs(UnmanagedType.LPWStr)] string device,
            [MarshalAs(UnmanagedType.Bool)] bool effectsStore, ref PropertyKey key, ref PropVariant value);

        [PreserveSig]
        int SetDefaultEndpoint([MarshalAs(UnmanagedType.LPWStr)] string device, Role role);
    }
}
