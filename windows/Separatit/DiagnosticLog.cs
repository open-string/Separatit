using System.Diagnostics;
using System.Reflection;
using Microsoft.Win32;

namespace Separatit;

// Record app event codes, hardware models and counters. Keep audio, user paths and raw exception
// messages out of reports. Calls that format events run outside the block mixer.
internal sealed class DiagnosticLog
{
    private readonly Queue<string> events = new();
    private readonly long origin = Stopwatch.GetTimestamp();

    internal static string Version { get; } = typeof(DiagnosticLog).Assembly
        .GetCustomAttribute<AssemblyInformationalVersionAttribute>()?.InformationalVersion ?? "unknown";

    internal static string SystemInfo()
    {
        string? cpu = Registry.GetValue(@"HKEY_LOCAL_MACHINE\HARDWARE\DESCRIPTION\System\CentralProcessor\0",
            "ProcessorNameString", null) as string;
        return $"Windows {Environment.OSVersion.Version} · {cpu?.Trim() ?? "Unknown CPU"}";
    }

    internal static string IssueUrl() =>
        "https://github.com/open-string/seperatit-downloads/issues/new?template=bug_report.yml" +
        "&version=" + Uri.EscapeDataString(Version) + "&system=" + Uri.EscapeDataString(SystemInfo());

    internal void Record(string line)
    {
        long seconds = (long)Stopwatch.GetElapsedTime(origin).TotalSeconds;
        lock (events)
        {
            if (events.Count == 120) events.Dequeue();
            events.Enqueue($"+{seconds}s {line}");
        }
    }

    internal string Report(string playback)
    {
        string recent;
        lock (events) recent = string.Join(Environment.NewLine, events);
        return $"Separatit {Version}\r\n{SystemInfo()}\r\n{playback}\r\n\r\n{recent}\r\n";
    }
}
