using System.Windows;

namespace Seperatit;

public partial class App : Application
{
    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        if (e.Args is ["--probe", var path, var result])
        {
            Shutdown(VstInstrument.sm_vst_probe(path, result));
            return;
        }
        MainWindow = new MixerWindow();
        MainWindow.Show();
    }
}
