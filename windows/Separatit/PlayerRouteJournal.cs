using System.IO;
using System.Text.Json;
using NAudio.CoreAudioApi;

namespace Separatit;

// Windows persists application outputs across restarts. Save both original roles
// before the first write, including null (follow the current system default).
internal sealed class PlayerRouteJournal(string path)
{
    internal sealed record Entry(PlayerIdentity Player, uint Pid, string Cable, string? Console, string? Multimedia);
    private readonly List<Entry> entries = File.Exists(path)
        ? JsonSerializer.Deserialize<List<Entry>>(File.ReadAllBytes(path)) ?? throw new InvalidDataException(path) : [];

    internal void Redirect(IPlayerAudioPolicy policy, uint pid, PlayerIdentity player, string cable, bool reapply)
    {
        var console = policy.Get(pid, Role.Console);
        var multimedia = policy.Get(pid, Role.Multimedia);
        if ((!Same(console, cable) || !Same(multimedia, cable)) && !entries.Any(e => e.Player == player))
        {
            entries.Add(new(player, pid, cable, console, multimedia));
            Save();
        }
        // Update the media role before notifying clients that follow the console default.
        if (reapply || !Same(multimedia, cable)) Write(policy, pid, Role.Multimedia, cable);
        if (reapply || !Same(console, cable)) Write(policy, pid, Role.Console, cable);
    }

    internal void Restore(IPlayerAudioPolicy policy, Func<Entry, uint?> find)
    {
        Exception? failure = null;
        foreach (var entry in entries.ToArray().Reverse())
        {
            try
            {
                if (find(entry) is not { } pid) continue; // Retry when this player is running again.
                // Take both readings before writing. Respect a device the user selected meanwhile.
                bool console = Same(policy.Get(pid, Role.Console), entry.Cable);
                bool multimedia = Same(policy.Get(pid, Role.Multimedia), entry.Cable);
                if (multimedia && !Same(entry.Multimedia, entry.Cable)) Write(policy, pid, Role.Multimedia, entry.Multimedia);
                if (console && !Same(entry.Console, entry.Cable)) Write(policy, pid, Role.Console, entry.Console);
                entries.Remove(entry);
                Save();
            }
            catch (Exception error) { failure ??= error; }
        }
        if (failure is not null) throw new PlayerRoutingException("playerRestoreFailed", failure);
    }

    internal static bool Same(string? a, string? b) => string.Equals(a, b, StringComparison.OrdinalIgnoreCase);

    private static void Write(IPlayerAudioPolicy policy, uint pid, Role role, string? id)
    {
        policy.Set(pid, role, id);
        if (!Same(policy.Get(pid, role), id)) throw new PlayerRoutingException("playerRouteFailed");
    }

    private void Save()
    {
        if (entries.Count == 0) { File.Delete(path); return; }
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        string temp = path + ".tmp";
        using (var stream = new FileStream(temp, FileMode.Create, FileAccess.Write, FileShare.None))
        {
            JsonSerializer.Serialize(stream, entries);
            stream.Flush(flushToDisk: true);
        }
        File.Move(temp, path, overwrite: true);
    }
}

internal sealed class PlayerRoutingException(string key, Exception? cause = null) : Exception(key, cause)
{
    internal string Key => Message;
}
