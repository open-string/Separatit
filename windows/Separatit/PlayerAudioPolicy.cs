using System.Runtime.InteropServices;
using NAudio.CoreAudioApi;

namespace Separatit;

internal interface IPlayerAudioPolicy
{
    string? Get(uint pid, Role role);
    void Set(uint pid, Role role, string? endpoint);
}

// The Windows volume mixer's per-application output preference. The two
// AudioPolicyConfig interfaces use the same Set/Get slots and separate IIDs.
internal sealed class PlayerAudioPolicy : IPlayerAudioPolicy, IDisposable
{
    private static readonly Guid CurrentInterfaceId = new("ab3d4648-e242-459f-b02f-541c70306324");
    private static readonly Guid DownlevelInterfaceId = new("2a59116d-6c4f-45e0-a74f-707e3fef9258");
    private const string RuntimeClass = "Windows.Media.Internal.AudioPolicyConfig";
    private readonly IntPtr factory;
    private readonly GetEndpoint get;
    private readonly SetEndpoint set;

    internal static string RenderId(string id) => @"\\?\SWD#MMDEVAPI#" + id + "#{e6327cad-dcec-4949-ae8a-991e976a79d2}";

    internal PlayerAudioPolicy()
    {
        int apartment = Thread.CurrentThread.GetApartmentState() == ApartmentState.STA ? 0 : 1;
        Marshal.ThrowExceptionForHR(RoInitialize(apartment));
        try
        {
            using var name = new HString(RuntimeClass);
            var hr = RoGetActivationFactory(name.Handle, in CurrentInterfaceId, out factory);
            if (hr == unchecked((int)0x80004002)) // E_NOINTERFACE on older builds
                hr = RoGetActivationFactory(name.Handle, in DownlevelInterfaceId, out factory);
            Marshal.ThrowExceptionForHR(hr);
            // Six IInspectable slots, then 19 audio-policy methods before Set/Get.
            var table = Marshal.ReadIntPtr(factory);
            set = Marshal.GetDelegateForFunctionPointer<SetEndpoint>(Marshal.ReadIntPtr(table, 25 * IntPtr.Size));
            get = Marshal.GetDelegateForFunctionPointer<GetEndpoint>(Marshal.ReadIntPtr(table, 26 * IntPtr.Size));
        }
        catch
        {
            if (factory != IntPtr.Zero) Marshal.Release(factory);
            RoUninitialize();
            throw;
        }
    }

    public string? Get(uint pid, Role role)
    {
        int hr = get(factory, pid, DataFlow.Render, role, out var value);
        try
        {
            if (hr == unchecked((int)0x80070490)) return null; // No explicit preference.
            Marshal.ThrowExceptionForHR(hr);
            var buffer = WindowsGetStringRawBuffer(value, out int length);
            return length == 0 ? null : Marshal.PtrToStringUni(buffer, length);
        }
        finally { WindowsDeleteString(value); }
    }

    public void Set(uint pid, Role role, string? endpoint)
    {
        using var value = new HString(endpoint);
        Marshal.ThrowExceptionForHR(set(factory, pid, DataFlow.Render, role, value.Handle));
    }

    public void Dispose() { Marshal.Release(factory); RoUninitialize(); }

    private sealed class HString : IDisposable
    {
        internal readonly IntPtr Handle;
        internal HString(string? value)
        {
            if (value is not null)
                Marshal.ThrowExceptionForHR(WindowsCreateString(value, value.Length, out Handle));
        }
        public void Dispose() => WindowsDeleteString(Handle);
    }

    [UnmanagedFunctionPointer(CallingConvention.StdCall)]
    private delegate int GetEndpoint(IntPtr self, uint pid, DataFlow flow, Role role, out IntPtr value);
    [UnmanagedFunctionPointer(CallingConvention.StdCall)]
    private delegate int SetEndpoint(IntPtr self, uint pid, DataFlow flow, Role role, IntPtr value);
    [DllImport("combase.dll")] private static extern int RoInitialize(int apartment);
    [DllImport("combase.dll")] private static extern void RoUninitialize();
    [DllImport("combase.dll")] private static extern int RoGetActivationFactory(IntPtr name, in Guid iid, out IntPtr factory);
    [DllImport("combase.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
    private static extern int WindowsCreateString(string value, int length, out IntPtr result);
    [DllImport("combase.dll")] private static extern IntPtr WindowsGetStringRawBuffer(IntPtr value, out int length);
    [DllImport("combase.dll")] private static extern int WindowsDeleteString(IntPtr value);
}
