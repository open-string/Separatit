using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using Microsoft.Win32;

namespace Separatit;

internal sealed class DiagnosticDialog : Window
{
    internal DiagnosticDialog(Window window, MixerWindow mixer, string report)
    {
        Owner = window;
        Title = mixer.Text("diagnostics.export");
        Width = 530;
        Height = 365;
        MinWidth = 400;
        MinHeight = 285;
        ShowInTaskbar = false;
        WindowStartupLocation = WindowStartupLocation.CenterOwner;
        Background = mixer.BrushFor("Surface");
        Foreground = mixer.BrushFor("Ink");

        var body = new DockPanel { Margin = new Thickness(16) };
        var notice = new TextBlock
        {
            Text = mixer.Text("diagnostics.publicNotice"), TextWrapping = TextWrapping.Wrap,
            Margin = new Thickness(0, 0, 0, 10)
        };
        DockPanel.SetDock(notice, Dock.Top);
        body.Children.Add(notice);

        var buttons = new StackPanel
        {
            Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right,
            Margin = new Thickness(0, 12, 0, 0)
        };
        var save = new Button { Content = mixer.Text("diagnostics.save"), Padding = new Thickness(10, 4, 10, 4) };
        save.Click += (_, _) =>
        {
            var dialog = new SaveFileDialog { FileName = "Separatit-diagnostics.txt", DefaultExt = ".txt", Filter = "Text (*.txt)|*.txt" };
            if (dialog.ShowDialog(this) != true) return;
            try { File.WriteAllText(dialog.FileName, report); Close(); }
            catch (Exception error) when (error is IOException or UnauthorizedAccessException)
            { MessageBox.Show(this, error.Message, Title, MessageBoxButton.OK, MessageBoxImage.Warning); }
        };
        buttons.Children.Add(save);
        buttons.Children.Add(new Button
        {
            Content = mixer.Text("cancel"), IsCancel = true, Padding = new Thickness(10, 4, 10, 4),
            Margin = new Thickness(8, 0, 0, 0)
        });
        DockPanel.SetDock(buttons, Dock.Bottom);
        body.Children.Add(buttons);
        body.Children.Add(new TextBox
        {
            Text = report, IsReadOnly = true, TextWrapping = TextWrapping.Wrap,
            FontFamily = new FontFamily("Consolas"), Padding = new Thickness(8),
            VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
            Background = mixer.BrushFor("Surface"), Foreground = mixer.BrushFor("Ink")
        });
        Content = body;
    }
}
