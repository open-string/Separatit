using System.IO;
using NAudio.CoreAudioApi;

namespace Separatit;

internal static partial class Program
{
    private static bool HasLiveCableFixture => Environment.GetEnvironmentVariable("SEPARATIT_REQUIRE_ROUTE_TEST") == "1";

    private static (string Id, string Name, bool Cable)[] ReadPlaybackDefaults()
    {
        using var devices = new MMDeviceEnumerator();
        return new[] { Role.Console, Role.Multimedia, Role.Communications }.Select(role =>
        {
            using var endpoint = devices.GetDefaultAudioEndpoint(DataFlow.Render, role);
            return (endpoint.ID, endpoint.FriendlyName, VBCable.IsBasicAdapter(endpoint) && !VBCable.IsExtendedInput(endpoint.FriendlyName));
        }).ToArray();
    }

    private static object VerifySystemPlayback(string evidence)
    {
        string path = Path.Combine(Path.GetFullPath(evidence), Guid.NewGuid().ToString("N"), "system-playback.json");
        var defaults = new Dictionary<Role, string>
        {
            [Role.Console] = "speakers",
            [Role.Multimedia] = "headphones",
            [Role.Communications] = "headset"
        };
        string Get(Role role) => defaults[role];
        void Set(Role role, string id) => defaults[role] = id;

        var playback = new SystemPlayback(path);
        playback.Connect("cable", Get, Set);
        Check(Get(Role.Console) == "cable" && Get(Role.Multimedia) == "cable" && Get(Role.Communications) == "headset",
            "System audio must switch both playback roles and preserve the communications device.");
        new SystemPlayback(path).Restore(Get, Set);
        Check(Get(Role.Console) == "speakers" && Get(Role.Multimedia) == "headphones" && !File.Exists(path),
            "A new instance must be able to restore both playback roles from disk.");

        playback.Connect("cable", Get, Set);
        Set(Role.Console, "new-speakers");
        playback.Restore(Get, Set);
        Check(Get(Role.Console) == "new-speakers" && Get(Role.Multimedia) == "headphones",
            "Restoring the route overwrote a device the user chose during playback.");

        Set(Role.Multimedia, "cable");
        playback.Connect("cable", Get, Set);
        playback.Restore(Get, Set);
        Check(Get(Role.Multimedia) == "cable" && Get(Role.Console) == "new-speakers",
            "Restoring the route changed a device already on the cable before launch.");
        Set(Role.Multimedia, "headphones");

        bool switchFailed = false;
        try
        {
            playback.Connect("cable", Get, (role, id) =>
            {
                if (role == Role.Console && id == "cable") throw new InvalidOperationException();
                Set(role, id);
            });
        }
        catch (InvalidOperationException) { switchFailed = true; }
        Check(switchFailed && Get(Role.Multimedia) == "headphones" && Get(Role.Console) == "new-speakers" && !File.Exists(path),
            "A partial switch must restore the playback role it changed.");

        return new { status = "passed", recoveredAfterRestart = true, keptUserChanges = true, rolledBackPartialSwitch = true };
    }
}
