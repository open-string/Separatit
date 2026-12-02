using System.Windows;

namespace Separatit;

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
        if (NativeAudio.DiscreteGpu() is null)
        {
            var labels = new Labels { Code = Labels.Preferred() };
            MessageBox.Show(labels.Get("gpuRequired"), "Separatit", MessageBoxButton.OK, MessageBoxImage.Warning);
            Shutdown(1);
            return;
        }
        MainWindow = new MixerWindow();
        MainWindow.Show();
    }
}
