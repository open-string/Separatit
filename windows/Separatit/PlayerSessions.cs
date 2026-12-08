using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using Microsoft.Win32.SafeHandles;
using NAudio.CoreAudioApi;
using NAudio.CoreAudioApi.Interfaces;

namespace Separatit;

internal sealed record PlayerIdentity(string Path, string AppId)
{
    internal static PlayerIdentity Read(uint pid)
    {
        using var handle = OpenProcess(0x1000, false, pid); // PROCESS_QUERY_LIMITED_INFORMATION
        if (handle.IsInvalid) throw new Win32Exception(Marshal.GetLastWin32Error());
        var image = new StringBuilder(32768);
        int length = image.Capacity;
        if (!QueryFullProcessImageNameW(handle, 0, image, ref length)) throw new Win32Exception(Marshal.GetLastWin32Error());
        var app = new StringBuilder(256);
        length = app.Capacity;
        int error = GetApplicationUserModelId(handle, ref length, app);
        if (error is not (0 or 15700 or 15703)) throw new Win32Exception(error); // No package or explicit app ID.
        return new(image.ToString(), error == 0 ? app.ToString() : "");
    }

    internal uint? FindRunning(uint lastPid)
    {
        using var self = Process.GetCurrentProcess();
        int session = self.SessionId;
        bool Matches(uint pid)
        {
            if (!ProcessIdToSessionId(pid, out uint ownerSession) || ownerSession != session) return false;
            try { return Read(pid) == this; }
            catch (Win32Exception) { return false; }
        }
        if (Matches(lastPid)) return lastPid;
        uint? found = null;
        foreach (var process in Process.GetProcessesByName(System.IO.Path.GetFileNameWithoutExtension(Path)))
        {
            using (process)
            {
                try
                {
                    if (found is null && process.SessionId == session && Matches((uint)process.Id)) found = (uint)process.Id;
                }
                catch (InvalidOperationException) { }
            }
        }
        return found;
    }

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern SafeProcessHandle OpenProcess(int access, bool inherit, uint pid);
    [DllImport("kernel32.dll")] private static extern bool ProcessIdToSessionId(uint pid, out uint session);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true, ExactSpelling = true)]
    private static extern bool QueryFullProcessImageNameW(SafeProcessHandle process, int flags, StringBuilder path, ref int size);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
    private static extern int GetApplicationUserModelId(SafeProcessHandle process, ref int length, StringBuilder appId);
}

internal readonly record struct PlayerSession(uint Pid, string Endpoint, bool Active);

internal static class PlayerSessions
{
    internal static List<PlayerSession> Read(MMDeviceEnumerator devices, uint root, string cable)
    {
        var tree = Descendants(root);
        var sessions = new List<PlayerSession>();
        bool cablePresent = false;
        foreach (var device in devices.EnumerateAudioEndPoints(DataFlow.Render, DeviceState.Active))
        {
            using (device)
            {
                string id = device.ID;
                if (id == cable) cablePresent = true;
                try
                {
                    var list = device.AudioSessionManager.Sessions;
                    for (int i = 0; i < list.Count; i++)
                    {
                        using var session = list[i];
                        uint pid = session.GetProcessID;
                        if (!tree.Contains(pid)) continue;
                        var state = session.State;
                        if (state != AudioSessionState.AudioSessionStateExpired)
                            sessions.Add(new(pid, id, state == AudioSessionState.AudioSessionStateActive));
                    }
                }
                catch (COMException error) when (error.HResult == unchecked((int)0x88890004)) { } // Device disconnected.
            }
        }
        if (!cablePresent) throw new PlayerRoutingException("playerCableLost");
        return sessions;
    }

    private static HashSet<uint> Descendants(uint root)
    {
        using var snapshot = CreateToolhelp32Snapshot(2, 0); // TH32CS_SNAPPROCESS
        if (snapshot.IsInvalid) throw new Win32Exception(Marshal.GetLastWin32Error());
        var entry = new ProcessEntry { Size = (uint)Marshal.SizeOf<ProcessEntry>() };
        if (!Process32FirstW(snapshot, ref entry)) throw new Win32Exception(Marshal.GetLastWin32Error());
        var children = new Dictionary<uint, List<uint>>();
        do
        {
            if (!children.TryGetValue(entry.Parent, out var group)) children[entry.Parent] = group = [];
            group.Add(entry.Pid);
        } while (Process32NextW(snapshot, ref entry));
        var tree = new HashSet<uint> { root };
        var queue = new Queue<uint>();
        queue.Enqueue(root);
        while (queue.TryDequeue(out var parent))
            if (children.TryGetValue(parent, out var group))
                foreach (uint pid in group) if (tree.Add(pid)) queue.Enqueue(pid);
        return tree;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct ProcessEntry
    {
        public uint Size, Usage, Pid;
        public UIntPtr Heap;
        public uint Module, Threads, Parent;
        public int Priority;
        public uint Flags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string Exe;
    }
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern SafeFileHandle CreateToolhelp32Snapshot(uint flags, uint pid);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, ExactSpelling = true, SetLastError = true)]
    private static extern bool Process32FirstW(SafeFileHandle snapshot, ref ProcessEntry entry);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
    private static extern bool Process32NextW(SafeFileHandle snapshot, ref ProcessEntry entry);
}
