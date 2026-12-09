using System.Windows;
using System.Windows.Documents;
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
        owner.Themed(this);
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

        Section(panel);
        var tiers = new[]
        {
            (SeparationTier.Automatic, owner.Text("automaticEngine")),
            (SeparationTier.PowerSaving, owner.Text("powerSaving") + " · " + owner.Text("aboutMilliseconds", 497)),
            (SeparationTier.Standard, owner.Text("standardTier") + " · " + owner.Text("aboutMilliseconds", 417)),
            (SeparationTier.LowLatency, owner.Text("lowLatency") + " · " + owner.Text("aboutMilliseconds", 337))
        };
        bool engineAllowsTiers = owner.Engine == EngineMode.Gpu;
        var performance = new StackPanel { IsEnabled = engineAllowsTiers };
        AutomationProperties.SetAutomationId(performance, "performance");
        panel.Children.Add(Heading(owner.Text("performance")));
        panel.Children.Add(performance);
        var performanceNote = Note(owner.Text("performanceNote"));
        panel.Children.Add(performanceNote);
        foreach (var (tier, label) in tiers)
        {
            var choice = new RadioButton { Content = label, IsChecked = owner.Tier == tier, Margin = new Thickness(0, 0, 0, 5) };
            AutomationProperties.SetAutomationId(choice, "tier" + tier);
            performance.Children.Add(choice);
            choice.Checked += async (_, _) =>
            {
                if (!performance.IsEnabled || owner.Tier == tier) return;
                performance.IsEnabled = false;
                try
                {
                    await owner.SetTier(tier);
                    ((RadioButton)performance.Children[Array.FindIndex(tiers, item => item.Item1 == owner.Tier)]).IsChecked = true;
                }
                finally { performance.IsEnabled = engineAllowsTiers; }
            };
        }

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
        void SetTierAvailability(bool available)
        {
            engineAllowsTiers = available;
            performance.IsEnabled = available;
            performanceNote.Text = owner.Text(available ? "performanceNote" : "performanceRequiresGpu");
        }
        async Task ShowAdapter()
        {
            int requested = engine.SelectedIndex;
            if (requested == (int)EngineMode.Cpu)
            {
                adapter.Visibility = Visibility.Collapsed;
                SetTierAvailability(false);
                return;
            }
            string? gpu;
            try { gpu = await Task.Run(NativeAudio.DiscreteGpu); }
            catch (Exception error)
            {
                if (engine.SelectedIndex != requested) return;
                adapter.Text = error.Message;
                adapter.Visibility = Visibility.Visible;
                SetTierAvailability(false);
                return;
            }
            if (engine.SelectedIndex != requested) return;
            SetTierAvailability(gpu is not null);
            adapter.Text = gpu ?? (engine.SelectedIndex == (int)EngineMode.Gpu ? owner.Text("gpuUnavailable") : "SCNet (CPU)");
            adapter.Visibility = engine.SelectedIndex == (int)EngineMode.Cpu ? Visibility.Collapsed : Visibility.Visible;
        }
        engine.Loaded += async (_, _) => await ShowAdapter();
        engine.SelectionChanged += async (_, _) =>
        {
            if (!engine.IsEnabled || engine.SelectedIndex < 0) return;
            engine.IsEnabled = false;
            performance.IsEnabled = false;
            try
            {
                await owner.SetEngine((EngineMode)engine.SelectedIndex);
                engine.SelectedIndex = (int)owner.Engine;
                await ShowAdapter();
            }
            finally { engine.IsEnabled = true; }
        };

        Section(panel);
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

        Section(panel);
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
        Section(panel);
        panel.Children.Add(Heading(owner.Text("aboutUs")));
        var version = typeof(SettingsDialog).Assembly.GetName().Version;
        panel.Children.Add(Row("Separatit", Note(version?.ToString(3) ?? "")));
        string site = language is "zh-Hans" or "zh-Hant" ? "https://openstring.fyi/zh/" : "https://openstring.fyi/";
        AddLink("Openstring · openstring.fyi", site);
        AddLink(owner.Text("websiteUpdates"), site + "download");
        AddLink(owner.Text("diagnostics.report"), DiagnosticLog.IssueUrl());
        var diagnostics = new Button
        {
            Content = owner.Text("diagnostics.export"), HorizontalAlignment = HorizontalAlignment.Left,
            Padding = new Thickness(8, 4, 8, 4), Margin = new Thickness(0, 0, 0, 8)
        };
        diagnostics.Click += (_, _) => owner.ExportDiagnostics(this);
        panel.Children.Add(diagnostics);

        void AddLink(string label, string address)
        {
            var link = new Hyperlink(new Run(label)) { NavigateUri = new Uri(address) };
            link.Click += async (_, _) => await owner.OpenLink(link.NavigateUri.AbsoluteUri);
            var text = new TextBlock(link) { Margin = new Thickness(0, 0, 0, 8) };
            panel.Children.Add(text);
        }

        MaxHeight = SystemParameters.WorkArea.Height;
        Content = new ScrollViewer { Content = panel, VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
    }

    private static void Section(Panel panel) =>
        panel.Children.Add(new Separator { Margin = new Thickness(0, 3, 0, 11) });

    private static TextBlock Heading(string title) =>
        new() { Text = title, FontWeight = FontWeights.SemiBold, Margin = new Thickness(0, 0, 0, 7) };

    private static TextBlock Note(string value)
    {
        var note = new TextBlock { Text = value, FontSize = 12, TextWrapping = TextWrapping.Wrap,
            Margin = new Thickness(0, 0, 0, 8) };
        note.SetResourceReference(ForegroundProperty, "Secondary");
        return note;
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
