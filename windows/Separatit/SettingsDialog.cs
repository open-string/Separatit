using System.Windows;
using System.Windows.Controls;
using System.Windows.Automation;
using System.Windows.Input;
using System.Windows.Media;

namespace Separatit;

internal sealed class SettingsDialog : Window
{
    internal SettingsDialog(MixerWindow owner, string appearance, string language, bool tray)
    {
        Owner = owner;
        Title = owner.Text("settings");
        Width = 400;
        SizeToContent = SizeToContent.Height;
        ResizeMode = ResizeMode.NoResize;
        WindowStartupLocation = WindowStartupLocation.CenterOwner;
        Resources.MergedDictionaries.Add(owner.Resources);
        SetResourceReference(BackgroundProperty, "Surface");
        SetResourceReference(ForegroundProperty, "Ink");
        Icon = owner.Icon;
        PreviewKeyDown += (_, args) => { if (args.Key == Key.Escape) Close(); };
        Build(owner, appearance, language, tray);
    }

    private void Build(MixerWindow owner, string appearance, string language, bool tray)
    {
        Title = owner.Text("settings");
        var panel = new StackPanel { Margin = new Thickness(20) };

        var choices = new[] { ("System", owner.Text("systemAppearance")), ("Light", owner.Text("light")), ("Dark", owner.Text("dark")) };
        var appearanceChoice = new ComboBox { ItemsSource = choices.Select(item => item.Item2), SelectedIndex = Array.FindIndex(choices, item => item.Item1 == appearance), Width = 148 };
        panel.Children.Add(Row(owner.Text("appearance"), appearanceChoice));
        appearanceChoice.SelectionChanged += (_, _) =>
        {
            if (appearanceChoice.SelectedIndex >= 0) owner.SetAppearance(appearance = choices[appearanceChoice.SelectedIndex].Item1);
        };

        var engine = new ComboBox
        {
            ItemsSource = new[] { owner.Text("automaticEngine"), "SCNet (CPU)", "GPU (Vulkan)" },
            SelectedIndex = (int)owner.Engine, Width = 148
        };
        panel.Children.Add(Row(owner.Text("separationEngine"), engine));
        AutomationProperties.SetAutomationId(engine, "engineMode");
        var adapter = new TextBlock { FontSize = 12, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 0, 0, 12) };
        adapter.SetResourceReference(ForegroundProperty, "Secondary");
        panel.Children.Add(adapter);
        async Task ShowAdapter()
        {
            if (engine.SelectedIndex == (int)EngineMode.Cpu)
            {
                adapter.Visibility = Visibility.Collapsed;
                return;
            }
            string? gpu;
            try { gpu = await Task.Run(NativeAudio.DiscreteGpu); }
            catch (Exception error) { adapter.Text = error.Message; adapter.Visibility = Visibility.Visible; return; }
            adapter.Text = gpu ?? (engine.SelectedIndex == (int)EngineMode.Gpu ? owner.Text("gpuUnavailable") : "SCNet (CPU)");
            adapter.Visibility = engine.SelectedIndex == (int)EngineMode.Cpu ? Visibility.Collapsed : Visibility.Visible;
        }
        engine.Loaded += async (_, _) => await ShowAdapter();
        engine.SelectionChanged += async (_, _) =>
        {
            if (!engine.IsEnabled || engine.SelectedIndex < 0) return;
            engine.IsEnabled = false;
            try
            {
                var change = owner.SetEngine((EngineMode)engine.SelectedIndex);
                await ShowAdapter();
                await change;
                engine.SelectedIndex = (int)owner.Engine;
            }
            finally { engine.IsEnabled = true; }
        };

        var trayCheck = new CheckBox { IsChecked = tray, VerticalAlignment = VerticalAlignment.Center };
        panel.Children.Add(Row(owner.Text("tray"), trayCheck));
        var trayNote = new TextBlock
        {
            Text = owner.Text("trayNote"), FontSize = 12, TextWrapping = TextWrapping.Wrap,
            Margin = new Thickness(0, 0, 0, 14)
        };
        trayNote.SetResourceReference(ForegroundProperty, "Secondary");
        panel.Children.Add(trayNote);
        trayCheck.Click += (_, _) => owner.SetTray(tray = trayCheck.IsChecked == true);

        var languageChoice = new ComboBox
        {
            Width = 148, ItemsSource = Labels.Languages.Select(item => item.Name),
            SelectedIndex = Array.FindIndex(Labels.Languages, item => item.Code == language)
        };
        panel.Children.Add(Row(owner.Text("language"), languageChoice));
        languageChoice.SelectionChanged += (_, _) =>
        {
            if (languageChoice.SelectedIndex >= 0)
            {
                language = Labels.Languages[languageChoice.SelectedIndex].Code;
                owner.SetLanguage(language);
                Build(owner, appearance, language, tray);
            }
        };

        var routing = new Button { Content = owner.Text("audioRouting"), HorizontalAlignment = HorizontalAlignment.Left, Padding = new Thickness(8, 4, 8, 4), Margin = new Thickness(0, 8, 0, 0) };
        routing.Click += async (_, _) => { Close(); await owner.PickIsolation(); };
        panel.Children.Add(routing);
        var guide = new Button { Content = owner.Text("tour.show") + " (F1)", HorizontalAlignment = HorizontalAlignment.Left,
            Padding = new Thickness(8, 4, 8, 4), Margin = new Thickness(0, 8, 0, 0) };
        guide.Click += (_, _) => { Close(); owner.ShowTour(); };
        panel.Children.Add(guide);
        Content = panel;
    }

    private static DockPanel Row(string title, FrameworkElement picker)
    {
        var row = new DockPanel { Margin = new Thickness(0, 0, 0, 12) };
        AutomationProperties.SetName(picker, title);
        DockPanel.SetDock(picker, Dock.Right);
        row.Children.Add(picker);
        row.Children.Add(new TextBlock { Text = title, VerticalAlignment = VerticalAlignment.Center });
        return row;
    }
}
