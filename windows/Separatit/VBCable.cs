using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Net.Http;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text.Json;
using NAudio.CoreAudioApi;

namespace Separatit;

internal static class VBCable
{
    internal const string ArchiveName = "VB-CABLE.zip";
    internal const string Website = "https://vb-audio.com/Cable/";
    internal const string FactoryPlaybackName = "CABLE Input";
    private const string PlaybackName = "Separatit Audio";
    private const uint HardwareIds = 2;
    private const uint Service = 5;

    internal sealed record Package(string Url, string Sha256, string Installer);

    internal static Package OfficialPackage()
    {
        using var stream = typeof(VBCable).Assembly.GetManifestResourceStream("Separatit.Assets.VBCable.json")!;
        return JsonSerializer.Deserialize<Package>(stream, new JsonSerializerOptions(JsonSerializerDefaults.Web))!;
    }

    internal static async Task LaunchInstaller()
    {
        var package = OfficialPackage();
        var bundle = Path.Combine(AppContext.BaseDirectory, "drivers", ArchiveName);
        byte[] bytes;
        if (File.Exists(bundle)) bytes = await File.ReadAllBytesAsync(bundle);
        else
        {
            using var http = new HttpClient { Timeout = TimeSpan.FromSeconds(30), MaxResponseContentBufferSize = 2 * 1024 * 1024 };
            bytes = await http.GetByteArrayAsync(package.Url);
        }
        if (!VerifyArchive(bytes, package)) throw new InvalidDataException("The VB-Audio download did not match its expected SHA-256.");

        var staging = Directory.CreateTempSubdirectory("Separatit-VBCable-");
        try
        {
            await Task.Run(() =>
            {
                using var archive = new ZipArchive(new MemoryStream(bytes));
                archive.ExtractToDirectory(staging.FullName);
            });
            using var installer = Process.Start(new ProcessStartInfo(Path.Combine(staging.FullName, package.Installer))
            {
                WorkingDirectory = staging.FullName,
                UseShellExecute = true,
                Verb = "runas"
            }) ?? throw new InvalidOperationException("The VB-Audio installer did not start.");
            await installer.WaitForExitAsync();
            TryApplyPlaybackName();
        }
        finally
        {
            try { staging.Delete(true); }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }
    }

    internal static bool VerifyArchive(byte[] bytes, Package package) =>
        Convert.ToHexString(SHA256.HashData(bytes)).Equals(package.Sha256, StringComparison.OrdinalIgnoreCase);

    internal static void TryApplyPlaybackName()
    {
        try
        {
            using var devices = new MMDeviceEnumerator();
            foreach (var endpoint in devices.EnumerateAudioEndPoints(DataFlow.Render, DeviceState.Active))
            {
                using (endpoint)
                {
                    if (!HasFactoryPlaybackName(PlaybackDescription(endpoint), endpoint.FriendlyName,
                            endpoint.DeviceFriendlyName) || !IsBasicAdapter(endpoint)) continue;

                    SystemPlayback.SetEndpointDescription(endpoint.ID, PlaybackName);
                    using var updated = devices.GetDevice(endpoint.ID);
                    if (PlaybackDescription(updated) != PlaybackName)
                        Debug.WriteLine("Windows did not apply the Separatit Audio playback name.");
                    return;
                }
            }
        }
        catch (Exception error) when (error is COMException or UnauthorizedAccessException or InvalidCastException)
        {
            Debug.WriteLine(error);
        }
    }

    internal static string PlaybackDisplayName(MMDevice endpoint) =>
        PlaybackDescription(endpoint) == PlaybackName ? PlaybackName : endpoint.FriendlyName;

    private static string? PlaybackDescription(MMDevice endpoint) =>
        endpoint.Properties[PropertyKeys.PKEY_Device_DeviceDesc]?.Value as string;

    internal static bool HasFactoryPlaybackName(string? description, string name, string adapterName) =>
        description == FactoryPlaybackName && (name == FactoryPlaybackName || name == $"{FactoryPlaybackName} ({adapterName})");

