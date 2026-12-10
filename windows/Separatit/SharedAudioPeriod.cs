using System.Diagnostics;
using System.Runtime.InteropServices;
using NAudio.CoreAudioApi;
using NAudio.CoreAudioApi.Interfaces;
using NAudio.Wave;

namespace Separatit;

internal static class SharedAudioPeriod
{
    private const uint AllComContexts = 23;

    internal static AudioClient? TryOpen(string id, WaveFormat? format, out int periodFrames, bool render = false)
    {
        periodFrames = 0;
        IDeviceEnumerator? enumerator = null;
        IDevice? device = null;
        object? instance = null;
        AudioClient? client = null;
        try
        {
            enumerator = (IDeviceEnumerator)new DeviceEnumerator();
            if (enumerator.GetDevice(id, out device) < 0 || device is null) return null;
            var iid = typeof(IAudioClient).GUID;
            if (device.Activate(in iid, AllComContexts, IntPtr.Zero, out instance) < 0 || instance is not IAudioClient3 lowLatency)
                return null;

            client = new AudioClient((IAudioClient)instance);
            format ??= client.MixFormat;
            if (lowLatency.GetSharedModeEnginePeriod(format, out _, out uint fundamental, out uint minimum, out uint maximum) < 0)
                return null;
            int period = MonitoringBuffer.SelectPeriod(format.SampleRate, (int)fundamental, (int)minimum, (int)maximum, render);
            if (period == 0 || lowLatency.InitializeSharedAudioStream(AudioClientStreamFlags.EventCallback, (uint)period, format, IntPtr.Zero) < 0)
                return null;

            periodFrames = period;
            return client;
        }
        catch (Exception error) when (error is COMException or InvalidCastException or NotImplementedException)
        {
            Debug.WriteLine(error);
            return null;
        }
        finally
        {
            if (periodFrames == 0)
            {
                if (client is not null) client.Dispose();
                else if (instance is not null) Marshal.ReleaseComObject(instance);
            }
            if (device is not null) Marshal.ReleaseComObject(device);
            if (enumerator is not null) Marshal.ReleaseComObject(enumerator);
        }
    }

    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
    private class DeviceEnumerator { }

    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IDeviceEnumerator
    {
        void EnumAudioEndpoints();
        void GetDefaultAudioEndpoint();
        [PreserveSig]
        int GetDevice([MarshalAs(UnmanagedType.LPWStr)] string id, out IDevice device);
    }

    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IDevice
    {
        [PreserveSig]
        int Activate(in Guid iid, uint context, IntPtr parameters, [MarshalAs(UnmanagedType.IUnknown)] out object instance);
    }

    // The base methods reserve the IAudioClient and IAudioClient2 vtable slots.
    // The NAudio AudioClient wrapper supplies their implementations to callers.
    [ComImport, Guid("7ED4EE07-8E67-4CD4-8C1A-2B7A5987AD42"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IAudioClient3
    {
        void Initialize();
        void GetBufferSize();
        void GetStreamLatency();
        void GetCurrentPadding();
        void IsFormatSupported();
        void GetMixFormat();
        void GetDevicePeriod();
        void Start();
        void Stop();
        void Reset();
        void SetEventHandle();
        void GetService();
        void IsOffloadCapable();
        void SetClientProperties();
        void GetBufferSizeLimits();

        [PreserveSig]
        int GetSharedModeEnginePeriod([In] WaveFormat format, out uint defaultPeriod, out uint fundamentalPeriod,
            out uint minPeriod, out uint maxPeriod);
        void GetCurrentSharedModeEnginePeriod();
        [PreserveSig]
        int InitializeSharedAudioStream(AudioClientStreamFlags flags, uint period, [In] WaveFormat format, IntPtr sessionGuid);
    }
}
