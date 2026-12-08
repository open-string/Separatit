using System.Threading;
using System.Windows;

namespace Separatit;

public partial class App : Application
{
    private EventWaitHandle? showMixer;
    private RegisteredWaitHandle? listener;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        if (e.Args is ["--test-gpu", var report])
        {
            Shutdown(GpuDiagnostics.Run(report));
            return;
        }
        if (e.Args is ["--probe", var path, var result])
        {
            Shutdown(VstInstrument.sm_vst_probe(path, result));
            return;
        }

        // The same event arbitrates first launch and remembers a reopen request
        // arriving before the first window is ready. Plugin probes stay independent.
        showMixer = new EventWaitHandle(false, EventResetMode.AutoReset, @"Local\Openstring.Separatit.ShowMixer", out bool first);
        if (!first)
        {
            showMixer.Set();
            Shutdown();
            return;
        }
        var mixer = new MixerWindow();
        MainWindow = mixer;
        mixer.Show();
        listener = ThreadPool.RegisterWaitForSingleObject(showMixer, (_, _) =>
            Dispatcher.BeginInvoke(() => { if (mixer.IsLoaded) mixer.RestoreWindow(); }), null, Timeout.Infinite, false);
    }

    protected override void OnExit(ExitEventArgs e)
    {
        listener?.Unregister(null);
        showMixer?.Dispose();
        base.OnExit(e);
    }
}