    internal static bool IsBasicAdapter(MMDevice device)
    {
        // On Windows 11 the MMDevice store can omit both controller properties.
        // The endpoint's PnP devnode still has the audio adapter as its parent.
        if (HasBasicCableParent(@"SWD\MMDEVAPI\" + device.ID)) return true;
        var store = device.Properties;
        foreach (var key in new[] { PropertyKeys.PKEY_Device_ControllerDeviceId, PropertyKeys.PKEY_Device_InstanceId })
        {
            if (store.Contains(key) && store[key].Value is string id && HasBasicCableParent(id)) return true;
        }
        return false;
    }

    private static bool HasBasicCableParent(string id)
    {
        if (CM_Locate_DevNodeW(out uint node, id, 0) != 0) return false;
        for (int depth = 0; depth < 16; depth++)
        {
            if (MatchesBasicAdapter(ReadProperty(node, Service, 1), ReadProperty(node, HardwareIds, 7))) return true;
            if (CM_Get_Parent(out uint parent, node, 0) != 0 || parent == node) break;
            node = parent;
        }
        return false;
    }

    // Both render pins can advertise a stereo mix format. The vendor gives the
    // additional pin this name, even on localized Windows installations.
    internal static bool IsExtendedInput(string name) => name.Contains("CABLE In 16", StringComparison.OrdinalIgnoreCase);

    internal static bool MatchesBasicAdapter(string service, string hardwareIds) =>
        service.TrimEnd('\0').Equals("VBAudioVACMME", StringComparison.OrdinalIgnoreCase) &&
        hardwareIds.Split('\0', StringSplitOptions.RemoveEmptyEntries).Any(id =>
            id.Equals("VBAudioVACWDM", StringComparison.OrdinalIgnoreCase) ||
            id.Equals(@"ROOT\VBAudioVACWDM", StringComparison.OrdinalIgnoreCase));

    internal static bool SendConflicts(MMDeviceEnumerator devices, string id, string? isolation)
    {
        if (isolation == id) return true;
        if (isolation is not null)
        {
            using var selected = devices.GetDevice(isolation);
            if (IsBasicAdapter(selected)) return true;
        }
        return IsSystemOutput(devices, id);
    }

    internal static bool IsSameCable(MMDeviceEnumerator devices, MMDevice output, string? isolation)
    {
        if (isolation is null || !IsBasicAdapter(output)) return false;
        using var source = devices.GetDevice(isolation);
        return IsBasicAdapter(source);
    }

    private static bool IsSystemOutput(MMDeviceEnumerator devices, string id) =>
        Enum.GetValues<Role>().Any(role =>
        {
            if (!devices.HasDefaultAudioEndpoint(DataFlow.Render, role)) return false;
            using var endpoint = devices.GetDefaultAudioEndpoint(DataFlow.Render, role);
            return id == endpoint.ID || IsBasicAdapter(endpoint);
        });

    private static string ReadProperty(uint node, uint property, uint expectedType)
    {
        var bytes = new byte[2048];
        uint size = (uint)bytes.Length;
        return CM_Get_DevNode_Registry_PropertyW(node, property, out uint type, bytes, ref size, 0) == 0 && type == expectedType
            ? System.Text.Encoding.Unicode.GetString(bytes, 0, (int)size) : "";
    }

    [DllImport("cfgmgr32.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
    private static extern uint CM_Locate_DevNodeW(out uint node, string id, uint flags);

    [DllImport("cfgmgr32.dll", ExactSpelling = true)]
    private static extern uint CM_Get_Parent(out uint parent, uint node, uint flags);

    [DllImport("cfgmgr32.dll", ExactSpelling = true)]
    private static extern uint CM_Get_DevNode_Registry_PropertyW(uint node, uint property, out uint type,
        [Out] byte[] buffer, ref uint length, uint flags);
}
